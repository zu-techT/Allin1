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
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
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
        val appKey = resolveEnabledAppKey(pkg, prefs) ?: return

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
        val acceptNode = findAcceptNode(allNodes, appKey) ?: return

        // Cooldown check (2.5 sec)
        val now = System.currentTimeMillis()
        if (now - lastActionTimestamp < 2500L) return

        // 2. Parse Screen Info
        val combinedText = allNodes.joinToString(" | ") { it.text }
        val lowerCombined = combinedText.lowercase(Locale.getDefault())

        val fare = extractFare(allNodes)
        val distances = extractDistancesKm(allNodes)
        val pickupKm = if (distances.isNotEmpty()) distances[0] else null
        val dropKm = if (distances.size >= 2) distances[1] else null

        // 3. Common Filters (Min Fare, Pickup Range, Drop Range)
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

        // 4. Platform-Specific Category / Area Logic
        var matchedTag = ""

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

                // Drop Location ON bypasses Minimum Fare check
                lastActionTimestamp = now
                executeAccept(appKey, acceptNode)
                incrementAcceptedCount(prefs)
                val fareStr = if (fare != null) "₹${fare.toInt()}" else "Any"
                val pickStr = if (pickupKm != null) "${pickupKm}km" else "-"
                addLog(prefs, "PORTER ACCEPTED [Area: $matchedArea | Fare: $fareStr | Pick: $pickStr]")
                return
            }
        } else {
            // Rapido, Ola, Uber -> Check 3 Order/Ride Type Toggles
            val cat0Enabled = prefs.getBoolean("flutter.${appKey}_cat_0", true)
            val cat1Enabled = prefs.getBoolean("flutter.${appKey}_cat_1", true)
            val cat2Enabled = prefs.getBoolean("flutter.${appKey}_cat_2", true)

            if (!cat0Enabled && !cat1Enabled && !cat2Enabled) {
                logOnce(prefs, "$displayTitle SKIP: Koi bhi order type ON nahi hai")
                return
            }

            val detectedCategory = detectOrderCategory(appKey, lowerCombined)
            val isCategoryAllowed = when (detectedCategory.index) {
                0 -> cat0Enabled
                1 -> cat1Enabled
                2 -> cat2Enabled
                else -> false
            }

            if (!isCategoryAllowed) {
                logOnce(prefs, "$displayTitle SKIP: ${detectedCategory.label} OFF hai")
                return
            }
            matchedTag = "${detectedCategory.label} | "
        }

        // 5. Minimum Fare Check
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

        // All filters passed -> Accept!
        lastActionTimestamp = now
        executeAccept(appKey, acceptNode)
        incrementAcceptedCount(prefs)
        val fareStr = if (fare != null) "₹${fare.toInt()}" else "Any"
        val pickStr = if (pickupKm != null) "${pickupKm}km" else "-"
        addLog(prefs, "$displayTitle ACCEPTED [${matchedTag}Fare: $fareStr | Pick: $pickStr]")
    }

    data class DetectedCategory(val index: Int, val label: String)

    private fun detectOrderCategory(appKey: String, lowerText: String): DetectedCategory {
        return when (appKey) {
            "rapido" -> {
                // 0: Bike / Direct Bike, 1: Parcel, 2: Delivery
                val isParcel = lowerText.contains("parcel") ||
                    lowerText.contains("package") ||
                    lowerText.contains("send item") ||
                    lowerText.contains("c2c")

                val isDelivery = !isParcel && (
                    lowerText.contains("delivery") ||
                    lowerText.contains("food") ||
                    lowerText.contains("grocery") ||
                    lowerText.contains("restaurant") ||
                    lowerText.contains("store") ||
                    lowerText.contains("merchant") ||
                    lowerText.contains("swiggy") ||
                    lowerText.contains("zomato") ||
                    lowerText.contains("ondc")
                )

                when {
                    isParcel -> DetectedCategory(1, "Parcel")
                    isDelivery -> DetectedCategory(2, "Delivery")
                    else -> DetectedCategory(0, "Bike/Direct")
                }
            }
            "ola" -> {
                // 0: Bike / Auto, 1: Mini / Prime Cab, 2: Ola Parcel
                val isParcel = lowerText.contains("parcel") ||
                    lowerText.contains("package") ||
                    lowerText.contains("delivery")

                val isCab = lowerText.contains("mini") ||
                    lowerText.contains("micro") ||
                    lowerText.contains("prime") ||
                    lowerText.contains("sedan") ||
                    lowerText.contains("suv") ||
                    lowerText.contains("cab") ||
                    lowerText.contains("rental") ||
                    lowerText.contains("outstation")

                when {
                    isParcel -> DetectedCategory(2, "Ola Parcel")
                    isCab -> DetectedCategory(1, "Mini/Prime")
                    else -> DetectedCategory(0, "Bike/Auto")
                }
            }
            "uber" -> {
                // 0: Moto / Auto, 1: Uber Go / Premier, 2: Courier / Package
                val isCourier = lowerText.contains("courier") ||
                    lowerText.contains("connect") ||
                    lowerText.contains("package") ||
                    lowerText.contains("parcel") ||
                    lowerText.contains("delivery")

                val isCar = lowerText.contains("ubergo") ||
                    lowerText.contains("uber go") ||
                    lowerText.contains("premier") ||
                    lowerText.contains("uberxl") ||
                    lowerText.contains("uber xl") ||
                    lowerText.contains("sedan") ||
                    lowerText.contains("intercity") ||
                    lowerText.contains("rentals") ||
                    lowerText.contains("comfort")

                when {
                    isCourier -> DetectedCategory(2, "Courier/Pkg")
                    isCar -> DetectedCategory(1, "Go/Premier")
                    else -> DetectedCategory(0, "Moto/Auto")
                }
            }
            else -> DetectedCategory(0, "Standard")
        }
    }

    private fun resolveEnabledAppKey(pkg: String, prefs: SharedPreferences): String? {
        val apps = mapOf(
            "porter" to (prefs.getString("flutter.porter_pkg", "com.theporter.android.driverapp") ?: "com.theporter.android.driverapp"),
            "rapido" to (prefs.getString("flutter.rapido_pkg", "com.rapido.rider") ?: "com.rapido.rider"),
            "ola" to (prefs.getString("flutter.ola_pkg", "com.olacabs.oladriver") ?: "com.olacabs.oladriver"),
            "uber" to (prefs.getString("flutter.uber_pkg", "com.ubercab.driver") ?: "com.ubercab.driver")
        )

        for ((key, configuredPkg) in apps) {
            val isEnabled = prefs.getBoolean("flutter.${key}_enabled", false)
            if (!isEnabled) continue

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

    private fun findAcceptNode(nodes: List<NodeItem>, appKey: String): NodeItem? {
        val acceptKeywords = listOf(
            "slide to accept",
            "swipe to accept",
            "accept order",
            "accept ride",
            "accept trip",
            "accept delivery",
            "accept booking",
            "accept"
        )

        val candidates = nodes.filter { item ->
            val lower = item.text.lowercase(Locale.getDefault())
            !lower.contains("accepted") &&
            !lower.contains("auto accept") &&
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

    private fun executeAccept(appKey: String, acceptNode: NodeItem) {
        if (appKey == "porter") {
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
