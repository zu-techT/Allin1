package com.autoaccept.ride_auto_accept

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Path
import android.graphics.Rect
import android.os.Build
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import org.json.JSONArray
import org.json.JSONObject
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.regex.Pattern

class OrderAccessibilityService : AccessibilityService() {

    private var lastActionTimestamp = 0L
    private var lastLogHash = ""
    private var lastLogTimestamp = 0L

    data class NodeItem(
        val text: String,
        val bounds: Rect,
        val node: AccessibilityNodeInfo
    )

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val pkg = event.packageName?.toString() ?: return
        if (pkg == packageName) return

        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (prefs.getBoolean("flutter.remote_maintenance_mode", false)) return
        if (prefs.getBoolean("flutter.remote_subscription_blocked", true)) return

        val requireSub = prefs.getBoolean("flutter.remote_require_subscription", true)
        if (requireSub) {
            val userPlan = prefs.getString("flutter.remote_user_plan", "free") ?: "free"
            val expMs = prefs.getString("flutter.remote_plan_expires_at_ms", "0")?.toLongOrNull() ?: 0L
            if (userPlan == "free" || userPlan.isEmpty()) return
            if (expMs > 0L && System.currentTimeMillis() > expMs) return
        }

        val appKey = resolveEnabledAppKey(pkg, prefs) ?: return
        val remoteRule = getRemoteRuleFor(prefs, appKey)
        if (remoteRule != null && !remoteRule.optBoolean("globally_enabled", true)) return

        val allNodes = mutableListOf<NodeItem>()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                for (window in windows) {
                    val root = window.root ?: continue
                    if (root.packageName?.toString() == pkg) {
                        collectNodes(root, allNodes)
                    }
                }
            }
            if (allNodes.isEmpty()) {
                val root = rootInActiveWindow ?: return
                collectNodes(root, allNodes)
            }
        } catch (e: Exception) {
            return
        }

        if (allNodes.isEmpty()) return
        allNodes.sortBy { it.bounds.top }

        // 1. Detect Accept Button or Slider
        val acceptNode = findAcceptNode(allNodes, appKey, remoteRule) ?: return

        // Cooldown check (remote configurable, default 2.5 sec)
        val cooldownMs = (remoteRule?.optLong("cooldown_ms", 2500L) ?: 2500L).coerceAtLeast(800L)
        val now = System.currentTimeMillis()
        if (now - lastActionTimestamp < cooldownMs) return

        // 2. Parse Screen Text, Fare, Distances
        val combinedText = allNodes.joinToString(" | ") { it.text }
        val lowerCombined = combinedText.lowercase(Locale.getDefault())

        val fare = extractFare(allNodes)
        val distances = extractDistancesKm(allNodes)
        val pickupKm = if (distances.isNotEmpty()) distances[0] else null
        val dropKm = if (distances.size >= 2) distances[1] else null

        val vehicleType = prefs.getString("flutter.selected_vehicle", "2w") ?: "2w"
        val minFareEnabled = prefs.getBoolean("flutter.${appKey}_min_fare_enabled", true)
        val minFare = prefs.getString("flutter.${appKey}_min_fare", "50")?.toDoubleOrNull() ?: 50.0

        val pickupRangeEnabled = prefs.getBoolean("flutter.${appKey}_pickup_enabled", false)
        val maxPickupKm = prefs.getString("flutter.${appKey}_max_pickup", "3.0")?.toDoubleOrNull() ?: 3.0

        val dropRangeEnabled = prefs.getBoolean("flutter.${appKey}_drop_range_enabled", false)
        val maxDropKm = prefs.getString("flutter.${appKey}_max_drop", "15.0")?.toDoubleOrNull() ?: 15.0

        val displayTitle = appKey.uppercase(Locale.getDefault())

        // Filter A: Pickup Range
        if (pickupRangeEnabled && pickupKm != null && pickupKm > maxPickupKm) {
            logOnce(prefs, "$displayTitle SKIP: Pickup ${pickupKm}km > ${maxPickupKm}km")
            return
        }

        // Filter B: Drop Range
        if (dropRangeEnabled && dropKm != null && dropKm > maxDropKm) {
            logOnce(prefs, "$displayTitle SKIP: Drop ${dropKm}km > ${maxDropKm}km")
            return
        }

        // Filter C: Platform + Vehicle Sub-Toggles
        val subCount = prefs.getString("flutter.${appKey}_sub_count", "0")?.toIntOrNull() ?: 0
        var matchedSubLabel = ""

        if (subCount > 0) {
            val subStates = BooleanArray(subCount) { idx ->
                prefs.getBoolean("flutter.${appKey}_sub_$idx", true)
            }
            if (subStates.none { it }) {
                logOnce(prefs, "$displayTitle SKIP: Koi bhi service mode ON nahi hai")
                return
            }

            val detectedSub = detectSubCategory(appKey, vehicleType, lowerCombined, subCount)
            if (detectedSub.index in 0 until subCount && !subStates[detectedSub.index]) {
                logOnce(prefs, "$displayTitle SKIP: ${detectedSub.label} OFF hai")
                return
            }
            matchedSubLabel = "${detectedSub.label} | "
        }

        // Filter D: Porter Drop Location Filter (Auto-bypasses Min Fare when ON)
        if (appKey == "porter") {
            val dropLocationEnabled = prefs.getBoolean("flutter.porter_drop_loc_enabled", false)
            val dropLocationsRaw = prefs.getString("flutter.porter_drop_locations", "") ?: ""

            if (dropLocationEnabled) {
                val keywords = dropLocationsRaw.split(",")
                    .map { it.trim().lowercase(Locale.getDefault()) }
                    .filter { it.isNotEmpty() }

                if (keywords.isEmpty()) {
                    logOnce(prefs, "PORTER SKIP: Drop Location ON hai par area empty hai")
                    return
                }

                val matchedArea = keywords.firstOrNull { lowerCombined.contains(it) }
                if (matchedArea == null) {
                    logOnce(prefs, "PORTER SKIP: Drop area match nahi hua ($dropLocationsRaw)")
                    return
                }

                lastActionTimestamp = now
                executeAccept(appKey, acceptNode, remoteRule)
                recordAndSyncAcceptedOrder(
                    prefs = prefs,
                    appKey = appKey,
                    displayTitle = "PORTER",
                    matchedSubLabel = matchedSubLabel,
                    fare = fare,
                    pickupKm = pickupKm,
                    dropKm = dropKm,
                    nodes = allNodes,
                    areaHint = matchedArea
                )
                return
            }
        }

        // Filter E: Minimum Fare
        if (minFareEnabled) {
            if (fare == null) {
                logOnce(prefs, "$displayTitle WAIT: Fare detect nahi ho paya")
                return
            }
            if (fare < minFare) {
                logOnce(prefs, "$displayTitle SKIP: Fare ₹${fare.toInt()} < ₹${minFare.toInt()}")
                return
            }
        }

        // All checks passed -> Accept Order!
        lastActionTimestamp = now
        executeAccept(appKey, acceptNode, remoteRule)
        recordAndSyncAcceptedOrder(
            prefs = prefs,
            appKey = appKey,
            displayTitle = displayTitle,
            matchedSubLabel = matchedSubLabel,
            fare = fare,
            pickupKm = pickupKm,
            dropKm = dropKm,
            nodes = allNodes,
            areaHint = null
        )
    }

    data class SubMatch(val index: Int, val label: String)

    private fun detectSubCategory(appKey: String, vehicleType: String, lowerText: String, subCount: Int): SubMatch {
        return when (appKey) {
            "porter" -> {
                if (vehicleType == "2w") {
                    val isCourier = lowerText.contains("courier") || lowerText.contains("parcel") || lowerText.contains("document")
                    if (isCourier && subCount > 1) SubMatch(1, "2W Courier") else SubMatch(0, "2W Delivery")
                } else {
                    val hasHelper = lowerText.contains("helper") || lowerText.contains("loading") || lowerText.contains("unloading")
                    if (hasHelper && subCount > 1) SubMatch(1, "Helper Order") else SubMatch(0, "Standard Trip")
                }
            }
            "rapido" -> {
                when (vehicleType) {
                    "2w" -> {
                        val isParcel = lowerText.contains("parcel") || lowerText.contains("package") || lowerText.contains("send item") || lowerText.contains("c2c")
                        val isDelivery = !isParcel && (
                            lowerText.contains("delivery") || lowerText.contains("food") ||
                            lowerText.contains("grocery") || lowerText.contains("store") ||
                            lowerText.contains("restaurant") || lowerText.contains("swiggy") ||
                            lowerText.contains("zomato") || lowerText.contains("ondc")
                        )
                        when {
                            isParcel -> SubMatch(1, "Parcel")
                            isDelivery -> SubMatch(2, "Delivery")
                            else -> SubMatch(0, "Bike/Direct")
                        }
                    }
                    "3w" -> {
                        val isParcel = lowerText.contains("parcel") || lowerText.contains("goods") || lowerText.contains("cargo")
                        if (isParcel && subCount > 1) SubMatch(1, "Auto Parcel") else SubMatch(0, "Rapido Auto")
                    }
                    else -> {
                        val isPremium = lowerText.contains("sedan") || lowerText.contains("suv") || lowerText.contains("xl") || lowerText.contains("ac")
                        if (isPremium && subCount > 1) SubMatch(1, "Cab AC/XL") else SubMatch(0, "Cab Economy")
                    }
                }
            }
            "ola" -> {
                when (vehicleType) {
                    "2w" -> {
                        val isParcel = lowerText.contains("parcel") || lowerText.contains("package") || lowerText.contains("delivery")
                        if (isParcel && subCount > 1) SubMatch(1, "Ola Parcel") else SubMatch(0, "Ola Bike")
                    }
                    "3w" -> SubMatch(0, "Ola Auto")
                    "cab_mini" -> {
                        val isSedan = lowerText.contains("prime") || lowerText.contains("sedan") || lowerText.contains("plus")
                        if (isSedan && subCount > 1) SubMatch(1, "Prime Sedan") else SubMatch(0, "Ola Mini/Micro")
                    }
                    else -> {
                        val isOutstation = lowerText.contains("outstation") || lowerText.contains("rental")
                        if (isOutstation && subCount > 1) SubMatch(1, "Outstation/Rental") else SubMatch(0, "Prime SUV/XL")
                    }
                }
            }
            "uber" -> {
                when (vehicleType) {
                    "2w" -> {
                        val isCourier = lowerText.contains("courier") || lowerText.contains("connect") || lowerText.contains("package") || lowerText.contains("parcel")
                        if (isCourier && subCount > 1) SubMatch(1, "Uber Courier") else SubMatch(0, "Uber Moto")
                    }
                    "3w" -> {
                        val isCourier = lowerText.contains("courier") || lowerText.contains("connect") || lowerText.contains("package")
                        if (isCourier && subCount > 1) SubMatch(1, "Auto Courier") else SubMatch(0, "Uber Auto")
                    }
                    "cab_mini" -> {
                        val isPremier = lowerText.contains("premier") || lowerText.contains("comfort")
                        if (isPremier && subCount > 1) SubMatch(1, "Uber Premier") else SubMatch(0, "Uber Go/Sedan")
                    }
                    else -> {
                        val isIntercity = lowerText.contains("intercity") || lowerText.contains("rental")
                        if (isIntercity && subCount > 1) SubMatch(1, "Intercity/Rental") else SubMatch(0, "Uber XL")
                    }
                }
            }
            else -> SubMatch(0, "Standard")
        }
    }

    private fun getRemoteRuleFor(prefs: SharedPreferences, appKey: String): JSONObject? {
        val raw = prefs.getString("flutter.remote_rules_json", "") ?: ""
        if (raw.isBlank()) return null
        return try {
            val root = JSONObject(raw)
            root.optJSONObject(appKey)
        } catch (_: Exception) {
            null
        }
    }

    private fun resolveEnabledAppKey(pkg: String, prefs: SharedPreferences): String? {
        val selectedAppsRaw = prefs.getString("flutter.selected_apps", "porter,rapido,ola,uber") ?: "porter,rapido,ola,uber"
        val selectedApps = selectedAppsRaw.split(",").map { it.trim().lowercase(Locale.getDefault()) }.toSet()

        val apps = mapOf(
            "porter" to (prefs.getString("flutter.porter_pkg", "com.theporter.android.driverapp") ?: "com.theporter.android.driverapp"),
            "rapido" to (prefs.getString("flutter.rapido_pkg", "com.rapido.rider") ?: "com.rapido.rider"),
            "ola" to (prefs.getString("flutter.ola_pkg", "com.olacabs.oladriver") ?: "com.olacabs.oladriver"),
            "uber" to (prefs.getString("flutter.uber_pkg", "com.ubercab.driver") ?: "com.ubercab.driver")
        )

        for ((key, configuredPkg) in apps) {
            if (!selectedApps.contains(key)) continue
            val isEnabled = prefs.getBoolean("flutter.${key}_enabled", false)
            if (!isEnabled) continue

            val rule = getRemoteRuleFor(prefs, key)
            if (rule != null && !rule.optBoolean("globally_enabled", true)) continue

            val remoteDefPkg = rule?.optString("default_package", "")?.trim().orEmpty()
            if (remoteDefPkg.isNotEmpty() && pkg.equals(remoteDefPkg, ignoreCase = true)) return key

            val altArr = rule?.optJSONArray("alt_packages")
            if (altArr != null) {
                for (i in 0 until altArr.length()) {
                    val altPkg = altArr.optString(i, "").trim()
                    if (altPkg.isNotEmpty() && pkg.equals(altPkg, ignoreCase = true)) return key
                }
            }

            if (pkg.equals(configuredPkg.trim(), ignoreCase = true)) return key
            if (key == "porter" && pkg.contains("porter", ignoreCase = true)) return key
            if (key == "rapido" && pkg.contains("rapido", ignoreCase = true)) return key
            if (key == "ola" && (pkg.contains("oladriver", ignoreCase = true) || pkg.contains("ola", ignoreCase = true))) return key
            if (key == "uber" && pkg.contains("ubercab.driver", ignoreCase = true)) return key
        }
        return null
    }

    private fun collectNodes(node: AccessibilityNodeInfo?, list: MutableList<NodeItem>) {
        if (node == null) return
        val rect = Rect()
        node.getBoundsInScreen(rect)

        val txt = node.text?.toString()?.trim() ?: ""
        val desc = node.contentDescription?.toString()?.trim() ?: ""
        val combined = when {
            txt.isNotEmpty() && desc.isNotEmpty() && txt != desc -> "$txt $desc"
            txt.isNotEmpty() -> txt
            desc.isNotEmpty() -> desc
            else -> ""
        }

        if (combined.isNotEmpty() && rect.width() > 0 && rect.height() > 0) {
            list.add(NodeItem(combined, rect, node))
        }

        for (i in 0 until node.childCount) {
            collectNodes(node.getChild(i), list)
        }
    }

    private fun findAcceptNode(nodes: List<NodeItem>, appKey: String, remoteRule: JSONObject?): NodeItem? {
        val acceptKeywords = mutableListOf(
            "slide to accept",
            "swipe to accept",
            "accept order",
            "accept ride",
            "accept trip",
            "accept delivery",
            "accept booking",
            "accept"
        )
        val rejectKeywords = mutableListOf("accepted", "auto accept")

        val remoteAccept = remoteRule?.optJSONArray("accept_keywords")
        if (remoteAccept != null && remoteAccept.length() > 0) {
            acceptKeywords.clear()
            for (i in 0 until remoteAccept.length()) {
                val kw = remoteAccept.optString(i, "").trim().lowercase(Locale.getDefault())
                if (kw.isNotEmpty()) acceptKeywords.add(kw)
            }
        }
        val remoteReject = remoteRule?.optJSONArray("reject_keywords")
        if (remoteReject != null && remoteReject.length() > 0) {
            rejectKeywords.clear()
            for (i in 0 until remoteReject.length()) {
                val kw = remoteReject.optString(i, "").trim().lowercase(Locale.getDefault())
                if (kw.isNotEmpty()) rejectKeywords.add(kw)
            }
        }

        val candidates = nodes.filter { item ->
            val lower = item.text.lowercase(Locale.getDefault())
            rejectKeywords.none { r -> lower.contains(r) } &&
            acceptKeywords.any { kw -> lower == kw || lower.startsWith(kw) || lower.contains("to accept") }
        }

        if (candidates.isEmpty()) return null
        return candidates.maxByOrNull { it.bounds.centerY() }
    }

    private fun extractFare(nodes: List<NodeItem>): Double? {
        val currencyPattern = Pattern.compile("(?:₹|rs\\.?|inr)\\s*(\\d+(?:\\.\\d+)?)", Pattern.CASE_INSENSITIVE)
        for (item in nodes) {
            val matcher = currencyPattern.matcher(item.text)
            if (matcher.find()) {
                val value = matcher.group(1)?.toDoubleOrNull()
                if (value != null && value >= 10.0 && value <= 50000.0) {
                    return value
                }
            }
        }
        return null
    }

    private fun extractDistancesKm(nodes: List<NodeItem>): List<Double> {
        val results = mutableListOf<Double>()
        val distPattern = Pattern.compile("(\\d+(?:\\.\\d+)?)\\s*(km|kms|m|meter|meters)\\b", Pattern.CASE_INSENSITIVE)
        for (item in nodes) {
            val matcher = distPattern.matcher(item.text)
            while (matcher.find()) {
                val num = matcher.group(1)?.toDoubleOrNull() ?: continue
                val unit = matcher.group(2)?.lowercase(Locale.getDefault()) ?: "km"
                val kmValue = if (unit == "m" || unit.startsWith("meter")) {
                    Math.round((num / 1000.0) * 100.0) / 100.0
                } else {
                    num
                }
                if (kmValue in 0.05..200.0) {
                    results.add(kmValue)
                }
            }
        }
        return results
    }

    private fun executeAccept(appKey: String, acceptNode: NodeItem, remoteRule: JSONObject?) {
        val mode = remoteRule?.optString("accept_mode", "")?.lowercase(Locale.getDefault()).orEmpty()
        val useSwipe = if (mode == "swipe" || mode == "tap") mode == "swipe" else appKey == "porter"
        if (useSwipe) {
            performSwipeGesture(acceptNode.bounds)
        } else {
            performTapAction(acceptNode)
        }
    }

    private fun performSwipeGesture(bounds: Rect) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        val metrics = resources.displayMetrics
        val screenWidth = metrics.widthPixels.toFloat()
        val screenHeight = metrics.heightPixels.toFloat()

        val startX = (screenWidth * 0.14f).coerceAtLeast(bounds.left.toFloat() + 20f)
        val endX = screenWidth * 0.88f
        val swipeY = if (bounds.centerY() > screenHeight * 0.4f) {
            bounds.centerY().toFloat()
        } else {
            screenHeight * 0.87f
        }

        val path = Path().apply {
            moveTo(startX, swipeY)
            lineTo(endX, swipeY)
        }

        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0L, 320L))
            .build()

        dispatchGesture(gesture, null, null)
    }

    private fun performTapAction(acceptNode: NodeItem) {
        var current: AccessibilityNodeInfo? = acceptNode.node
        var clicked = false
        var depth = 0
        while (current != null && depth < 6) {
            if (current.isClickable) {
                clicked = current.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                if (clicked) break
            }
            current = current.parent
            depth++
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            val x = acceptNode.bounds.centerX().toFloat()
            val y = acceptNode.bounds.centerY().toFloat()
            if (x > 0 && y > 0) {
                val path = Path().apply { moveTo(x, y) }
                val gesture = GestureDescription.Builder()
                    .addStroke(GestureDescription.StrokeDescription(path, 0L, 70L))
                    .build()
                dispatchGesture(gesture, null, null)
            }
        }
    }

    private fun recordAndSyncAcceptedOrder(
        prefs: SharedPreferences,
        appKey: String,
        displayTitle: String,
        matchedSubLabel: String,
        fare: Double?,
        pickupKm: Double?,
        dropKm: Double?,
        nodes: List<NodeItem>,
        areaHint: String?
    ) {
        incrementAcceptedCount(prefs)
        val (pickupAddr, rawDropAddr) = extractOrderAddresses(nodes)
        val dropAddr = if (rawDropAddr.isNotEmpty()) rawDropAddr else (areaHint ?: "")

        val fareStr = if (fare != null) "₹${fare.toInt()}" else "Any"
        val pickStr = if (pickupKm != null) "${pickupKm}km" else "-"
        val areaPart = if (!areaHint.isNullOrBlank()) "Area: $areaHint | " else ""
        val logMsg = "$displayTitle ACCEPTED [${matchedSubLabel}${areaPart}Fare: $fareStr | Pick: $pickStr]"
        addLog(prefs, logMsg)

        val nowMs = System.currentTimeMillis()
        val timeStr = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date(nowMs))
        val fullLogText = "[$timeStr] $logMsg"
        val subClean = matchedSubLabel.trim().trimEnd('|').trim()
        val isoFmt = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
            timeZone = TimeZone.getTimeZone("UTC")
        }
        val acceptedIso = isoFmt.format(Date(nowMs))
        val clientEventId = "${appKey}_${nowMs}"

        val orderObj = JSONObject().apply {
            put("clientEventId", clientEventId)
            put("platform", appKey)
            put("action", "ACCEPTED")
            if (fare != null) put("fare", fare)
            if (pickupKm != null) put("pickupKm", pickupKm)
            if (dropKm != null) put("dropKm", dropKm)
            put("subType", subClean)
            put("pickupAddress", pickupAddr)
            put("dropAddress", dropAddr)
            put("acceptedAt", acceptedIso)
            put("acceptedAtMs", nowMs)
            put("logText", fullLogText)
        }

        try {
            val rawOrders = prefs.getString("flutter.accepted_orders", "[]") ?: "[]"
            val oldArr = try { JSONArray(rawOrders) } catch (_: Exception) { JSONArray() }
            val newArr = JSONArray()
            newArr.put(orderObj)
            val maxItems = minOf(oldArr.length(), 99)
            for (i in 0 until maxItems) {
                newArr.put(oldArr.get(i))
            }
            prefs.edit().putString("flutter.accepted_orders", newArr.toString()).apply()
        } catch (_: Exception) {}

        val baseUrl = (prefs.getString("flutter.backend_url", "") ?: "").trim().trimEnd('/')
        val jwt = (prefs.getString("flutter.backend_jwt", "") ?: "").trim()
        val totalAccepted = prefs.getString("flutter.total_accepted", "0")?.toIntOrNull() ?: 0
        if (baseUrl.isNotEmpty() && jwt.isNotEmpty()) {
            orderObj.put("totalAccepted", totalAccepted)
            Thread {
                try {
                    val conn = (URL("$baseUrl/api/driver/order-event").openConnection() as HttpURLConnection).apply {
                        requestMethod = "POST"
                        doOutput = true
                        connectTimeout = 8000
                        readTimeout = 8000
                        setRequestProperty("Content-Type", "application/json")
                        setRequestProperty("Authorization", "Bearer $jwt")
                    }
                    OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { w ->
                        w.write(orderObj.toString())
                        w.flush()
                    }
                    conn.responseCode
                    conn.disconnect()
                } catch (_: Exception) {}
            }.start()
        }
    }

    private fun extractOrderAddresses(nodes: List<NodeItem>): Pair<String, String> {
        val ignoreExact = setOf(
            "accept", "accept order", "accept ride", "accept trip", "accept delivery",
            "accept booking", "slide to accept", "swipe to accept", "decline", "reject",
            "skip", "cancel", "cash", "online", "upi", "verified", "pickup", "pick up",
            "drop", "drop off", "delivery", "trip details", "order details", "new order"
        )
        val currencyOnly = Pattern.compile("^(?:₹|rs\\.?|inr)\\s*\\d+(?:\\.\\d+)?$", Pattern.CASE_INSENSITIVE)
        val distOnly = Pattern.compile("^\\d+(?:\\.\\d+)?\\s*(?:km|kms|m|meter|meters|min|mins|hr|hrs)(?:\\s+away)?$", Pattern.CASE_INSENSITIVE)
        val numOnly = Pattern.compile("^[\\d\\s.,:/+-]+$")

        val cleanedLines = mutableListOf<String>()
        val seenLower = mutableSetOf<String>()
        var labeledPickup = ""
        var labeledDrop = ""
        var expectNext: String? = null

        for (item in nodes) {
            val raw = item.text.replace(Regex("\\s+"), " ").trim()
            if (raw.length < 4 || raw.length > 180) continue
            val lower = raw.lowercase(Locale.getDefault())

            if (lower == "pickup" || lower == "pick up" || lower.startsWith("pickup:") || lower.startsWith("pick up:")) {
                val afterColon = raw.substringAfter(":", "").trim()
                if (afterColon.length >= 6 && labeledPickup.isEmpty()) {
                    labeledPickup = afterColon
                } else {
                    expectNext = "pickup"
                }
                continue
            }
            if (lower == "drop" || lower == "drop off" || lower.startsWith("drop:") || lower.startsWith("drop off:") || lower.startsWith("deliver to:")) {
                val afterColon = raw.substringAfter(":", "").trim()
                if (afterColon.length >= 6 && labeledDrop.isEmpty()) {
                    labeledDrop = afterColon
                } else {
                    expectNext = "drop"
                }
                continue
            }

            if (ignoreExact.contains(lower)) continue
            if (lower.contains("to accept") || lower.contains("auto accept")) continue
            if (currencyOnly.matcher(raw).matches() || distOnly.matcher(raw).matches() || numOnly.matcher(raw).matches()) continue
            if (lower.endsWith("km away") || lower.endsWith("mins away") || lower.endsWith("min away")) continue

            if (expectNext == "pickup" && labeledPickup.isEmpty() && raw.length >= 6) {
                labeledPickup = raw
                expectNext = null
            } else if (expectNext == "drop" && labeledDrop.isEmpty() && raw.length >= 6) {
                labeledDrop = raw
                expectNext = null
            }

            if (raw.length >= 8 && seenLower.add(lower)) {
                cleanedLines.add(raw)
            }
        }

        val candidates = cleanedLines.filter { line ->
            val l = line.lowercase(Locale.getDefault())
            !l.startsWith("est.") && !l.startsWith("customer") && !l.contains("rating")
        }

        val finalCandidates = mutableListOf<String>()
        for (line in candidates) {
            val hasAddrSignal = line.contains(",") || line.contains("-") || line.split(" ").size >= 2
            if (hasAddrSignal) finalCandidates.add(line)
        }
        val pool = if (finalCandidates.size >= 2) finalCandidates else candidates

        val pick = labeledPickup.ifEmpty { pool.getOrNull(0) ?: "" }
        val drop = labeledDrop.ifEmpty { pool.firstOrNull { !it.equals(pick, ignoreCase = true) } ?: "" }
        return Pair(pick.take(220), drop.take(220))
    }

    private fun incrementAcceptedCount(prefs: SharedPreferences) {
        val current = prefs.getString("flutter.total_accepted", "0")?.toIntOrNull() ?: 0
        prefs.edit().putString("flutter.total_accepted", (current + 1).toString()).apply()
    }

    private fun logOnce(prefs: SharedPreferences, message: String) {
        val now = System.currentTimeMillis()
        if (message == lastLogHash && now - lastLogTimestamp < 4000L) return
        lastLogHash = message
        lastLogTimestamp = now
        addLog(prefs, message)
    }

    private fun addLog(prefs: SharedPreferences, message: String) {
        val timeStr = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date())
        val entry = "[$timeStr] $message"
        val raw = prefs.getString("flutter.activity_logs", "[]") ?: "[]"
        val arr = try { JSONArray(raw) } catch (e: Exception) { JSONArray() }
        val updated = JSONArray()
        updated.put(entry)
        val maxItems = minOf(arr.length(), 29)
        for (i in 0 until maxItems) {
            updated.put(arr.getString(i))
        }
        prefs.edit().putString("flutter.activity_logs", updated.toString()).apply()
    }

    override fun onInterrupt() {}
}
