package com.autoaccept.ride_auto_accept

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Path
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.util.DisplayMetrics
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Toast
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
import kotlin.math.abs

class OrderAccessibilityService : AccessibilityService() {

    companion object {
        @Volatile
        private var activeInstance: OrderAccessibilityService? = null

        fun isServiceConnected(): Boolean = activeInstance != null

        fun disableForPayment(context: Context): Boolean {
            val svc = activeInstance ?: return false
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return false
            return try {
                svc.overlayPulseActive = false
                svc.mainHandler.removeCallbacksAndMessages(null)
                svc.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                    .edit()
                    .putBoolean("flutter.upi_safe_paused_acc", true)
                    .apply()
                svc.disableSelf()
                activeInstance = null
                try {
                    val refreshIntent = Intent(FloatingOverlayService.ACTION_REFRESH).apply {
                        setPackage(context.packageName)
                    }
                    context.sendBroadcast(refreshIntent)
                } catch (_: Exception) {}
                Toast.makeText(
                    context.applicationContext,
                    "🛡️ RIDOVEXA Accessibility OFF (UPI Safe Mode) — complete Paytm/GPay payment, then turn it back ON!",
                    Toast.LENGTH_LONG
                ).show()
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    private var lastActionTimestamp = 0L
    private var lastBgScanTimestamp = 0L
    private var lastLogHash = ""
    private var lastLogTimestamp = 0L
    private val mainHandler = Handler(Looper.getMainLooper())
    private var overlayPulseActive = false
    private var lastPorterCardSignature = ""
    private var lastPorterCardAtMs = 0L
    private var lastPorterCardAttempts = 0
    @Volatile
    private var lastPorterCardAccepted = false
    private var lastPorterRejectionAtMs = 0L
    private var lastPorterRejectionText = ""
    @Volatile
    private var porterVerifyPendingUntilMs = 0L
    private var lastPorterDiagAtMs = 0L
    private var lastPorterDiagMsg = ""

    private val burstRescan1 = Runnable {
        scanInteractiveOrderWindows(eventPkg = "", bypassBgThrottle = true, allowBurst = false)
    }
    private val burstRescan2 = Runnable {
        scanInteractiveOrderWindows(eventPkg = "", bypassBgThrottle = true, allowBurst = false)
    }

    private val overlayPulseRunnable = object : Runnable {
        override fun run() {
            if (!overlayPulseActive) return
            try {
                if (isScreenInteractiveNow()) {
                    val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                    val paused = prefs.getBoolean("flutter.hud_paused", false)
                    val blocked = prefs.getBoolean("flutter.remote_subscription_blocked", false)
                    if (!paused && !blocked && hasAnyEnabledApp(prefs)) {
                        scanInteractiveOrderWindows(
                            eventPkg = "",
                            bypassBgThrottle = true,
                            allowBurst = false
                        )
                    }
                }
            } catch (_: Exception) {}
            if (overlayPulseActive) {
                mainHandler.postDelayed(this, 140L)
            }
        }
    }

    private fun isScreenInteractiveNow(): Boolean {
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return true
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.KITKAT_WATCH) {
            pm.isInteractive
        } else {
            @Suppress("DEPRECATION")
            pm.isScreenOn
        }
    }

    private fun scheduleOverlayBurstRescans() {
        mainHandler.removeCallbacks(burstRescan1)
        mainHandler.removeCallbacks(burstRescan2)
        mainHandler.postDelayed(burstRescan1, 60L)
        mainHandler.postDelayed(burstRescan2, 180L)
    }

    private fun ensureOverlayPulseStarted() {
        if (!overlayPulseActive) {
            overlayPulseActive = true
            mainHandler.removeCallbacks(overlayPulseRunnable)
            mainHandler.postDelayed(overlayPulseRunnable, 140L)
        }
    }

    private fun purgeFakeLocalAcceptedOrders(prefs: SharedPreferences) {
        try {
            val rawOrders = prefs.getString("flutter.accepted_orders", "[]") ?: "[]"
            val arr = JSONArray(rawOrders)
            val cleaned = JSONArray()
            var removedCount = 0
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val plat = obj.optString("platform", "").lowercase(Locale.getDefault())
                val sub = obj.optString("subType", "")
                val logTxt = obj.optString("logText", "")
                val pick = obj.optString("pickupAddress", "").trim().lowercase(Locale.getDefault())
                val isFake = (plat == "uber" && (
                    sub.startsWith("OCR", ignoreCase = true) ||
                        logTxt.contains("[OCR |", ignoreCase = true) ||
                        pick == "close"
                    )) ||
                    logTxt.contains("WAIT:", ignoreCase = true) ||
                    logTxt.contains("SKIP:", ignoreCase = true) ||
                    logTxt.contains("RETRY:", ignoreCase = true) ||
                    logTxt.contains("BLOCKED:", ignoreCase = true) ||
                    logTxt.contains("DIAG:", ignoreCase = true)
                if (isFake) {
                    removedCount++
                } else {
                    cleaned.put(obj)
                }
            }
            if (removedCount > 0) {
                val oldTotal = prefs.getString("flutter.total_accepted", "0")?.toIntOrNull() ?: 0
                val newTotal = (oldTotal - removedCount).coerceAtLeast(0)
                prefs.edit()
                    .putString("flutter.accepted_orders", cleaned.toString())
                    .putString("flutter.total_accepted", newTotal.toString())
                    .apply()
            }
        } catch (_: Exception) {}
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        activeInstance = this
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            if (prefs.getBoolean("flutter.upi_safe_paused_acc", false)) {
                prefs.edit().putBoolean("flutter.upi_safe_paused_acc", false).apply()
            }
            val refreshIntent = Intent(FloatingOverlayService.ACTION_REFRESH).apply {
                setPackage(packageName)
            }
            sendBroadcast(refreshIntent)
            purgeFakeLocalAcceptedOrders(prefs)
            val pOn = prefs.getBoolean("flutter.porter_enabled", false)
            val uOn = prefs.getBoolean("flutter.uber_enabled", false)
            val pMinFare = prefs.getString("flutter.porter_min_fare", "50") ?: "50"
            val hudPaused = prefs.getBoolean("flutter.hud_paused", false)
            syncDiagnosticToServer(
                prefs,
                "SERVICE CONNECTED [PURE-ACC porter=$pOn minFare=₹$pMinFare uber=$uOn hudPaused=$hudPaused]"
            )
        } catch (_: Exception) {}
        ensureOverlayPulseStarted()
    }

    override fun onUnbind(intent: Intent?): Boolean {
        overlayPulseActive = false
        if (activeInstance === this) activeInstance = null
        mainHandler.removeCallbacksAndMessages(null)
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        overlayPulseActive = false
        if (activeInstance === this) activeInstance = null
        mainHandler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    data class NodeItem(
        val windowId: Int,
        val text: String,
        val bounds: Rect,
        val node: AccessibilityNodeInfo? = null
    )

    data class SubMatch(val index: Int, val label: String)

    data class FareMatch(val amount: Double, val bottomY: Int)

    data class LocationFilterOutcome(
        val active: Boolean,
        val passed: Boolean,
        val matchedHint: String? = null,
        val skipReason: String? = null
    )

    private val areaAliases = mapOf(
        // Bengaluru
        "krishnarajapuram" to listOf("krishnarajapuram", "kr puram", "k r puram", "medahalli", "battarahalli", "bhattarahalli", "tc palya", "devasandra", "kithaganur", "kittaganuru", "560036", "560049"),
        "electronic city" to listOf("electronic city", "electronics city", "e city", "ecity", "konappana agrahara", "veerasandra", "neeladri", "560100"),
        "whitefield" to listOf("whitefield", "itpl", "kadugodi", "pattandur agrahara", "immadihalli", "brookefield", "kundalahalli", "560066"),
        "yelahanka" to listOf("yelahanka", "jakkur", "kogilu", "attur", "560064", "560063"),
        "hoodi" to listOf("hoodi", "mahadevapura", "garudacharpalya", "doddanekkundi", "560048"),
        "hebbal" to listOf("hebbal", "kempapura", "guddadahalli", "kodigehalli", "nagavara", "560024"),
        "koramangala" to listOf("koramangala", "ejipura", "jakkasandra", "madiwala", "560034", "560095"),
        "indiranagar" to listOf("indiranagar", "indira nagar", "domlur", "hal 2nd stage", "jeevanbheema", "560038"),
        "hsr layout" to listOf("hsr layout", "h s r", "hsr", "agara", "mangammanapalya", "haralur", "560102"),
        "btm layout" to listOf("btm layout", "b t m", "btm", "madiwala", "tavarekere", "560029", "560076"),
        "peenya" to listOf("peenya", "dasarahalli", "jalahalli", "nelagadaranahalli", "560058"),
        "bommasandra" to listOf("bommasandra", "jigani", "chandapura", "attibele", "hebbagodi", "560099"),
        "marathahalli" to listOf("marathahalli", "marathalli", "munnekollal", "karthik nagar", "560037"),
        "bellandur" to listOf("bellandur", "ecospace", "ibbalur", "devarabisanahalli", "560103"),
        "jayanagar" to listOf("jayanagar", "jaya nagar", "560011", "560041"),
        "jp nagar" to listOf("jp nagar", "j p nagar", "puttenahalli", "560078"),
        "banashankari" to listOf("banashankari", "bsk", "kathriguppe", "560050", "560085"),
        "yeshwanthpur" to listOf("yeshwanthpur", "yeshwantpur", "mathikere", "560022"),
        "rajajinagar" to listOf("rajajinagar", "rajaji nagar", "560010"),
        "sarjapur" to listOf("sarjapur", "carmelram", "kaikondrahalli", "560035"),
        "devanahalli" to listOf("devanahalli", "kempegowda airport", "airport", "562110", "560300"),
        "kengeri" to listOf("kengeri", "rr nagar", "rajarajeshwari", "560060"),
        // Mumbai
        "andheri" to listOf("andheri", "saki naka", "sakinaka", "marol", "chakala", "400053", "400058", "400059", "400069", "400093"),
        "bandra" to listOf("bandra", "bkc", "bandra kurla", "khar", "400050", "400051"),
        "bhiwandi" to listOf("bhiwandi", "kalher", "kasheli", "421302", "421308"),
        "thane" to listOf("thane", "ghodbunder", "wagle estate", "majiwada", "400601", "400604", "400607"),
        // Delhi NCR
        "okhla" to listOf("okhla", "harkesh nagar", "govindpuri", "110020", "110044"),
        "noida" to listOf("noida", "sector 62", "sector 63", "sector 18", "201301"),
        "gurugram" to listOf("gurugram", "gurgaon", "dlf", "udyog vihar", "122001", "122002"),
        // Hyderabad
        "gachibowli" to listOf("gachibowli", "financial district", "nanakramguda", "500032"),
        "hitec city" to listOf("hitec city", "hi tech city", "madhapur", "kondapur", "500081"),
        // Pune
        "chakan" to listOf("chakan", "midc chakan", "410501"),
        "hinjewadi" to listOf("hinjewadi", "wakad", "411057")
    )

    private val porterActiveTripMarkers = listOf(
        "start trip", "cancel trip", "end trip", "arrived at pickup", "arrived at drop",
        "complete trip", "reached pickup", "reached drop", "way to pickup", "way to drop",
        "verify otp", "enter otp", "call customer", "call sender", "call receiver",
        "go to pickup", "you accepted", "trip started", "swipe to start", "slide to start"
    )

    private val porterRejectMarkers = listOf(
        "another driver", "already accepted", "accepted by", "driver accepted",
        "no longer available", "order unavailable", "order expired",
        "trip expired", "already assigned", "order missed", "offer expired"
    )

    private val porterDashboardMarkers = listOf(
        "available orders", "accept and earn", "accept & earn", "today's earning", "todays earning",
        "ledger balance", "low balance", "recharge", "noticeboard", "view profile",
        "only trust official", "your performance", "incentives here"
    )

    private val globalSafetyRejects = listOf(
        "accepted", "auto accept", "accepting", "accept and earn", "accept & earn",
        "available orders", "earn", "go online", "go offline", "offline", "online",
        "swipe to go", "slide to go", "to go online", "to go offline",
        "on duty", "off duty", "you are online", "you are offline",
        "duty status", "available for", "decline", "reject", "skip", "privacy", "terms",
        "view profile", "ledger balance", "today's earning", "todays earning", "noticeboard",
        "your performance", "read more", "incentives"
    )

    private val walletNoiseMarkers = listOf(
        "wallet", "balance", "ledger", "today's earning", "todays earning", "total earning",
        "weekly earning", "daily earning", "credit", "due", "penalty", "fine",
        "cash limit", "incentive", "bonus", "toll", "discount", "save ",
        "priority pickup", "included for", "noticeboard", "low balance", "recharge"
    )

    private val exactBareAcceptRegex = Regex(
        """^(?:[>›»→▸•·\-\s]+)?accept(?:\s*(?:in|trip|ride|order|delivery|booking)?(?:\s*[•·|\-(]?\s*\d{1,3}\s*(?:s|sec|secs|second|seconds)?\)?|\s*\d{1,2}:\d{2})?)?(?:\s*[>›»→▸]+)?$""",
        RegexOption.IGNORE_CASE
    )
    private val acceptInSecondsRegex = Regex(
        """^(?:[>›»→▸•·\-\s()0-9]+)?accept\s+in(?!\s*earn)(?:\s*(?:\d{1,3}\s*(?:s|sec|secs|second|seconds)?|\d{1,2}:\d{2}))?(?:\s*[>›»→▸.]+)?$""",
        RegexOption.IGNORE_CASE
    )
    private val porterAcceptCountdownRegex = Regex(
        """\baccept\s+in(?!\s*earn)(?:\s*\d{1,3}\s*(?:s|sec|secs|second|seconds)?)?\b""",
        RegexOption.IGNORE_CASE
    )
    private val standaloneNumericFareRegex = Regex(
        """^\s*(?:₹|\u20B9|Rs\.?|INR)?\s*(\d{2,5}(?:,\d{2,3})*(?:\.\d{1,2})?)\s*$""",
        RegexOption.IGNORE_CASE
    )
    private val exactBareMatchRegex = Regex(
        """^match(?:\s*[•·|\-(]?\s*\d{1,3}\s*(?:s|sec|secs|second|seconds)?\)?)?(?:\s*[>›»→▸]+)?$""",
        RegexOption.IGNORE_CASE
    )
    private val exactBareConfirmRegex = Regex(
        """^confirm(?:\s*(?:trip|ride|order|delivery|booking)?(?:\s*[•·|\-(]?\s*\d{1,3}\s*(?:s|sec|secs|second|seconds)?\)?|\s*\d{1,2}:\d{2})?)?(?:\s*[>›»→▸]+)?$""",
        RegexOption.IGNORE_CASE
    )
    private val perKmRateRegex = Regex(
        """(?:₹|\u20B9|INR|Rs\.?)\s*\d+(?:,\d{2,3})*(?:\.\d{1,2})?\s*/\s*(?:km|kms|hr|min|trip)\b""",
        RegexOption.IGNORE_CASE
    )
    private val standaloneFareRegex = Regex(
        """^\s*(?:₹|\u20B9|INR|Rs\.?)\s*(\d+(?:,\d{2,3})*(?:\.\d{1,2})?)\s*$""",
        RegexOption.IGNORE_CASE
    )
    private val inlineCurrencyRegex = Regex(
        """(?:₹|\u20B9|INR|Rs\.?)\s*(\d+(?:,\d{2,3})*(?:\.\d{1,2})?)""",
        RegexOption.IGNORE_CASE
    )
    private val kmAnchorRegex = Regex(
        """\(?\s*(\d+(?:\.\d+)?)\s*(?:(km|kms)\b|(mtr|mtrs|meter|meters)\b|(m)(?=\s*\)|\s*$))(?:\s*\))?""",
        RegexOption.IGNORE_CASE
    )
    private val plusCodeRegex = Regex(
        """\b[23456789CFGHJMPQRVWX]{4,8}\+[23456789CFGHJMPQRVWX]{2,5}\b""",
        RegexOption.IGNORE_CASE
    )
    private val indianPincodeRegex = Regex("""\b[1-9]\d{5}\b""")
    private val addressLineHints = listOf(
        "road", "rd,", "rd ", "street", "main rd", "main road", "cross", "layout",
        "nagar", "colony", "village", "india", "karnataka", "bengaluru", "bangalore",
        "delhi", "mumbai", "hyderabad", "chennai", "pune", "ahmedabad", "kolkata",
        "sector", "phase", "enclave", "apartments", "hospital", "hotel", "near ", "opp "
    )

    private fun looksLikeAddressText(text: String): Boolean {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return false
        if (plusCodeRegex.containsMatchIn(trimmed) || indianPincodeRegex.containsMatchIn(trimmed)) {
            return true
        }
        val lower = trimmed.lowercase(Locale.getDefault())
        if (trimmed.count { it == ',' } >= 2) return true
        return addressLineHints.any { lower.contains(it) }
    }

    private fun isPorterDashboardNode(text: String): Boolean {
        val lower = text.trim().lowercase(Locale.getDefault())
        if (lower == "go online" || lower == "go offline" || lower == "2 wheeler" || lower.contains("wheeler •")) {
            return true
        }
        return porterDashboardMarkers.any { lower.contains(it) }
    }

    private fun dpToPx(dp: Int): Int =
        (dp * resources.displayMetrics.density).toInt().coerceAtLeast(1)

    private fun getRealScreenSize(): Pair<Int, Int> {
        val wm = getSystemService(Context.WINDOW_SERVICE) as? WindowManager
        if (wm != null) {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    val b = wm.maximumWindowMetrics.bounds
                    if (b.width() > 0 && b.height() > 0) return Pair(b.width(), b.height())
                } else {
                    @Suppress("DEPRECATION")
                    val dm = DisplayMetrics()
                    @Suppress("DEPRECATION")
                    wm.defaultDisplay?.getRealMetrics(dm)
                    if (dm.widthPixels > 0 && dm.heightPixels > 0) return Pair(dm.widthPixels, dm.heightPixels)
                }
            } catch (_: Exception) {}
        }
        val dm = resources.displayMetrics
        return Pair(dm.widthPixels, dm.heightPixels)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        if (activeInstance == null) activeInstance = this
        ensureOverlayPulseStarted()
        val eventType = event.eventType
        val eventPkg = event.packageName?.toString()?.trim().orEmpty()
        if (eventPkg.contains("inputmethod", ignoreCase = true)) return
        if (eventPkg.contains("porter", ignoreCase = true)) {
            val evText = event.text?.joinToString(" ")?.replace(Regex("\\s+"), " ")?.trim().orEmpty()
            if (evText.isNotEmpty()) {
                val lowerEv = evText.lowercase(Locale.getDefault())
                if (porterRejectMarkers.any { lowerEv.contains(it) }) {
                    lastPorterRejectionAtMs = System.currentTimeMillis()
                    lastPorterRejectionText = evText.take(80)
                    val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                    porterDiagSync(prefs, "PORTER TOAST: $lastPorterRejectionText")
                }
            }
        }
        val isWindowTransition =
            eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED ||
                eventType == AccessibilityEvent.TYPE_WINDOWS_CHANGED
        scanInteractiveOrderWindows(
            eventPkg = eventPkg,
            bypassBgThrottle = isWindowTransition,
            allowBurst = true,
            eventSourceNode = event.source
        )
    }

    private fun resolveRootNode(start: AccessibilityNodeInfo?): AccessibilityNodeInfo? {
        var cur = start ?: return null
        var guard = 0
        while (guard < 24) {
            val p = cur.parent ?: break
            cur = p
            guard++
        }
        return cur
    }

    private fun isAutoScanPermittedNow(prefs: SharedPreferences): Boolean {
        if (prefs.getBoolean("flutter.hud_paused", false)) return false
        if (prefs.getBoolean("flutter.remote_maintenance_mode", false)) return false
        if (prefs.getBoolean("flutter.remote_subscription_blocked", true)) return false

        val requireSub = prefs.getBoolean("flutter.remote_require_subscription", true)
        if (requireSub) {
            val userPlan = prefs.getString("flutter.remote_user_plan", "free") ?: "free"
            val expMs = prefs.getString("flutter.remote_plan_expires_at_ms", "0")?.toLongOrNull() ?: 0L
            if (userPlan == "free" || userPlan.isEmpty()) return false
            if (expMs > 0L && System.currentTimeMillis() > expMs) return false
        }
        return true
    }

    private fun scanInteractiveOrderWindows(
        eventPkg: String,
        bypassBgThrottle: Boolean,
        allowBurst: Boolean,
        eventSourceNode: AccessibilityNodeInfo? = null
    ) {

        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (!isAutoScanPermittedNow(prefs)) return

        // Allow scanning all floating overlay windows (Uber Trip Radar / Ola popups over Launcher/Maps/Lockscreen)
        val directAppKey = if (eventPkg.isNotEmpty() && eventPkg != packageName) {
            resolveEnabledAppKey(eventPkg, prefs)
        } else {
            null
        }
        if (directAppKey == null) {
            if (!hasAnyEnabledApp(prefs)) return
            val nowScan = System.currentTimeMillis()
            if (!bypassBgThrottle && nowScan - lastBgScanTimestamp < 70L) return
            lastBgScanTimestamp = nowScan
        }
        if (allowBurst && (directAppKey != null || bypassBgThrottle)) {
            scheduleOverlayBurstRescans()
        }

        val (screenW, screenH) = getRealScreenSize()
        val windowNodesMap = linkedMapOf<Int, Pair<String, MutableList<NodeItem>>>()
        val windowOccludedMap = linkedMapOf<Int, MutableList<NodeItem>>()
        val windowRootsMap = linkedMapOf<Int, AccessibilityNodeInfo>()
        val windowLayers = linkedMapOf<Int, Int>()

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                val windowList = windows
                if (windowList != null && windowList.isNotEmpty()) {
                    for ((winIdx, window) in windowList.withIndex()) {
                        var winPkg = ""
                        try {
                            if (window.type == android.view.accessibility.AccessibilityWindowInfo.TYPE_INPUT_METHOD) continue
                            val winBounds = Rect()
                            try {
                                window.getBoundsInScreen(winBounds)
                            } catch (_: Exception) {}
                            val root = try {
                                window.root
                            } catch (_: Exception) {
                                null
                            }
                            if (root == null) {
                                if (FloatingOverlayService.isOwnOverlayWindowBounds(winBounds)) {
                                    continue
                                }
                                continue
                            }
                            try { root.refresh() } catch (_: Exception) {}
                            winPkg = try {
                                root.packageName?.toString()?.trim().orEmpty()
                            } catch (_: Exception) {
                                ""
                            }
                            if (winPkg == packageName || winPkg == "com.android.systemui") continue
                            if (winPkg.contains("smartcapture", ignoreCase = true) ||
                                winPkg.contains("screenshot", ignoreCase = true) ||
                                winPkg.contains("screencap", ignoreCase = true)
                            ) {
                                continue
                            }

                            val winKey = try { window.id } catch (_: Exception) { winIdx }
                            val list = mutableListOf<NodeItem>()
                            val occludedList = mutableListOf<NodeItem>()
                            var winAppKey = if (winPkg.isNotEmpty() && winPkg != "android") {
                                resolveEnabledAppKey(winPkg, prefs)
                            } else {
                                null
                            }

                            if (winAppKey != null) {
                                collectVisibleNodes(winKey, root, list, screenW, screenH, occludedList = occludedList)
                            } else if (winPkg.isEmpty() || winPkg == "android" ||
                                window.type == android.view.accessibility.AccessibilityWindowInfo.TYPE_SYSTEM ||
                                window.type == android.view.accessibility.AccessibilityWindowInfo.TYPE_ACCESSIBILITY_OVERLAY ||
                                ((window.isActive || window.isFocused || window.layer > 0) &&
                                    !winPkg.contains("launcher", ignoreCase = true) &&
                                    !winPkg.contains("chrome", ignoreCase = true) &&
                                    !winPkg.contains("intentresolver", ignoreCase = true))
                            ) {
                                // Some OEM SYSTEM_ALERT_WINDOW / lockscreen overlays omit root.packageName
                                collectVisibleNodes(winKey, root, list, screenW, screenH, occludedList = occludedList)
                                winAppKey = inferEnabledAppKeyFromNodes(prefs, list + occludedList)
                            }
                            if (winAppKey == null) continue

                            if (list.isNotEmpty() || occludedList.isNotEmpty()) {
                                windowNodesMap[winKey] = Pair(winAppKey, list)
                                if (occludedList.isNotEmpty()) {
                                    windowOccludedMap[winKey] = occludedList
                                }
                                windowRootsMap[winKey] = root
                                windowLayers[winKey] = window.layer
                            }
                        } catch (e: Exception) {
                            logOnce(prefs, "WIN ERR [$winIdx/$winPkg]: ${e.javaClass.simpleName}: ${e.message?.take(50)}")
                        }
                    }
                }
            }
            if (eventSourceNode != null) {
                try {
                    val srcRoot = resolveRootNode(eventSourceNode)
                    if (srcRoot != null) {
                        try { srcRoot.refresh() } catch (_: Exception) {}
                        val srcPkg = try { srcRoot.packageName?.toString()?.trim().orEmpty() } catch (_: Exception) { "" }
                        if (srcPkg != packageName && srcPkg != "com.android.systemui") {
                            val srcWinId = try { srcRoot.windowId } catch (_: Exception) { 999 }
                            val alreadyScanned = (windowNodesMap[srcWinId]?.second?.size ?: 0) +
                                (windowOccludedMap[srcWinId]?.size ?: 0)
                            val isPorterSource = directAppKey == "porter" ||
                                srcPkg.contains("porter", ignoreCase = true) ||
                                eventPkg.contains("porter", ignoreCase = true)
                            if (alreadyScanned < 3 || isPorterSource) {
                                val list = mutableListOf<NodeItem>()
                                val occludedList = mutableListOf<NodeItem>()
                                collectVisibleNodes(srcWinId, srcRoot, list, screenW, screenH, occludedList = occludedList)
                                val combinedSrc = list + occludedList
                                val srcAppKey = directAppKey
                                    ?: (if (srcPkg.isNotEmpty() && srcPkg != "android") resolveEnabledAppKey(srcPkg, prefs) else null)
                                    ?: inferEnabledAppKeyFromNodes(prefs, combinedSrc)
                                if (srcAppKey != null && combinedSrc.isNotEmpty()) {
                                    val existingNodes = (windowNodesMap[srcWinId]?.second ?: emptyList()) +
                                        (windowOccludedMap[srcWinId] ?: emptyList())
                                    val srcHasPopupSignal = combinedSrc.any {
                                        val l = it.text.lowercase(Locale.getDefault())
                                        kmAnchorRegex.containsMatchIn(it.text) ||
                                            porterAcceptCountdownRegex.containsMatchIn(l) ||
                                            l.contains("swipe to accept") ||
                                            l.contains("slide to accept")
                                    }
                                    if (alreadyScanned < 3 || srcHasPopupSignal || combinedSrc.size > existingNodes.size) {
                                        val targetKey = if (windowNodesMap.containsKey(srcWinId) && !srcHasPopupSignal) srcWinId else srcWinId
                                        windowNodesMap[targetKey] = Pair(srcAppKey, list)
                                        if (occludedList.isNotEmpty()) {
                                            windowOccludedMap[targetKey] = occludedList
                                        }
                                        windowRootsMap[targetKey] = srcRoot
                                        windowLayers[targetKey] = maxOf(windowLayers[targetKey] ?: 0, 999)
                                    }
                                }
                            }
                        }
                    }
                } catch (_: Exception) {}
            }
            // Always also check rootInActiveWindow (Dialog / Overlay popups may appear in active root before windows list updates)
            try {
                val activeRoot = rootInActiveWindow
                if (activeRoot != null) {
                    try { activeRoot.refresh() } catch (_: Exception) {}
                    val rootPkg = activeRoot.packageName?.toString()?.trim().orEmpty()
                    if (rootPkg != packageName && rootPkg != "com.android.systemui") {
                        val activeWinId = try { activeRoot.windowId } catch (_: Exception) { -777 }
                        val rootAppKey = if (rootPkg.isNotEmpty() && rootPkg != "android") {
                            resolveEnabledAppKey(rootPkg, prefs)
                        } else {
                            null
                        }
                        if (windowNodesMap.isEmpty() || !windowNodesMap.containsKey(activeWinId) || rootAppKey == "porter") {
                            val list = mutableListOf<NodeItem>()
                            val occludedList = mutableListOf<NodeItem>()
                            collectVisibleNodes(activeWinId, activeRoot, list, screenW, screenH, occludedList = occludedList)
                            val combinedActive = list + occludedList
                            val resolvedActiveKey = rootAppKey ?: inferEnabledAppKeyFromNodes(prefs, combinedActive)
                            if (resolvedActiveKey != null && combinedActive.isNotEmpty()) {
                                val existingCount = (windowNodesMap[activeWinId]?.second?.size ?: 0) +
                                    (windowOccludedMap[activeWinId]?.size ?: 0)
                                if (!windowNodesMap.containsKey(activeWinId) || combinedActive.size > existingCount) {
                                    windowNodesMap[activeWinId] = Pair(resolvedActiveKey, list)
                                    if (occludedList.isNotEmpty()) {
                                        windowOccludedMap[activeWinId] = occludedList
                                    }
                                    windowRootsMap[activeWinId] = activeRoot
                                    windowLayers[activeWinId] = maxOf(windowLayers[activeWinId] ?: 0, 1000)
                                }
                            }
                        }
                    }
                }
            } catch (_: Exception) {}
        } catch (_: Exception) {
            return
        }

        if (windowNodesMap.isEmpty()) return

        // Group windows by appKey (checking directAppKey first if present)
        val orderedAppKeys = windowNodesMap.values.map { it.first }.distinct()
            .sortedByDescending { if (it == directAppKey) 1 else 0 }

        for (candidateAppKey in orderedAppKeys) {
            val remoteRule = getRemoteRuleFor(prefs, candidateAppKey)
            if (remoteRule != null && !remoteRule.optBoolean("globally_enabled", true)) continue

            if (candidateAppKey == "porter") {
                val porterWindows = windowNodesMap.entries
                    .filter { it.value.first == "porter" }
                    .sortedByDescending { windowLayers[it.key] ?: 0 }

                fun tryEvaluatePorterPool(
                    visiblePool: List<NodeItem>,
                    fullPool: List<NodeItem>,
                    rootsToInspect: List<AccessibilityNodeInfo>
                ): Int {
                    if (fullPool.isEmpty()) return -2
                    if (isPorterActiveTripVisible(fullPool)) {
                        debugTrace(prefs, "PORTER: Active trip screen (skipping scan)")
                        return -2
                    }
                    if (isPorterDashboardOnly(fullPool)) {
                        return -3
                    }
                    val foundAccept = findAcceptNode(visiblePool, candidateAppKey, remoteRule, screenH, fullPool)
                        ?: findAcceptNode(fullPool, candidateAppKey, remoteRule, screenH, fullPool)
                        ?: findPorterSliderViewNode(rootsToInspect, fullPool, screenW, screenH)
                        ?: synthesizePorterPopupSliderNode(fullPool, screenW, screenH)

                    if (foundAccept != null) {
                        if (isConfirmedPorterOrderPopup(fullPool, foundAccept, screenH)) {
                            return processMatchedOrderScreen(
                                prefs = prefs,
                                appKey = candidateAppKey,
                                remoteRule = remoteRule,
                                allNodes = fullPool,
                                acceptNode = foundAccept,
                                screenW = screenW,
                                screenH = screenH
                            )
                        } else {
                            porterDiagSync(
                                prefs,
                                "PORTER GUARD: Rejected [btn=${foundAccept.text.take(16)} y=${foundAccept.bounds.centerY()}/$screenH n=${fullPool.size}]"
                            )
                        }
                    }
                    return -4
                }

                // Pass 1: Evaluate each Porter window cleanly on its own (highest overlay layer first)
                var sawDashboardOnly = false
                for (entry in porterWindows) {
                    val winNodes = entry.value.second.sortedWith(compareBy({ it.bounds.top }, { it.bounds.left }))
                    val occludedNodes = windowOccludedMap[entry.key] ?: emptyList()
                    val combinedWin = if (occludedNodes.isNotEmpty()) {
                        (winNodes + occludedNodes).sortedWith(compareBy({ it.bounds.top }, { it.bounds.left }))
                    } else {
                        winNodes
                    }
                    val roots = listOfNotNull(windowRootsMap[entry.key])
                    val outcome = tryEvaluatePorterPool(winNodes, combinedWin, roots)
                    if (outcome >= 0) return
                    if (outcome == -3) sawDashboardOnly = true
                }

                // Pass 2: If Porter split the popup across multiple windows (e.g. header in one window, slider in another),
                // evaluate the merged Porter nodes across all Porter windows.
                val allPorterVisible = porterWindows.flatMap { it.value.second }
                    .sortedWith(compareBy({ it.bounds.top }, { it.bounds.left }))
                val allPorterMerged = buildList {
                    for (pEntry in porterWindows) {
                        addAll(pEntry.value.second)
                        addAll(windowOccludedMap[pEntry.key] ?: emptyList())
                    }
                }.sortedWith(compareBy({ it.bounds.top }, { it.bounds.left }))
                val allPorterRoots = porterWindows.mapNotNull { windowRootsMap[it.key] }

                if (porterWindows.size > 1) {
                    val mergedOutcome = tryEvaluatePorterPool(allPorterVisible, allPorterMerged, allPorterRoots)
                    if (mergedOutcome >= 0) return
                    if (mergedOutcome == -3) sawDashboardOnly = true
                }

                if (sawDashboardOnly && isPorterDashboardOnly(allPorterMerged)) {
                    debugTrace(prefs, "PORTER: Home/Dashboard idle [win=${porterWindows.size}, n=${allPorterMerged.size}]")
                } else if (allPorterMerged.isNotEmpty() && !isPorterDashboardOnly(allPorterMerged)) {
                    val sample = allPorterMerged
                        .filter { !isPorterDashboardNode(it.text) }
                        .take(5)
                        .joinToString(" | ") { "${it.text.take(18)}@${it.bounds.centerY()}" }
                    porterDiagSync(prefs, "PORTER SCAN: Popup not matched [win=${porterWindows.size}, n=${allPorterMerged.size}: $sample]")
                }
                continue
            }

            val matchingWindows = windowNodesMap.entries
                .filter { it.value.first == candidateAppKey }
                .sortedByDescending { windowLayers[it.key] ?: 0 }
            if (matchingWindows.isEmpty()) continue

            // Evaluate top-most interactive/overlay windows individually first so background main screens never mix
            for ((winId, pair) in matchingWindows) {
                val winNodes = pair.second
                val occludedNodes = windowOccludedMap[winId] ?: emptyList()
                if (winNodes.isEmpty() && occludedNodes.isEmpty()) continue
                var tapCandidates = findGeneralAcceptCandidates(winNodes, candidateAppKey, remoteRule, screenH)
                var evalAllNodes: List<NodeItem> = winNodes
                if (tapCandidates.isEmpty() && (candidateAppKey == "uber" || candidateAppKey == "ola")) {
                    // Fallback: Compose/custom pointer modifiers or animated progress overlay can mark button disabled/occluded
                    val combinedWin = (winNodes + occludedNodes)
                        .sortedWith(compareBy({ it.bounds.top }, { it.bounds.left }))
                    tapCandidates = findGeneralAcceptCandidates(
                        combinedWin,
                        candidateAppKey,
                        remoteRule,
                        screenH,
                        relaxedEnabled = true
                    )
                    if (tapCandidates.isNotEmpty()) {
                        evalAllNodes = combinedWin
                    }
                } else if (tapCandidates.isEmpty() && occludedNodes.isNotEmpty()) {
                    // Fallback: progress-bar overlay animation over Match/Confirm button can mark leaf isVisibleToUser=false
                    tapCandidates = findGeneralAcceptCandidates(
                        occludedNodes,
                        candidateAppKey,
                        remoteRule,
                        screenH,
                        relaxedEnabled = true
                    )
                    if (tapCandidates.isNotEmpty()) {
                        evalAllNodes = (winNodes + occludedNodes)
                            .sortedWith(compareBy({ it.bounds.top }, { it.bounds.left }))
                    }
                }
                if (tapCandidates.isNotEmpty()) {
                    if (evaluateGeneralCandidates(
                            prefs = prefs,
                            appKey = candidateAppKey,
                            remoteRule = remoteRule,
                            allNodes = evalAllNodes,
                            candidates = tapCandidates,
                            screenW = screenW,
                            screenH = screenH
                        )
                    ) {
                        return
                    }
                }
            }

            if (matchingWindows.size > 1) {
                val appNodes = mutableListOf<NodeItem>()
                for ((_, pair) in matchingWindows) {
                    appNodes.addAll(pair.second)
                }
                if (appNodes.isEmpty()) continue
                appNodes.sortWith(compareBy({ it.bounds.top }, { it.bounds.left }))

                val tapCandidates = findGeneralAcceptCandidates(appNodes, candidateAppKey, remoteRule, screenH)
                if (tapCandidates.isNotEmpty()) {
                    if (evaluateGeneralCandidates(
                            prefs = prefs,
                            appKey = candidateAppKey,
                            remoteRule = remoteRule,
                            allNodes = appNodes,
                            candidates = tapCandidates,
                            screenW = screenW,
                            screenH = screenH
                        )
                    ) {
                        return
                    }
                }
            }
        }
    }

    private fun isAppSelectableAndEnabled(prefs: SharedPreferences, appKey: String): Boolean {
        val selected = (prefs.getString("flutter.selected_apps", "porter,rapido,ola,uber") ?: "porter,rapido,ola,uber")
            .lowercase(Locale.getDefault())
            .split(",")
            .map { it.trim() }
            .toSet()
        if (!selected.contains(appKey)) return false
        if (!prefs.getBoolean("flutter.${appKey}_enabled", false)) return false
        val rule = getRemoteRuleFor(prefs, appKey)
        return rule == null || rule.optBoolean("globally_enabled", true)
    }

    private fun evaluateGeneralCandidates(
        prefs: SharedPreferences,
        appKey: String,
        remoteRule: JSONObject?,
        allNodes: List<NodeItem>,
        candidates: List<NodeItem>,
        screenW: Int,
        screenH: Int
    ): Boolean {
        val cooldownMs = (remoteRule?.optLong("cooldown_ms", 2500L) ?: 2500L).coerceAtLeast(1000L)
        val now = System.currentTimeMillis()
        if (now - lastActionTimestamp < cooldownMs) return false

        val vehicleType = prefs.getString("flutter.selected_vehicle", "2w") ?: "2w"
        val displayTitle = appKey.uppercase(Locale.getDefault())

        val minFareEnabled = prefs.getBoolean("flutter.${appKey}_min_fare_enabled", true)
        val minFare = prefs.getString("flutter.${appKey}_min_fare", "50")?.toDoubleOrNull() ?: 50.0
        val pickupRangeEnabled = prefs.getBoolean("flutter.${appKey}_pickup_enabled", false)
        val maxPickupKm = prefs.getString("flutter.${appKey}_max_pickup", "3.0")?.toDoubleOrNull() ?: 3.0
        val dropRangeEnabled = prefs.getBoolean("flutter.${appKey}_drop_range_enabled", false)
        val maxDropKm = prefs.getString("flutter.${appKey}_max_drop", "15.0")?.toDoubleOrNull() ?: 15.0
        val subCount = prefs.getString("flutter.${appKey}_sub_count", "0")?.toIntOrNull() ?: 0
        val mode = remoteRule?.optString("accept_mode", "")?.lowercase(Locale.getDefault()).orEmpty()
        val useSwipe = mode == "swipe"

        var lastSkipReason: String? = null

        for (idx in candidates.indices) {
            val acceptNode = candidates[idx]
            val sameWin = allNodes.filter { it.windowId == acceptNode.windowId }
            val pool = if (sameWin.size >= 3) sameWin else allNodes

            // Isolate ONLY this order card's vertical slice so Card 1 & Card 2 never mix
            val sliceTop = if (idx == 0) {
                (screenH * 0.03).toInt()
            } else {
                candidates[idx - 1].bounds.bottom + dpToPx(2)
            }
            val cardNodes = pool.filter {
                it.bounds.top >= sliceTop &&
                    it.bounds.bottom <= acceptNode.bounds.top + dpToPx(10) &&
                    it != acceptNode
            }.sortedWith(compareBy({ it.bounds.top }, { it.bounds.left }))

            val evalNodes = cardNodes.ifEmpty { pool.filter { it.bounds.bottom <= acceptNode.bounds.top + dpToPx(12) } }

            val fareMatch = extractGeneralFare(evalNodes, acceptNode, screenW, screenH, isFirstCard = (idx == 0), appKey = appKey)
            val fare = fareMatch?.amount

            val locSplit = extractPorterLocations(evalNodes, acceptNode, fareMatch?.bottomY ?: sliceTop)
            val fallbackDistances = extractDistancesKm(evalNodes)
            val pickupKm = locSplit.pickupKm ?: fallbackDistances.getOrNull(0)
            val dropKm = locSplit.dropKm ?: fallbackDistances.getOrNull(1)

            if (pickupRangeEnabled && pickupKm != null && pickupKm > maxPickupKm) {
                lastSkipReason = "$displayTitle SKIP: Pickup ${pickupKm}km > ${maxPickupKm}km"
                continue
            }

            if (dropRangeEnabled && dropKm != null && dropKm > maxDropKm) {
                lastSkipReason = "$displayTitle SKIP: Drop ${dropKm}km > ${maxDropKm}km"
                continue
            }

            var matchedSubLabel = ""
            if (subCount > 0) {
                val subStates = BooleanArray(subCount) { sIdx ->
                    prefs.getBoolean("flutter.${appKey}_sub_$sIdx", true)
                }
                if (subStates.any { it }) {
                    val cardLower = evalNodes.joinToString(" | ") { it.text }.lowercase(Locale.getDefault())
                    val detectedSub = detectSubCategory(appKey, vehicleType, cardLower, subCount)
                    if (detectedSub.index in 0 until subCount && !subStates[detectedSub.index]) {
                        lastSkipReason = "$displayTitle SKIP: ${detectedSub.label} is OFF"
                        continue
                    }
                    matchedSubLabel = "${detectedSub.label} | "
                }
            }

            val cardCombinedLower = evalNodes.joinToString(" | ") { it.text }.lowercase(Locale.getDefault())
            val locOutcome = evaluatePickupDropFilter(
                prefs = prefs,
                appKey = appKey,
                displayTitle = displayTitle,
                lowerCombined = cardCombinedLower,
                locationSplit = locSplit
            )
            if (locOutcome.active) {
                if (!locOutcome.passed) {
                    lastSkipReason = locOutcome.skipReason
                    continue
                }
            } else if (minFareEnabled) {
                if (fare == null) {
                    lastSkipReason = "$displayTitle WAIT: Fare not detected"
                    continue
                }
                if (fare < minFare) {
                    lastSkipReason = "$displayTitle SKIP: Fare ₹${fare.toInt()} < ₹${minFare.toInt()}"
                    continue
                }
            }

            val hasConcreteOfferEvidence = (fare != null || pickupKm != null || dropKm != null)
            if (!hasConcreteOfferEvidence) {
                lastSkipReason = "$displayTitle WAIT: Waiting for offer fare or distance details"
                continue
            }

            val (fallbackPick, fallbackDrop) = extractOrderAddresses(evalNodes)
            val pickupAddr = locSplit.cleanPickup.ifEmpty { fallbackPick }
            val dropAddr = locSplit.cleanDrop.ifEmpty { fallbackDrop }

            lastActionTimestamp = now
            executeAcceptAndRecord(
                prefs = prefs,
                appKey = appKey,
                displayTitle = displayTitle,
                acceptNode = acceptNode,
                remoteRule = remoteRule,
                screenW = screenW,
                screenH = screenH,
                matchedSubLabel = matchedSubLabel,
                fare = fare,
                pickupKm = pickupKm,
                dropKm = dropKm,
                pickupAddr = pickupAddr,
                dropAddr = dropAddr,
                areaHint = locOutcome.matchedHint
            )
            return true
        }

        if (lastSkipReason != null) {
            logOnce(prefs, lastSkipReason)
        }
        return false
    }

    private fun processMatchedOrderScreen(
        prefs: SharedPreferences,
        appKey: String,
        remoteRule: JSONObject?,
        allNodes: List<NodeItem>,
        acceptNode: NodeItem,
        screenW: Int,
        screenH: Int
    ): Int {

        // Isolate nodes in the same window as acceptNode, falling back to allNodes if fare lies in an adjacent window
        val sameWindowNodes = allNodes.filter { it.windowId == acceptNode.windowId }
        val activeNodes = if (sameWindowNodes.size >= 3) sameWindowNodes else allNodes

        val vehicleType = prefs.getString("flutter.selected_vehicle", "2w") ?: "2w"
        val displayTitle = appKey.uppercase(Locale.getDefault())

        // Never proceed for Porter unless this is a confirmed Order Popup card (100% Home Page lockout)
        if (appKey == "porter" && !isConfirmedPorterOrderPopup(allNodes, acceptNode, screenH)) {
            debugTrace(prefs, "PORTER SKIP: Not an order popup card (dashboard/home guarded)")
            return 0
        }

        // 2. Parse Fare & Pickup/Drop Blocks purely from Accessibility nodes
        val fareMatch = extractPorterFareAndBottomY(activeNodes, acceptNode, screenH)
            ?: if (activeNodes !== allNodes) extractPorterFareAndBottomY(allNodes, acceptNode, screenH) else null
        val fare = fareMatch?.amount

        val locationSplit = extractPorterLocations(activeNodes, acceptNode, fareMatch?.bottomY ?: 0)
        val pickupKm = locationSplit.pickupKm
        val dropKm = locationSplit.dropKm

        // Cooldown guard (allow fast Porter retry swipe if popup remained open after first swipe)
        val defaultCooldown = if (appKey == "porter") 3000L else 2500L
        val cooldownMs = (remoteRule?.optLong("cooldown_ms", defaultCooldown) ?: defaultCooldown)
            .coerceAtLeast(1000L)
        val now = System.currentTimeMillis()
        if (appKey == "porter" && now < porterVerifyPendingUntilMs) {
            return 0
        }
        val porterCardSig = if (appKey == "porter") {
            "porter:${fare?.toInt() ?: 0}:${pickupKm ?: -1}:${dropKm ?: -1}:${locationSplit.cleanPickup.take(18)}"
        } else {
            ""
        }
        val isPorterRetry = (appKey == "porter") &&
            porterCardSig == lastPorterCardSignature &&
            lastPorterCardAttempts in 1..2 &&
            !lastPorterCardAccepted &&
            (now - lastPorterCardAtMs) in 320L..12000L
        if (!isPorterRetry && now - lastActionTimestamp < cooldownMs) {
            return 0
        }

        val minFareEnabled = prefs.getBoolean("flutter.${appKey}_min_fare_enabled", true)
        val minFare = prefs.getString("flutter.${appKey}_min_fare", "50")?.toDoubleOrNull() ?: 50.0

        val pickupRangeEnabled = prefs.getBoolean("flutter.${appKey}_pickup_enabled", false)
        val maxPickupKm = prefs.getString("flutter.${appKey}_max_pickup", "3.0")?.toDoubleOrNull() ?: 3.0

        val dropRangeEnabled = prefs.getBoolean("flutter.${appKey}_drop_range_enabled", false)
        val maxDropKm = prefs.getString("flutter.${appKey}_max_drop", "15.0")?.toDoubleOrNull() ?: 15.0

        // Filter A: Pickup Range
        if (pickupRangeEnabled && pickupKm != null && pickupKm > maxPickupKm) {
            val msg = "$displayTitle SKIP: Pickup ${pickupKm}km > ${maxPickupKm}km"
            debugTrace(prefs, msg)
            logOnce(prefs, msg)
            return 0
        }

        // Filter B: Drop Range
        if (dropRangeEnabled && dropKm != null && dropKm > maxDropKm) {
            val msg = "$displayTitle SKIP: Drop ${dropKm}km > ${maxDropKm}km"
            debugTrace(prefs, msg)
            logOnce(prefs, msg)
            return 0
        }

        // Filter C: Platform + Vehicle Sub-Toggles
        val combinedText = activeNodes.joinToString(" | ") { it.text }
        val lowerCombined = combinedText.lowercase(Locale.getDefault())
        val subCount = prefs.getString("flutter.${appKey}_sub_count", "0")?.toIntOrNull() ?: 0
        var matchedSubLabel = ""

        if (subCount > 0) {
            val subStates = BooleanArray(subCount) { idx ->
                prefs.getBoolean("flutter.${appKey}_sub_$idx", true)
            }
            if (subStates.any { it }) {
                val detectedSub = detectSubCategory(appKey, vehicleType, lowerCombined, subCount)
                if (detectedSub.index in 0 until subCount && !subStates[detectedSub.index]) {
                    val msg = "$displayTitle SKIP: ${detectedSub.label} is OFF"
                    debugTrace(prefs, msg)
                    logOnce(prefs, msg)
                    return 0
                }
                matchedSubLabel = "${detectedSub.label} | "
            }
        }

        // Filter D: Unified Pickup & Drop Location Filters (auto-bypass Min Fare when ON)
        val locOutcome = evaluatePickupDropFilter(
            prefs = prefs,
            appKey = appKey,
            displayTitle = displayTitle,
            lowerCombined = lowerCombined,
            locationSplit = locationSplit
        )
        val matchedAreaHint = locOutcome.matchedHint
        if (locOutcome.active) {
            if (!locOutcome.passed) {
                val msg = locOutcome.skipReason ?: "$displayTitle SKIP: Location did not match"
                debugTrace(prefs, msg)
                logOnce(prefs, msg)
                return 0
            }
        } else if (minFareEnabled) {
            if (fare == null) {
                val topSample = allNodes
                    .filter { it.bounds.bottom <= acceptNode.bounds.top + dpToPx(8) && !isPorterDashboardNode(it.text) }
                    .sortedBy { it.bounds.top }
                    .take(5)
                    .joinToString(" | ") { it.text.take(16) }
                debugTrace(prefs, "$displayTitle WAIT: Fare not detected [n=${allNodes.size}: $topSample]")
                logOnce(prefs, "$displayTitle WAIT: Fare not detected")
                return -1
            }
            if (fare < minFare) {
                val msg = "$displayTitle SKIP: Fare ₹${fare.toInt()} < ₹${minFare.toInt()}"
                debugTrace(prefs, msg)
                logOnce(prefs, msg)
                return 0
            }
        }

        // Allow up to 3 precision swipes on the same visible Porter card (exact thumb -> 0.115W -> 0.178W)
        var porterRecordOrder = true
        var porterSwipeStartXFraction: Float? = null
        var porterSwipeAttempt = 1
        if (appKey == "porter") {
            if (porterCardSig == lastPorterCardSignature && (now - lastPorterCardAtMs) < 12000L) {
                if ((now - lastPorterCardAtMs) < 320L) {
                    return 0
                }
                if (lastPorterCardAttempts >= 3) {
                    porterDiagSync(prefs, "PORTER: Max 3 swipe attempts for same card")
                    return 0
                }
                lastPorterCardAttempts += 1
                porterSwipeAttempt = lastPorterCardAttempts
                porterRecordOrder = !lastPorterCardAccepted
                porterSwipeStartXFraction = if (lastPorterCardAttempts == 2) 0.115f else 0.178f
            } else {
                lastPorterCardSignature = porterCardSig
                lastPorterCardAttempts = 1
                porterSwipeAttempt = 1
                lastPorterCardAccepted = false
                porterRecordOrder = true
                porterSwipeStartXFraction = null
            }
            lastPorterCardAtMs = now
        }

        // Pre-compute address & order metadata before gesture executes (nodes can recycle asynchronously)
        val (pickupAddr, rawDropAddr) = if (locationSplit.cleanPickup.isNotEmpty() || locationSplit.cleanDrop.isNotEmpty()) {
            Pair(locationSplit.cleanPickup, locationSplit.cleanDrop)
        } else {
            extractOrderAddresses(activeNodes)
        }

        lastActionTimestamp = now
        val resolvedDrop = if (rawDropAddr.isNotEmpty()) rawDropAddr else (matchedAreaHint ?: "")
        porterDiagSync(
            prefs,
            "$displayTitle MATCH [₹${fare?.toInt() ?: 0}, p=${pickupKm ?: -1}, d=${dropKm ?: -1}, att=$porterSwipeAttempt, btn=${acceptNode.text.take(14)}]"
        )
        executeAcceptAndRecord(
            prefs = prefs,
            appKey = appKey,
            displayTitle = displayTitle,
            acceptNode = acceptNode,
            remoteRule = remoteRule,
            screenW = screenW,
            screenH = screenH,
            matchedSubLabel = matchedSubLabel,
            fare = fare,
            pickupKm = pickupKm,
            dropKm = dropKm,
            pickupAddr = pickupAddr,
            dropAddr = resolvedDrop,
            areaHint = matchedAreaHint,
            recordOrder = porterRecordOrder,
            swipeStartXFraction = porterSwipeStartXFraction,
            swipeAttempt = porterSwipeAttempt
        )
        return 1
    }

    private fun executeAcceptAndRecord(
        prefs: SharedPreferences,
        appKey: String,
        displayTitle: String,
        acceptNode: NodeItem,
        remoteRule: JSONObject?,
        screenW: Int,
        screenH: Int,
        matchedSubLabel: String,
        fare: Double?,
        pickupKm: Double?,
        dropKm: Double?,
        pickupAddr: String,
        dropAddr: String,
        areaHint: String?,
        recordOrder: Boolean = true,
        swipeStartXFraction: Float? = null,
        swipeAttempt: Int = 1
    ) {
        val speedMode = prefs.getString(
            "flutter.${appKey}_swipe_speed",
            prefs.getString("flutter.porter_swipe_speed", "QUICK") ?: "QUICK"
        ) ?: "QUICK"
        val mode = remoteRule?.optString("accept_mode", "")?.lowercase(Locale.getDefault()).orEmpty()
        val useSwipe = if (mode == "swipe" || mode == "tap") mode == "swipe" else appKey == "porter"

        val handleSuccess: () -> Unit = {
            if (appKey == "porter") {
                lastPorterCardAccepted = true
            }
            if (recordOrder) {
                recordAndSyncAcceptedOrder(
                    prefs = prefs,
                    appKey = appKey,
                    displayTitle = displayTitle,
                    matchedSubLabel = matchedSubLabel,
                    fare = fare,
                    pickupKm = pickupKm,
                    dropKm = dropKm,
                    pickupAddr = pickupAddr,
                    dropAddr = dropAddr,
                    areaHint = areaHint
                )
            }
            debugTrace(
                prefs,
                "$displayTitle ACTION OK [${if (useSwipe) "SWIPE" else "TAP"} ₹${fare?.toInt() ?: 0}${if (recordOrder) "" else " retry"}]"
            )
            if (recordOrder &&
                (appKey == "porter" || appKey == "rapido" || appKey == "ola" || appKey == "uber")
            ) {
                val fareTxt = if (fare != null) "₹${fare.toInt()}" else "Order"
                val verb = if (useSwipe) "Swiped" else "Tapped"
                Toast.makeText(
                    applicationContext,
                    "⚡ RIDOVEXA: $displayTitle $fareTxt $verb!",
                    Toast.LENGTH_SHORT
                ).show()
            }
        }
        val handleCancelled: () -> Unit = {
            lastActionTimestamp = 0L
            porterVerifyPendingUntilMs = 0L
            debugTrace(prefs, "$displayTitle RETRY: Action cancelled")
            logOnce(prefs, "$displayTitle RETRY: Action cancelled, retrying")
        }

        if (useSwipe) {
            if (appKey == "porter") {
                lastPorterRejectionAtMs = 0L
                lastPorterRejectionText = ""
                porterVerifyPendingUntilMs = System.currentTimeMillis() + 1400L
            }
            performPorterSwipeGesture(
                acceptNode = acceptNode,
                screenW = screenW,
                screenH = screenH,
                speedMode = speedMode,
                swipeStartXFraction = swipeStartXFraction,
                swipeAttempt = swipeAttempt,
                prefs = prefs,
                onSuccess = {
                    if (appKey == "porter") {
                        verifyPorterSwipeOutcome(
                            prefs = prefs,
                            displayTitle = displayTitle,
                            remoteRule = remoteRule,
                            screenW = screenW,
                            screenH = screenH,
                            attempt = 1,
                            onVerifiedAccepted = handleSuccess
                        )
                    } else {
                        handleSuccess()
                    }
                },
                onCancelled = handleCancelled
            )
        } else {
            val isGuardedApp = (appKey == "uber" || appKey == "ola")
            performTapAction(
                acceptNode = acceptNode,
                screenW = screenW,
                screenH = screenH,
                speedMode = speedMode,
                allowActionClickBackup = isGuardedApp,
                deferSuccessUntilDismissed = isGuardedApp,
                onSuccess = handleSuccess,
                onCancelled = handleCancelled
            )
        }
    }

    private data class PorterWinVerifySnapshot(
        val nodes: List<NodeItem>,
        val rejectHit: String?,
        val activeTrip: Boolean,
        val dashboardOnly: Boolean
    )

    private fun collectPorterVerifySnapshot(
        prefs: SharedPreferences,
        screenW: Int,
        screenH: Int
    ): PorterWinVerifySnapshot {
        val allNodes = mutableListOf<NodeItem>()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                val windowList = windows
                if (windowList != null) {
                    for ((winIdx, window) in windowList.withIndex()) {
                        try {
                            if (window.type == android.view.accessibility.AccessibilityWindowInfo.TYPE_INPUT_METHOD) continue
                            val root = try { window.root } catch (_: Exception) { null } ?: continue
                            try { root.refresh() } catch (_: Exception) {}
                            val pkg = try { root.packageName?.toString()?.trim().orEmpty() } catch (_: Exception) { "" }
                            if (pkg == packageName || pkg == "com.android.systemui") continue

                            val isPorterWin = (pkg.isNotEmpty() && resolveEnabledAppKey(pkg, prefs) == "porter") ||
                                pkg.contains("porter", ignoreCase = true)

                            val list = mutableListOf<NodeItem>()
                            val occluded = mutableListOf<NodeItem>()
                            val winKey = try { window.id } catch (_: Exception) { winIdx }
                            collectVisibleNodes(winKey, root, list, screenW, screenH, occludedList = occluded)
                            val combined = list + occluded

                            val inferredPorter = !isPorterWin && inferEnabledAppKeyFromNodes(prefs, combined) == "porter"
                            if (isPorterWin || inferredPorter) {
                                allNodes.addAll(combined)
                            }
                        } catch (_: Exception) {}
                    }
                }
            }
            if (allNodes.isEmpty()) {
                val root = rootInActiveWindow
                val pkg = root?.packageName?.toString()?.trim().orEmpty()
                if (root != null && (pkg.contains("porter", ignoreCase = true) || resolveEnabledAppKey(pkg, prefs) == "porter")) {
                    try { root.refresh() } catch (_: Exception) {}
                    val list = mutableListOf<NodeItem>()
                    val occluded = mutableListOf<NodeItem>()
                    collectVisibleNodes(0, root, list, screenW, screenH, occludedList = occluded)
                    allNodes.addAll(list + occluded)
                }
            }
        } catch (_: Exception) {}

        val joinedLower = allNodes.joinToString(" | ") { it.text }.lowercase(Locale.getDefault())
        val rejectHit = porterRejectMarkers.firstOrNull { joinedLower.contains(it) }
        val activeTrip = isPorterActiveTripVisible(allNodes)
        val dashOnly = allNodes.isNotEmpty() && isPorterDashboardOnly(allNodes)
        return PorterWinVerifySnapshot(
            nodes = allNodes,
            rejectHit = rejectHit,
            activeTrip = activeTrip,
            dashboardOnly = dashOnly
        )
    }

    private fun verifyPorterSwipeOutcome(
        prefs: SharedPreferences,
        displayTitle: String,
        remoteRule: JSONObject?,
        screenW: Int,
        screenH: Int,
        attempt: Int,
        onVerifiedAccepted: () -> Unit
    ) {
        val checkDelayMs = if (attempt == 1) 300L else 360L
        mainHandler.postDelayed({
            try {
                val now = System.currentTimeMillis()
                if (now - lastPorterRejectionAtMs <= 3500L) {
                    porterVerifyPendingUntilMs = 0L
                    lastActionTimestamp = 0L
                    val msg = "$displayTitle MISS: ${lastPorterRejectionText.ifEmpty { "Another driver accepted" }}"
                    debugTrace(prefs, msg)
                    logOnce(prefs, msg)
                    return@postDelayed
                }

                val snap = collectPorterVerifySnapshot(prefs, screenW, screenH)
                if (snap.rejectHit != null) {
                    porterVerifyPendingUntilMs = 0L
                    lastActionTimestamp = 0L
                    val msg = "$displayTitle MISS: ${snap.rejectHit}"
                    debugTrace(prefs, msg)
                    logOnce(prefs, msg)
                    return@postDelayed
                }
                if (snap.activeTrip) {
                    porterVerifyPendingUntilMs = 0L
                    lastActionTimestamp = now
                    porterDiagSync(prefs, "PORTER VERIFY OK [trip screen, att=$attempt]")
                    onVerifiedAccepted()
                    return@postDelayed
                }

                // Pure Accessibility check: if the popup slider is STILL on screen, immediately retry next thumb X/speed
                val stillOpen = findAcceptNode(snap.nodes, "porter", remoteRule, screenH, snap.nodes)
                    ?: synthesizePorterPopupSliderNode(snap.nodes, screenW, screenH)
                if (stillOpen != null && isConfirmedPorterOrderPopup(snap.nodes, stillOpen, screenH)) {
                    porterVerifyPendingUntilMs = 0L
                    lastActionTimestamp = 0L
                    val msg = "$displayTitle RETRY: Card still open after swipe"
                    debugTrace(prefs, msg)
                    logOnce(prefs, msg)
                    mainHandler.postDelayed({
                        scanInteractiveOrderWindows(
                            eventPkg = "com.theporter.android.driverapp",
                            bypassBgThrottle = true,
                            allowBurst = false
                        )
                    }, 45L)
                    return@postDelayed
                }

                if (snap.dashboardOnly) {
                    if (attempt < 2) {
                        verifyPorterSwipeOutcome(
                            prefs = prefs,
                            displayTitle = displayTitle,
                            remoteRule = remoteRule,
                            screenW = screenW,
                            screenH = screenH,
                            attempt = attempt + 1,
                            onVerifiedAccepted = onVerifiedAccepted
                        )
                    } else {
                        porterVerifyPendingUntilMs = 0L
                        lastActionTimestamp = 0L
                        val msg = "$displayTitle MISS: Order missed (returned to dashboard)"
                        debugTrace(prefs, msg)
                        logOnce(prefs, msg)
                    }
                    return@postDelayed
                }

                if (attempt < 3) {
                    verifyPorterSwipeOutcome(
                        prefs = prefs,
                        displayTitle = displayTitle,
                        remoteRule = remoteRule,
                        screenW = screenW,
                        screenH = screenH,
                        attempt = attempt + 1,
                        onVerifiedAccepted = onVerifiedAccepted
                    )
                } else {
                    porterVerifyPendingUntilMs = 0L
                    lastActionTimestamp = 0L
                    logOnce(prefs, "$displayTitle MISS: Trip screen did not appear")
                }
            } catch (_: Exception) {
                porterVerifyPendingUntilMs = 0L
            }
        }, checkDelayMs)
    }

    private fun isPorterActiveTripVisible(nodes: List<NodeItem>): Boolean {
        for (item in nodes) {
            val lower = item.text.trim().lowercase(Locale.getDefault())
            if (acceptInSecondsRegex.matches(lower) ||
                porterAcceptCountdownRegex.containsMatchIn(lower) ||
                lower.contains("swipe to accept") ||
                lower.contains("slide to accept") ||
                lower.contains("drag to accept") ||
                lower == "skip" ||
                lower == "skip x"
            ) {
                return false
            }
        }
        for (item in nodes) {
            val lower = item.text.lowercase(Locale.getDefault())
            if (porterActiveTripMarkers.any { lower.contains(it) }) {
                return true
            }
        }
        return false
    }

    private fun isPorterDashboardOnly(nodes: List<NodeItem>): Boolean {
        var hasDashboardMarker = false
        for (item in nodes) {
            val text = item.text.trim()
            val lower = text.lowercase(Locale.getDefault())
            if (!hasDashboardMarker &&
                (lower == "go online" || lower == "go offline" ||
                    porterDashboardMarkers.any { lower.contains(it) })
            ) {
                hasDashboardMarker = true
            }
            if (kmAnchorRegex.containsMatchIn(text)) return false
            if (lower == "pickup" || lower == "drop" ||
                lower == "skip" || lower == "skip x" ||
                lower.contains("swipe to accept") ||
                lower.contains("swipe right to accept") ||
                lower.contains("slide to accept") ||
                lower.contains("slide right to accept") ||
                lower.contains("drag to accept") ||
                lower.contains("accept order") ||
                lower.contains("accept booking") ||
                lower.contains("accept delivery") ||
                acceptInSecondsRegex.matches(lower) ||
                porterAcceptCountdownRegex.containsMatchIn(lower)
            ) {
                return false
            }
        }
        return hasDashboardMarker
    }

    // Only direct duty slider / dashboard card labels count as button-level blockers.
    // Never include background rows like "today's earning" (0.39H) or "ledger balance" (0.45H),
    // because the Porter Order Popup's "Accept in 8s" slider sits directly over them at 0.369H!
    private val porterDirectButtonBlockers = listOf(
        "go offline", "go online", "available orders", "accept and earn", "accept & earn"
    )

    private fun hasDutyOrDashboardNeighbor(
        candidate: NodeItem,
        allNodes: List<NodeItem>,
        screenH: Int
    ): Boolean {
        val cy = candidate.bounds.centerY()
        val ownText = candidate.text.trim()
        val ownLower = ownText.lowercase(Locale.getDefault())
        if (porterDirectButtonBlockers.any { ownLower.contains(it) }) {
            return true
        }
        // Hard block anything sitting in the bottom GO OFFLINE / GO ONLINE duty bar strip (>= 0.90H)
        if (cy >= (screenH * 0.90f).toInt() || candidate.bounds.bottom >= (screenH * 0.95f).toInt()) {
            return true
        }
        // Hard block if a visible GO OFFLINE / GO ONLINE label sits on the same horizontal band as candidate
        for (other in allNodes) {
            if (other === candidate) continue
            val lower = other.text.trim().lowercase(Locale.getDefault())
            if (lower == "go offline" || lower == "go online") {
                if (kotlin.math.abs(other.bounds.centerY() - cy) <= dpToPx(44)) {
                    return true
                }
            }
        }
        // An explicit "Accept in Xs" countdown button outside the GO OFFLINE bar is 100% the Porter Order Popup slider
        if (acceptInSecondsRegex.matches(ownText) || porterAcceptCountdownRegex.containsMatchIn(ownLower)) {
            return false
        }
        // For non-countdown descriptions (e.g. generic "Swipe to Accept"), only check direct children of candidate.node
        // (never walk up cur.parent, which reaches the Activity root containing the background Home Page!)
        val rawNode = candidate.node
        if (rawNode != null) {
            val nTexts = extractNodeReadableTexts(rawNode)
            if (nTexts.any { t ->
                    val tl = t.lowercase(Locale.getDefault())
                    porterDirectButtonBlockers.any { tl.contains(it) }
                }
            ) return true
            val chCount = try { rawNode.childCount } catch (_: Exception) { 0 }
            for (i in 0 until chCount) {
                val ch = try { rawNode.getChild(i) } catch (_: Exception) { null } ?: continue
                val cTexts = extractNodeReadableTexts(ch)
                if (cTexts.any { t ->
                        val tl = t.lowercase(Locale.getDefault())
                        porterDirectButtonBlockers.any { tl.contains(it) }
                    }
                ) return true
            }
        }
        return false
    }

    private fun isConfirmedPorterOrderPopup(
        nodes: List<NodeItem>,
        acceptNode: NodeItem,
        screenH: Int
    ): Boolean {
        val cy = acceptNode.bounds.centerY()
        if (cy !in (screenH * 0.16f).toInt()..(screenH * 0.89f).toInt()) return false
        if (acceptNode.bounds.bottom > (screenH * 0.93f).toInt()) return false
        if (hasDutyOrDashboardNeighbor(acceptNode, nodes, screenH)) return false

        val acceptTop = acceptNode.bounds.top
        val cardMinTop = (acceptTop - (screenH * 0.72f).toInt()).coerceAtLeast(dpToPx(12))
        val cardAbove = nodes.filter {
            it !== acceptNode &&
                it.bounds.top >= cardMinTop &&
                (it.bounds.bottom <= acceptTop + dpToPx(14) || it.bounds.top < acceptTop) &&
                !isPorterDashboardNode(it.text)
        }
        if (cardAbove.isEmpty()) return false

        val kmNodes = cardAbove.filter { kmAnchorRegex.containsMatchIn(it.text) }
        val hasPickupOrDropLabel = cardAbove.any {
            val l = it.text.trim().lowercase(Locale.getDefault())
            l == "pickup" || l == "drop" || l.contains("pickup") || l.contains("drop")
        }
        val hasAddressLine = cardAbove.any { looksLikeAddressText(it.text) }
        val acceptTrim = acceptNode.text.trim()
        val acceptLower = acceptTrim.lowercase(Locale.getDefault())
        val isCountdownButton = acceptInSecondsRegex.matches(acceptTrim) ||
            porterAcceptCountdownRegex.containsMatchIn(acceptTrim) ||
            acceptLower.contains("swipe to accept") ||
            acceptLower.contains("swipe right to accept") ||
            acceptLower.contains("slide to accept")

        val headerCutoffY = kmNodes.minOfOrNull { it.bounds.top } ?: acceptTop
        val hasHeaderFare = cardAbove.any {
            val t = it.text.trim()
            val l = t.lowercase(Locale.getDefault())
            it.bounds.top <= headerCutoffY + dpToPx(24) &&
                !walletNoiseMarkers.any { m -> l.contains(m) } &&
                (standaloneFareRegex.matches(t) ||
                    inlineCurrencyRegex.containsMatchIn(t) ||
                    standaloneNumericFareRegex.matches(t))
        }

        if (kmNodes.isEmpty()) {
            // Even if distance badge is omitted on an instant popup, require explicit slider/countdown + fare or route/address
            return isCountdownButton && (hasHeaderFare || hasPickupOrDropLabel || hasAddressLine)
        }

        val hasSecondKm = kmNodes.size >= 2
        return hasSecondKm || hasPickupOrDropLabel || hasAddressLine || isCountdownButton || hasHeaderFare
    }

    // Tier-2 Accessibility fallback: find Porter's custom wide horizontal slider View in the live Accessibility tree
    // when the custom slider widget hides its "Accept in Xs" label from Accessibility text nodes.
    private fun findPorterSliderViewNode(
        roots: List<AccessibilityNodeInfo>,
        evalNodes: List<NodeItem>,
        screenW: Int,
        screenH: Int
    ): NodeItem? {
        if (roots.isEmpty() || evalNodes.isEmpty() || isPorterActiveTripVisible(evalNodes)) return null

        val popupMinTop = (screenH * 0.03f).toInt().coerceAtLeast(dpToPx(14))
        val popupMaxBottom = (screenH * 0.80f).toInt()
        val popupNodes = evalNodes.filter {
            it.bounds.top >= popupMinTop &&
                it.bounds.bottom <= popupMaxBottom &&
                !isPorterDashboardNode(it.text)
        }
        if (popupNodes.size < 3) return null

        val kmNodes = popupNodes.filter { kmAnchorRegex.containsMatchIn(it.text) }
            .sortedBy { it.bounds.top }
        val hasPickup = popupNodes.any { it.text.lowercase(Locale.getDefault()).contains("pickup") }
        val hasDrop = popupNodes.any { it.text.lowercase(Locale.getDefault()).contains("drop") }
        if (kmNodes.isEmpty() && !(hasPickup && hasDrop)) return null

        val lastAnchor = kmNodes.lastOrNull() ?: popupNodes.last()
        val dropContentBottom = popupNodes
            .filter {
                it.bounds.top >= lastAnchor.bounds.top &&
                    it.bounds.top <= lastAnchor.bounds.bottom + dpToPx(84) &&
                    it.bounds.bottom <= (screenH * 0.78f).toInt()
            }
            .maxOfOrNull { it.bounds.bottom }
            ?: lastAnchor.bounds.bottom

        val skipTopY = evalNodes
            .firstOrNull { item ->
                val l = item.text.trim().lowercase(Locale.getDefault())
                (l == "skip" || l == "skip x" || l.startsWith("skip ")) &&
                    item.bounds.top >= dropContentBottom &&
                    item.bounds.centerY() in (screenH * 0.28f).toInt()..(screenH * 0.94f).toInt()
            }?.bounds?.top

        val dutyTopY = evalNodes
            .firstOrNull { item ->
                val l = item.text.trim().lowercase(Locale.getDefault())
                l == "go offline" || l == "go online"
            }?.bounds?.top

        val minSliderW = (screenW * 0.62f).toInt()
        val minSliderH = dpToPx(36)
        val maxSliderH = dpToPx(96)
        val minCy = (screenH * 0.22f).toInt().coerceAtLeast(dropContentBottom)
        var maxCy = (screenH * 0.88f).toInt()
        if (skipTopY != null) maxCy = minOf(maxCy, skipTopY - dpToPx(10))
        if (dutyTopY != null) maxCy = minOf(maxCy, dutyTopY - dpToPx(46))
        if (maxCy <= minCy) return null

        var bestNode: AccessibilityNodeInfo? = null
        var bestRect: Rect? = null
        var bestScore = Int.MAX_VALUE

        fun visit(node: AccessibilityNodeInfo?, depth: Int) {
            if (node == null || depth > 50) return
            try {
                if (node.isVisibleToUser) {
                    val r = Rect()
                    node.getBoundsInScreen(r)
                    val w = r.width()
                    val h = r.height()
                    val cy = r.centerY()
                    if (w >= minSliderW &&
                        w <= screenW + dpToPx(4) &&
                        h in minSliderH..maxSliderH &&
                        cy in minCy..maxCy &&
                        r.top >= dropContentBottom - dpToPx(8) &&
                        r.bottom <= (screenH * 0.92f).toInt() &&
                        (skipTopY == null || r.bottom <= skipTopY + dpToPx(4)) &&
                        (dutyTopY == null || r.bottom <= dutyTopY - dpToPx(24))
                    ) {
                        val ownTexts = extractNodeReadableTexts(node)
                        val blocked = ownTexts.any { t ->
                            val tl = t.lowercase(Locale.getDefault())
                            porterDirectButtonBlockers.any { tl.contains(it) } ||
                                tl.contains("skip") ||
                                tl.contains("decline") ||
                                tl.contains("reject")
                        }
                        if (!blocked) {
                            val distFromDrop = kotlin.math.abs(r.top - (dropContentBottom + dpToPx(18)))
                            val heightPenalty = kotlin.math.abs(h - dpToPx(50))
                            val interactiveBonus = if (node.isClickable || node.isEnabled) 0 else dpToPx(12)
                            val score = distFromDrop + heightPenalty + interactiveBonus
                            if (score < bestScore) {
                                bestScore = score
                                bestNode = node
                                bestRect = r
                            }
                        }
                    }
                }
            } catch (_: Exception) {}

            val count = try { node.childCount } catch (_: Exception) { 0 }
            for (i in 0 until count) {
                val ch = try { node.getChild(i) } catch (_: Exception) { null } ?: continue
                visit(ch, depth + 1)
            }
        }

        for (root in roots) {
            visit(root, 0)
        }

        val resolvedRect = bestRect ?: return null
        val candidate = NodeItem(
            windowId = lastAnchor.windowId,
            text = "Accept in 8s",
            bounds = resolvedRect,
            node = bestNode
        )
        return if (isConfirmedPorterOrderPopup(evalNodes, candidate, screenH)) candidate else null
    }

    // Tier-3 Accessibility fallback: when Porter's blue slider View is completely unexposed in Accessibility,
    // compute its exact geometry directly from the confirmed popup card's ₹fare + pickup/drop + optional Skip pill.
    private fun synthesizePorterPopupSliderNode(
        nodes: List<NodeItem>,
        screenW: Int,
        screenH: Int
    ): NodeItem? {
        if (nodes.isEmpty() || isPorterActiveTripVisible(nodes)) return null
        val popupMinTop = (screenH * 0.03f).toInt().coerceAtLeast(dpToPx(14))
        val popupMaxBottom = (screenH * 0.80f).toInt()
        val popupNodes = nodes.filter {
            it.bounds.top >= popupMinTop &&
                it.bounds.bottom <= popupMaxBottom &&
                !isPorterDashboardNode(it.text)
        }
        if (popupNodes.size < 3) return null

        val kmNodes = popupNodes.filter { kmAnchorRegex.containsMatchIn(it.text) }
            .sortedBy { it.bounds.top }
        val hasPickup = popupNodes.any { it.text.lowercase(Locale.getDefault()).contains("pickup") }
        val hasDrop = popupNodes.any { it.text.lowercase(Locale.getDefault()).contains("drop") }
        if (kmNodes.isEmpty()) return null
        if (kmNodes.size < 2 && !(hasPickup && hasDrop)) return null

        val firstKmTop = kmNodes.first().bounds.top
        val headerNodes = popupNodes.filter { it.bounds.top <= firstKmTop + dpToPx(20) }
        val hasHeaderFare = headerNodes.any { item ->
            val t = item.text.trim()
            val l = t.lowercase(Locale.getDefault())
            !walletNoiseMarkers.any { l.contains(it) } &&
                (standaloneFareRegex.matches(t) ||
                    inlineCurrencyRegex.containsMatchIn(t) ||
                    (item.bounds.centerX() in (screenW * 0.24f).toInt()..(screenW * 0.76f).toInt() &&
                        standaloneNumericFareRegex.matches(t)))
        }
        if (!hasHeaderFare) return null

        val lastKm = kmNodes.last()
        val dropAddrMaxBottom = popupNodes
            .filter {
                it.bounds.top >= lastKm.bounds.top &&
                    it.bounds.top <= lastKm.bounds.bottom + dpToPx(84) &&
                    it.bounds.bottom <= (screenH * 0.78f).toInt()
            }
            .maxOfOrNull { it.bounds.bottom }
            ?: lastKm.bounds.bottom

        val skipNode = nodes.firstOrNull { item ->
            val l = item.text.trim().lowercase(Locale.getDefault())
            (l == "skip" || l == "skip x" || l.startsWith("skip ")) &&
                item.bounds.top >= dropAddrMaxBottom + dpToPx(24) &&
                item.bounds.centerY() in (screenH * 0.28f).toInt()..(screenH * 0.94f).toInt()
        }
        val dutyTopY = nodes.firstOrNull { item ->
            val l = item.text.trim().lowercase(Locale.getDefault())
            l == "go offline" || l == "go online"
        }?.bounds?.top

        val maxSliderBottom = minOf(
            (screenH * 0.89f).toInt(),
            if (dutyTopY != null) dutyTopY - dpToPx(28) else (screenH * 0.89f).toInt()
        )

        // Measured on real Porter Order Popup (702x1600): drop address bottom = 505px (0.316H),
        // blue "Accept in 8s" slider = 541..641px (height = 50dp), red "Skip X" pill top = 697px (28dp below slider bottom)
        val sliderTop: Int
        val sliderBottom: Int
        if (skipNode != null) {
            sliderBottom = (skipNode.bounds.top - dpToPx(26))
                .coerceIn((screenH * 0.28f).toInt(), maxSliderBottom)
            sliderTop = (sliderBottom - dpToPx(50))
                .coerceAtLeast(dropAddrMaxBottom + dpToPx(8))
        } else {
            sliderTop = (dropAddrMaxBottom + dpToPx(18))
                .coerceIn((screenH * 0.24f).toInt(), (maxSliderBottom - dpToPx(50)).coerceAtLeast((screenH * 0.24f).toInt()))
            sliderBottom = (sliderTop + dpToPx(50))
                .coerceAtMost(maxSliderBottom)
        }
        if (sliderBottom - sliderTop < dpToPx(28)) return null

        val sliderRect = Rect(
            (screenW * 0.06f).toInt(),
            sliderTop,
            (screenW * 0.94f).toInt(),
            sliderBottom
        )
        return NodeItem(
            windowId = lastKm.windowId,
            text = "Accept in 8s",
            bounds = sliderRect,
            node = null
        )
    }

    private val invisibleFormattingRegex = Regex("""[\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]""")

    private fun extractNodeReadableTexts(node: AccessibilityNodeInfo): List<String> {
        val clean = { s: CharSequence? ->
            s?.toString()
                ?.replace(invisibleFormattingRegex, "")
                ?.replace("\u00A0", " ")
                ?.trim()
                .orEmpty()
        }
        val out = ArrayList<String>(2)
        val seen = HashSet<String>(4)
        fun addIfNew(raw: String) {
            if (raw.isNotEmpty() && seen.add(raw.lowercase(Locale.getDefault()))) {
                out.add(raw)
            }
        }
        addIfNew(clean(node.text))
        addIfNew(clean(node.contentDescription))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            addIfNew(clean(node.stateDescription))
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            addIfNew(clean(node.hintText))
        }
        return out
    }

    private fun extractNodeReadableText(node: AccessibilityNodeInfo): String {
        return extractNodeReadableTexts(node).firstOrNull().orEmpty()
    }

    private fun collectVisibleNodes(
        windowId: Int,
        node: AccessibilityNodeInfo?,
        list: MutableList<NodeItem>,
        screenW: Int,
        screenH: Int,
        depth: Int = 0,
        occludedList: MutableList<NodeItem>? = null
    ) {
        if (node == null || depth > 80) return
        if (list.size + (occludedList?.size ?: 0) >= 900) return

        try {
            val texts = extractNodeReadableTexts(node)
            if (texts.isNotEmpty()) {
                val rect = Rect()
                node.getBoundsInScreen(rect)
                if (rect.width() > 4 && rect.height() > 4 &&
                    rect.bottom > 0 && rect.top < screenH &&
                    rect.right > 0 && rect.left < screenW
                ) {
                    val visible = node.isVisibleToUser
                    for (finalStr in texts) {
                        if (visible) {
                            list.add(NodeItem(windowId, finalStr, rect, node))
                        } else if (occludedList != null &&
                            finalStr.length in 1..400 &&
                            rect.width() >= dpToPx(6) &&
                            rect.height() >= dpToPx(6) &&
                            rect.top >= 0 &&
                            rect.bottom <= screenH
                        ) {
                            occludedList.add(NodeItem(windowId, finalStr, rect, node))
                        }
                    }
                }
            }
        } catch (_: Exception) {}

        val count = try { node.childCount } catch (_: Exception) { 0 }
        // Still recurse through children of non-visible wrapper containers (common in Compose/overlay popups)
        for (i in 0 until count) {
            val child = try { node.getChild(i) } catch (_: Exception) { null }
            if (child != null) {
                collectVisibleNodes(windowId, child, list, screenW, screenH, depth + 1, occludedList)
            }
        }
    }

    private fun buildKeywordLists(
        appKey: String,
        remoteRule: JSONObject?
    ): Pair<List<String>, Set<String>> {
        val acceptKeywords = when (appKey) {
            "porter" -> mutableListOf(
                "swipe to accept",
                "slide to accept",
                "drag to accept",
                "accept in",
                "accept order",
                "accept booking",
                "accept delivery",
                "accept"
            )
            "rapido" -> mutableListOf("accept ride", "accept order", "accept delivery", "slide to accept", "accept")
            "ola" -> mutableListOf("accept ride", "accept trip", "accept booking", "accept")
            "uber" -> mutableListOf(
                "confirm", "match", "confirm trip", "confirm ride",
                "confirm delivery", "confirm order", "accept trip",
                "accept ride", "accept delivery", "tap to accept", "accept"
            )
            else -> mutableListOf("swipe to accept", "slide to accept", "accept order", "accept ride", "accept")
        }

        val remoteAccept = remoteRule?.optJSONArray("accept_keywords")
        if (remoteAccept != null && remoteAccept.length() > 0) {
            val parsed = mutableListOf<String>()
            for (i in 0 until remoteAccept.length()) {
                val kw = remoteAccept.optString(i, "").trim().lowercase(Locale.getDefault())
                if (kw.isNotEmpty()) parsed.add(kw)
            }
            if (parsed.isNotEmpty()) {
                acceptKeywords.clear()
                if (appKey == "porter") {
                    for (essential in listOf("swipe to accept", "slide to accept", "accept in", "accept")) {
                        if (!parsed.contains(essential)) acceptKeywords.add(essential)
                    }
                } else if (appKey == "uber") {
                    for (essential in listOf("confirm", "match", "confirm trip", "confirm ride", "confirm delivery", "accept")) {
                        if (!parsed.contains(essential)) acceptKeywords.add(essential)
                    }
                } else if (appKey == "ola" || appKey == "rapido") {
                    if (!parsed.contains("accept")) acceptKeywords.add("accept")
                }
                acceptKeywords.addAll(parsed)
            }
        }

        val rejectKeywords = globalSafetyRejects.toMutableSet()
        val remoteReject = remoteRule?.optJSONArray("reject_keywords")
        if (remoteReject != null) {
            for (i in 0 until remoteReject.length()) {
                val kw = remoteReject.optString(i, "").trim().lowercase(Locale.getDefault())
                if (kw.isNotEmpty()) rejectKeywords.add(kw)
            }
        }
        return Pair(acceptKeywords, rejectKeywords)
    }

    private fun matchesAcceptPhrase(rawText: String, kw: String): Boolean {
        val lower = rawText.trim().lowercase(Locale.getDefault())
        return when {
            kw == "accept" -> exactBareAcceptRegex.matches(lower) ||
                acceptInSecondsRegex.matches(lower) ||
                lower.startsWith("accept for ") ||
                lower.contains("swipe right to accept") ||
                lower.contains("slide right to accept") ||
                lower.contains("drag right to accept")
            kw == "accept in" || kw == "accept in xs" ->
                acceptInSecondsRegex.matches(lower) || porterAcceptCountdownRegex.containsMatchIn(lower)
            kw == "match" -> exactBareMatchRegex.matches(lower)
            kw == "confirm" -> exactBareConfirmRegex.matches(lower)
            kw.contains(" ") -> lower == kw || lower.contains(kw)
            else -> Regex("""\b${Regex.escape(kw)}\b""").containsMatchIn(lower)
        }
    }

    private fun isEffectivelyEnabled(node: AccessibilityNodeInfo?): Boolean {
        if (node == null) return true
        if (node.isEnabled) return true
        var cur = node.parent
        var depth = 0
        while (cur != null && depth < 10) {
            if (cur.isClickable && cur.isEnabled) return true
            cur = cur.parent
            depth++
        }
        return false
    }

    private fun findAcceptNode(
        nodes: List<NodeItem>,
        appKey: String,
        remoteRule: JSONObject?,
        screenH: Int,
        contextNodes: List<NodeItem> = nodes
    ): NodeItem? {
        val (acceptKeywords, rejectKeywords) = buildKeywordLists(appKey, remoteRule)

        val minY = (screenH * 0.16).toInt()
        val maxY = (screenH * 0.89).toInt()
        val maxBottomY = (screenH * 0.93).toInt()
        val prefMinY = (screenH * 0.22).toInt()
        val prefMaxY = (screenH * 0.85).toInt()

        val porterCandidates = nodes.filter { item ->
            val text = item.text.trim()
            val lower = text.lowercase(Locale.getDefault())
            val cy = item.bounds.centerY()
            text.isNotEmpty() &&
                text.length <= 56 &&
                cy in minY..maxY &&
                item.bounds.bottom <= maxBottomY &&
                rejectKeywords.none { r -> lower.contains(r) } &&
                acceptKeywords.any { kw -> matchesAcceptPhrase(text, kw) } &&
                (appKey != "porter" || isConfirmedPorterOrderPopup(contextNodes, item, screenH))
        }
        if (porterCandidates.isEmpty()) return null

        val explicitSlider = porterCandidates.filter { item ->
            val l = item.text.trim().lowercase(Locale.getDefault())
            !exactBareAcceptRegex.matches(l)
        }
        val pool = explicitSlider.ifEmpty { porterCandidates }
        return pool.firstOrNull { it.bounds.centerY() in prefMinY..prefMaxY }
            ?: pool.first()
    }

    private fun findGeneralAcceptCandidates(
        nodes: List<NodeItem>,
        appKey: String,
        remoteRule: JSONObject?,
        screenH: Int,
        relaxedEnabled: Boolean = false
    ): List<NodeItem> {
        val (acceptKeywords, rejectKeywords) = buildKeywordLists(appKey, remoteRule)
        val generalMinY = (screenH * 0.12).toInt()
        val generalMaxY = (screenH * 0.96).toInt()
        return nodes.filter { item ->
            val text = item.text.trim()
            val lower = text.lowercase(Locale.getDefault())
            val cy = item.bounds.centerY()
            text.isNotEmpty() &&
                text.length <= 48 &&
                (relaxedEnabled || isEffectivelyEnabled(item.node)) &&
                cy in generalMinY..generalMaxY &&
                rejectKeywords.none { r -> lower.contains(r) } &&
                acceptKeywords.any { kw -> matchesAcceptPhrase(text, kw) }
        }.sortedBy { it.bounds.centerY() }
    }

    private fun extractPorterFareAndBottomY(
        nodes: List<NodeItem>,
        acceptNode: NodeItem,
        screenH: Int
    ): FareMatch? {
        val acceptTop = acceptNode.bounds.top
        val aboveAccept = nodes.filter {
            it !== acceptNode &&
                (it.bounds.bottom <= acceptTop + dpToPx(10) || it.bounds.top < acceptTop)
        }
        if (aboveAccept.isEmpty()) return null

        // Skip only the system status bar (~14dp); Porter overlay cards show ₹fare right below status bar (~5-12% Y)
        val toolbarSkipY = (screenH * 0.018).toInt().coerceAtLeast(dpToPx(14))
        val cardMinTop = (acceptTop - (screenH * 0.74)).toInt().coerceAtLeast(toolbarSkipY)

        // Find top of the first "(X.X km)" distance badge to isolate header fare vs bottom rows.
        var firstKmTopY = -1
        var firstRouteAnchorTopY = -1
        for (item in aboveAccept) {
            if (item.bounds.top >= cardMinTop && !isPorterDashboardNode(item.text)) {
                if (kmAnchorRegex.containsMatchIn(item.text) &&
                    (firstKmTopY == -1 || item.bounds.top < firstKmTopY)
                ) {
                    firstKmTopY = item.bounds.top
                }
                val l = item.text.trim().lowercase(Locale.getDefault())
                if ((l == "pickup" || l == "drop" || l.contains("pickup") || looksLikeAddressText(item.text)) &&
                    (firstRouteAnchorTopY == -1 || item.bounds.top < firstRouteAnchorTopY)
                ) {
                    firstRouteAnchorTopY = item.bounds.top
                }
            }
        }
        val acceptTrim = acceptNode.text.trim()
        val isExplicitPopupSlider = acceptInSecondsRegex.matches(acceptTrim) ||
            porterAcceptCountdownRegex.containsMatchIn(acceptTrim) ||
            acceptTrim.lowercase(Locale.getDefault()).contains("swipe to accept") ||
            acceptTrim.lowercase(Locale.getDefault()).contains("slide to accept")
        val headerBoundaryY = when {
            firstKmTopY != -1 -> firstKmTopY
            firstRouteAnchorTopY != -1 -> firstRouteAnchorTopY
            isExplicitPopupSlider -> acceptTop
            else -> return null
        }

        val noiseNodes = aboveAccept.filter {
            val l = it.text.lowercase(Locale.getDefault())
            walletNoiseMarkers.any { m -> l.contains(m) }
        }

        fun extractCurrencyFromNonAddressLine(raw: String): Double? {
            for (line in raw.lines()) {
                val trimmedLine = line.trim()
                if (trimmedLine.isEmpty()) continue
                if (trimmedLine.startsWith("-") || trimmedLine.startsWith("−") || trimmedLine.startsWith("+")) continue
                val lowerLine = trimmedLine.lowercase(Locale.getDefault())
                if (walletNoiseMarkers.any { lowerLine.contains(it) } || porterDashboardMarkers.any { lowerLine.contains(it) }) continue
                val sanitized = trimmedLine.replace(perKmRateRegex, " ").trim()
                val sm = standaloneFareRegex.matchEntire(sanitized)
                if (sm != null) {
                    val v = sm.groupValues[1].replace(",", "").toDoubleOrNull()
                    if (v != null && v in 10.0..50000.0) return v
                }
                if (!looksLikeAddressText(sanitized)) {
                    val im = inlineCurrencyRegex.find(sanitized)
                    if (im != null) {
                        val v = im.groupValues[1].replace(",", "").toDoubleOrNull()
                        if (v != null && v in 10.0..50000.0) return v
                    }
                }
            }
            return null
        }

        fun isWalletOrNoise(item: NodeItem): Boolean {
            val trimmed = item.text.trim()
            if (trimmed.startsWith("-") || trimmed.startsWith("−") || trimmed.startsWith("+")) return true
            val firstLine = trimmed.lineSequence().firstOrNull()?.trim().orEmpty()
            val startsWithCurrency = firstLine.startsWith("₹") ||
                firstLine.startsWith("Rs", ignoreCase = true) ||
                firstLine.startsWith("INR", ignoreCase = true)
            if (!startsWithCurrency && looksLikeAddressText(trimmed)) return true
            val l = trimmed.lowercase(Locale.getDefault())
            if (walletNoiseMarkers.any { l.contains(it) } ||
                porterDashboardMarkers.any { l.contains(it) } ||
                perKmRateRegex.containsMatchIn(trimmed)
            ) {
                return true
            }
            // Any fare strictly above the first route/km pickup row is inside the Order Popup header box;
            // never let a background Home Page node in the same windowId poison the popup header fare!
            if (item.bounds.top < headerBoundaryY) {
                return false
            }
            val cy = item.bounds.centerY()
            return noiseNodes.any { n ->
                n.windowId == item.windowId &&
                    kotlin.math.abs(n.bounds.centerY() - cy) <= dpToPx(24)
            }
        }

        // Strict card header candidates: above headerBoundaryY + 20dp, prioritizing horizontally centered header nodes (₹288 at ~0.50W)
        val screenMidX = (acceptNode.bounds.left + acceptNode.bounds.right) / 2
        val cardCandidates = aboveAccept.filter {
            it.bounds.top >= cardMinTop &&
                it.bounds.top <= headerBoundaryY + dpToPx(20) &&
                !isWalletOrNoise(it)
        }.sortedWith(
            compareBy(
                { kotlin.math.abs(it.bounds.centerX() - screenMidX) > dpToPx(96) },
                { it.bounds.top }
            )
        )

        // Pass 1: Standalone currency label inside the card header (highest accuracy, e.g. "₹288", "₹299")
        for (item in cardCandidates) {
            val match = standaloneFareRegex.matchEntire(item.text.trim())
            if (match != null) {
                val valNum = match.groupValues[1].replace(",", "").toDoubleOrNull()
                if (valNum != null && valNum in 10.0..50000.0) {
                    return FareMatch(valNum, item.bounds.bottom)
                }
            }
        }

        // Pass 1.5: Split currency glyph + numeric sibling on the same horizontal row (e.g. TextView("₹") + TextView("299"))
        val currencyOnlyNodes = cardCandidates.filter {
            val l = it.text.trim().lowercase(Locale.getDefault())
            l == "₹" || l == "rs" || l == "rs." || l == "inr"
        }
        for (symNode in currencyOnlyNodes) {
            val symCy = symNode.bounds.centerY()
            val numNeighbor = cardCandidates.firstOrNull { numNode ->
                numNode !== symNode &&
                    kotlin.math.abs(numNode.bounds.centerY() - symCy) <= dpToPx(20) &&
                    numNode.bounds.left >= symNode.bounds.left - dpToPx(6) &&
                    numNode.bounds.left <= symNode.bounds.right + dpToPx(28) &&
                    standaloneNumericFareRegex.matches(numNode.text.trim())
            }
            if (numNeighbor != null) {
                val m = standaloneNumericFareRegex.matchEntire(numNeighbor.text.trim())
                val valNum = m?.groupValues?.get(1)?.replace(",", "")?.toDoubleOrNull()
                if (valNum != null && valNum in 10.0..50000.0) {
                    return FareMatch(valNum, maxOf(symNode.bounds.bottom, numNeighbor.bounds.bottom))
                }
            }
        }

        // Pass 2: Inline/multiline currency inside card header (handles merged Compose/Flutter card nodes too)
        for (item in cardCandidates) {
            if (item.bounds.top > headerBoundaryY + dpToPx(12)) continue
            val lineFare = extractCurrencyFromNonAddressLine(item.text)
            if (lineFare != null) {
                return FareMatch(lineFare, item.bounds.bottom)
            }
        }

        // Pass 3: Standalone numeric header fare when Porter draws '₹' as an ImageView/drawable next to "299"
        for (item in cardCandidates) {
            if (item.bounds.top > headerBoundaryY) continue
            val trimmed = item.text.trim()
            val lower = trimmed.lowercase(Locale.getDefault())
            if (trimmed.contains(":") ||
                trimmed.contains("%") ||
                trimmed.contains("/") ||
                lower.contains("km") ||
                lower.contains("min") ||
                lower.contains("sec") ||
                lower.contains("accept") ||
                lower.contains("order") ||
                lower.contains("wheeler")
            ) {
                continue
            }
            val m = standaloneNumericFareRegex.matchEntire(trimmed)
            if (m != null) {
                val valNum = m.groupValues[1].replace(",", "").toDoubleOrNull()
                if (valNum != null && valNum in 20.0..50000.0) {
                    return FareMatch(valNum, item.bounds.bottom)
                }
            }
        }

        // Pass 4: Wider safe fallback anywhere between cardMinTop and acceptTop (if Porter places ₹fare below route rows)
        val widerCandidates = aboveAccept.filter {
            it.bounds.top >= cardMinTop &&
                it.bounds.bottom <= acceptTop + dpToPx(10) &&
                !isWalletOrNoise(it)
        }.sortedBy { it.bounds.top }
        for (item in widerCandidates) {
            val v = extractCurrencyFromNonAddressLine(item.text)
            if (v != null) {
                return FareMatch(v, item.bounds.bottom)
            }
        }

        return null
    }

    private fun extractGeneralFare(
        cardNodes: List<NodeItem>,
        acceptNode: NodeItem,
        screenW: Int,
        screenH: Int,
        isFirstCard: Boolean,
        appKey: String = ""
    ): FareMatch? {
        val above = cardNodes.filter { it.bounds.bottom <= acceptNode.bounds.top + dpToPx(12) }
            .sortedBy { it.bounds.top }

        fun matchFare(item: NodeItem): FareMatch? {
            val trimmed = item.text.trim()
            val lower = trimmed.lowercase(Locale.getDefault())
            // Skip priority pickup/bonus breakdown lines like "+₹99.47 included for priority pickup"
            if (trimmed.startsWith("+") || trimmed.startsWith("-") || trimmed.startsWith("−")) return null
            if (walletNoiseMarkers.any { lower.contains(it) }) return null
            if (looksLikeAddressText(trimmed)) return null
            // Never mistake Ola's "₹18/km" rate tag next to "₹224" for the trip fare!
            val withoutPerKm = trimmed.replace(perKmRateRegex, " ").trim()
            if (withoutPerKm.isNotEmpty()) {
                val m = inlineCurrencyRegex.find(withoutPerKm)
                if (m != null) {
                    val value = m.groupValues[1].replace(",", "").toDoubleOrNull()
                    if (value != null && value in 10.0..50000.0) {
                        return FareMatch(value, item.bounds.bottom)
                    }
                }
            }
            return null
        }

        // Skip small corner rings (Rapido left-top pill) & Ola's left ride-list rail when card body has the fare
        val mainBodyCandidates = above.filter { item ->
            val rapidoCornerRing = isFirstCard &&
                item.bounds.left < (screenW * 0.16f).toInt() &&
                item.bounds.top < (screenH * 0.19f).toInt() &&
                item.bounds.width() < dpToPx(55)
            val olaLeftRail = appKey == "ola" &&
                item.bounds.left < (screenW * 0.20f).toInt() &&
                item.bounds.right < (screenW * 0.24f).toInt()
            !rapidoCornerRing && !olaLeftRail
        }

        for (pool in listOf(mainBodyCandidates, above)) {
            for (item in pool) {
                matchFare(item)?.let { return it }
            }
        }
        return null
    }

    data class PorterLocationsSplit(
        val pickupBlock: String,
        val dropBlock: String,
        val fallbackCombined: String,
        val cleanPickup: String,
        val cleanDrop: String,
        val pickupKm: Double?,
        val dropKm: Double?
    )

    private fun extractPorterLocations(
        nodes: List<NodeItem>,
        acceptNode: NodeItem,
        fareBottomY: Int
    ): PorterLocationsSplit {
        val defaultMinTop = (acceptNode.bounds.top - dpToPx(380)).coerceAtLeast(0)
        val preScanKm = nodes.filter {
            it.bounds.top >= defaultMinTop &&
                it.bounds.bottom <= acceptNode.bounds.top + dpToPx(6) &&
                it != acceptNode &&
                kmAnchorRegex.containsMatchIn(it.text)
        }.minByOrNull { it.bounds.top }
        var minTop = if (fareBottomY > 0) fareBottomY - dpToPx(6) else defaultMinTop
        if (preScanKm != null && preScanKm.bounds.top < minTop) {
            minTop = (preScanKm.bounds.top - dpToPx(6)).coerceAtLeast(defaultMinTop)
        }
        val locationNodes = nodes.filter {
            it.bounds.top >= minTop &&
                it.bounds.bottom <= acceptNode.bounds.top + dpToPx(6) &&
                it != acceptNode &&
                !isPorterDashboardNode(it.text)
        }.sortedWith(compareBy({ it.bounds.top }, { it.bounds.left }))

        val kmAnchorNodes = locationNodes.filter { kmAnchorRegex.containsMatchIn(it.text) }
            .sortedBy { it.bounds.top }

        val pickKm = kmAnchorNodes.getOrNull(0)?.let { parseKmFromText(it.text) }
        val drpKm = kmAnchorNodes.getOrNull(1)?.let { parseKmFromText(it.text) }

        val pickupNodes: List<NodeItem>
        val dropNodes: List<NodeItem>

        if (kmAnchorNodes.size >= 2) {
            val dropStartY = kmAnchorNodes[1].bounds.top - dpToPx(4)
            pickupNodes = locationNodes.filter { it.bounds.centerY() < dropStartY }
            dropNodes = locationNodes.filter { it.bounds.centerY() >= dropStartY }
        } else {
            val explicitDropIdx = locationNodes.indexOfFirst {
                val l = it.text.lowercase(Locale.getDefault())
                l == "drop" || l == "drop off" || l.startsWith("drop:") || l.startsWith("drop off:") || l.startsWith("deliver to:")
            }
            val addrOnlyNodes = locationNodes.filter { !kmAnchorRegex.matches(it.text.trim()) }
            if (explicitDropIdx > 0) {
                pickupNodes = locationNodes.subList(0, explicitDropIdx)
                dropNodes = locationNodes.subList(explicitDropIdx, locationNodes.size)
            } else if (addrOnlyNodes.size >= 2) {
                val mid = addrOnlyNodes.size / 2
                pickupNodes = addrOnlyNodes.subList(0, mid)
                dropNodes = addrOnlyNodes.subList(mid, addrOnlyNodes.size)
            } else if (locationNodes.size >= 2) {
                val mid = locationNodes.size / 2
                pickupNodes = locationNodes.subList(0, mid)
                dropNodes = locationNodes.subList(mid, locationNodes.size)
            } else {
                val singleLines = locationNodes.joinToString("\n") { it.text }
                    .lines().map { it.trim() }.filter { it.isNotEmpty() }
                val half = (singleLines.size / 2).coerceAtLeast(1)
                val pickStr = singleLines.take(half).joinToString(" ")
                val dropStr = singleLines.drop(half).joinToString(" ")
                return PorterLocationsSplit(
                    pickupBlock = pickStr,
                    dropBlock = dropStr,
                    fallbackCombined = singleLines.joinToString(" "),
                    cleanPickup = cleanAddressSnippet(pickStr),
                    cleanDrop = cleanAddressSnippet(dropStr),
                    pickupKm = pickKm,
                    dropKm = drpKm
                )
            }
        }

        val pickupFull = pickupNodes.joinToString(" ") { it.text }
        val dropFull = dropNodes.joinToString(" ") { it.text }
        val fallbackAll = locationNodes.joinToString(" ") { it.text }

        val cleanPick = cleanAddressBlock(pickupNodes).ifEmpty { cleanAddressSnippet(pickupFull) }
        val cleanDrp = cleanAddressBlock(dropNodes).ifEmpty { cleanAddressSnippet(dropFull) }

        return PorterLocationsSplit(
            pickupBlock = pickupFull,
            dropBlock = dropFull,
            fallbackCombined = fallbackAll,
            cleanPickup = cleanPick,
            cleanDrop = cleanDrp,
            pickupKm = pickKm,
            dropKm = drpKm
        )
    }

    private fun parseKmFromText(text: String): Double? {
        val m = kmAnchorRegex.find(text) ?: return null
        val rawNum = m.groupValues[1].toDoubleOrNull() ?: return null
        val isMeters = m.groupValues[3].isNotEmpty() || m.groupValues[4].isNotEmpty()
        val v = if (isMeters) Math.round((rawNum / 1000.0) * 100.0) / 100.0 else rawNum
        return if (v in 0.0..300.0) v else null
    }

    private fun cleanAddressBlock(nodes: List<NodeItem>): String {
        val parts = mutableListOf<String>()
        val seen = mutableSetOf<String>()
        for (n in nodes) {
            if (isPorterDashboardNode(n.text)) continue
            val cleaned = cleanAddressSnippet(n.text)
            if (cleaned.length >= 4 && seen.add(cleaned.lowercase(Locale.getDefault()))) {
                parts.add(cleaned)
            }
        }
        return parts.joinToString(", ").take(220)
    }

    private fun cleanAddressSnippet(raw: String): String {
        if (isPorterDashboardNode(raw)) return ""
        val stripped = raw
            .replace(perKmRateRegex, " ")
            .replace(kmAnchorRegex, " ")
            .replace(standaloneFareRegex, " ")
            .replace(Regex("""\b\d+\s*(?:hr|hrs|min|mins)\b""", RegexOption.IGNORE_CASE), " ")
            .replace(Regex("""\bcash payment\b|\blong trip\s*\([^)]*\)|\b1\s*stop\b|★\s*\d+(?:\.\d+)?""", RegexOption.IGNORE_CASE), " ")
            .replace(Regex("""\b(?:pickup|pick up|drop|drop off|deliver to)\b\s*:?""", RegexOption.IGNORE_CASE), " ")
            .replace(Regex("""\b(?:available orders|accept and earn|accept & earn|today'?s earning|ledger balance|low balance recharge now|noticeboard|view profile|go offline|go online)\b""", RegexOption.IGNORE_CASE), " ")
            .replace("•", " ")
            .replace(Regex("""\s+"""), " ")
            .trim()
            .trim(',', '-', ':')
            .trim()
        val lower = stripped.lowercase(Locale.getDefault())
        if (lower in setOf("accept", "match", "decline", "reject", "skip", "new order", "order details", "cash", "view >", "trip radar")) return ""
        return stripped.take(220)
    }

    private fun evaluatePickupDropFilter(
        prefs: SharedPreferences,
        appKey: String,
        displayTitle: String,
        lowerCombined: String,
        locationSplit: PorterLocationsSplit?
    ): LocationFilterOutcome {
        val smartAllowed = if (appKey == "porter") {
            true
        } else {
            prefs.getBoolean("flutter.remote_smart_loc_$appKey", true)
        }
        if (!smartAllowed) return LocationFilterOutcome(active = false, passed = true)

        val pincodeAliasAllowed = prefs.getBoolean("flutter.remote_pincode_alias_enabled", true)
        val goHomeAllowed = prefs.getBoolean("flutter.remote_go_home_enabled", true)
        val goHomeActive = goHomeAllowed && prefs.getBoolean("flutter.go_home_mode_active", false)

        // Feature 2: Go-Home Drop Mode temporarily overrides normal Drop/Pickup filters
        if (goHomeActive) {
            val homeLabel = (prefs.getString("flutter.home_area_name", "") ?: "").trim()
            val homeExpandedRaw = prefs.getString("flutter.home_expanded_areas", "") ?: ""
            val homeExtraRaw = if (pincodeAliasAllowed) {
                prefs.getString("flutter.home_extra_tokens", "") ?: ""
            } else ""
            val homeKeys = buildList {
                if (homeLabel.isNotEmpty()) add(homeLabel)
                addAll(homeExpandedRaw.split(",").map { it.trim() }.filter { it.isNotEmpty() })
                addAll(homeExtraRaw.split(",").map { it.trim() }.filter { it.isNotEmpty() })
            }.distinct()

            if (homeKeys.isEmpty()) {
                return LocationFilterOutcome(
                    active = true,
                    passed = false,
                    skipReason = "$displayTitle SKIP: Go-Home Mode is ON but Home Area is not set"
                )
            }
            val dropPool = locationSplit?.dropBlock?.takeIf { it.isNotBlank() }
                ?: locationSplit?.fallbackCombined?.takeIf { it.isNotBlank() }
                ?: lowerCombined
            val matchedHome = homeKeys.firstOrNull { matchesAreaInAddressBlock(dropPool, it) }
            if (matchedHome == null) {
                return LocationFilterOutcome(
                    active = true,
                    passed = false,
                    skipReason = "$displayTitle SKIP: Go-Home Drop area did not match (Home: ${homeLabel.ifEmpty { homeKeys.first() }})"
                )
            }
            return LocationFilterOutcome(
                active = true,
                passed = true,
                matchedHint = "Home → $matchedHome"
            )
        }

        val pickupLocEnabled = prefs.getBoolean("flutter.${appKey}_pickup_loc_enabled", false)
        val pickupLocationsRaw = prefs.getString("flutter.${appKey}_pickup_locations", "") ?: ""
        val pickupExtraRaw = if (pincodeAliasAllowed) {
            prefs.getString("flutter.${appKey}_pickup_extra_tokens", "") ?: ""
        } else ""
        val dropLocEnabled = prefs.getBoolean("flutter.${appKey}_drop_loc_enabled", false)
        val dropLocationsRaw = prefs.getString("flutter.${appKey}_drop_locations", "") ?: ""
        val dropExtraRaw = if (pincodeAliasAllowed) {
            prefs.getString("flutter.${appKey}_drop_extra_tokens", "") ?: ""
        } else ""

        if (!pickupLocEnabled && !dropLocEnabled) {
            return LocationFilterOutcome(active = false, passed = true)
        }

        var matchedAreaHint: String? = null
        if (pickupLocEnabled) {
            val pickupKeys = (pickupLocationsRaw.split(",") + pickupExtraRaw.split(","))
                .map { it.trim() }
                .filter { it.isNotEmpty() }
                .distinct()
            if (pickupKeys.isEmpty()) {
                return LocationFilterOutcome(
                    active = true,
                    passed = false,
                    skipReason = "$displayTitle SKIP: Pickup Location is ON but area is empty"
                )
            }
            val pickupPool = locationSplit?.pickupBlock?.takeIf { it.isNotBlank() } ?: lowerCombined
            val matchedPick = pickupKeys.firstOrNull { matchesAreaInAddressBlock(pickupPool, it) }
            if (matchedPick == null) {
                return LocationFilterOutcome(
                    active = true,
                    passed = false,
                    skipReason = "$displayTitle SKIP: Pickup area did not match ($pickupLocationsRaw)"
                )
            }
            matchedAreaHint = matchedPick
        }

        if (dropLocEnabled) {
            val dropKeys = (dropLocationsRaw.split(",") + dropExtraRaw.split(","))
                .map { it.trim() }
                .filter { it.isNotEmpty() }
                .distinct()
            if (dropKeys.isEmpty()) {
                return LocationFilterOutcome(
                    active = true,
                    passed = false,
                    skipReason = "$displayTitle SKIP: Drop Location is ON but area is empty"
                )
            }
            val dropPool = locationSplit?.dropBlock?.takeIf { it.isNotBlank() }
                ?: locationSplit?.fallbackCombined?.takeIf { it.isNotBlank() }
                ?: lowerCombined
            val matchedDrop = dropKeys.firstOrNull { matchesAreaInAddressBlock(dropPool, it) }
            if (matchedDrop == null) {
                return LocationFilterOutcome(
                    active = true,
                    passed = false,
                    skipReason = "$displayTitle SKIP: Drop area did not match ($dropLocationsRaw)"
                )
            }
            matchedAreaHint = if (matchedAreaHint != null) "$matchedAreaHint → $matchedDrop" else matchedDrop
        }

        return LocationFilterOutcome(active = true, passed = true, matchedHint = matchedAreaHint)
    }

    private fun normalizeLocationText(raw: String): String {
        var norm = raw.lowercase(Locale.getDefault())
            .replace(".", " ")
            .replace("-", " ")
            .replace(",", " ")
            .replace("/", " ")
            .replace("(", " ")
            .replace(")", " ")
            .replace(Regex("""\s+"""), " ")
            .trim()
        for ((spaced, compact) in listOf(
            "c v raman" to "cv raman",
            "h a l " to "hal ",
            "h s r" to "hsr",
            "b t m" to "btm",
            "k r " to "kr ",
            "j p " to "jp ",
            "r r " to "rr ",
            "s r " to "sr ",
            "v v " to "vv ",
            "b d a" to "bda",
            "a j c" to "ajc"
        )) {
            norm = norm.replace(spaced, compact)
        }
        return norm
    }

    private fun matchesAreaInAddressBlock(addressBlock: String, selectedArea: String): Boolean {
        if (addressBlock.isBlank() || selectedArea.isBlank()) return false
        val normalizedBlock = normalizeLocationText(addressBlock)
        val cleanAreaKey = normalizeLocationText(selectedArea)
        if (cleanAreaKey.isEmpty()) return false

        // Exact 6-digit Indian pincode word-boundary match prevents partial numeric collisions
        if (cleanAreaKey.matches(Regex("""^\d{6}$"""))) {
            return Regex("""\b${Regex.escape(cleanAreaKey)}\b""").containsMatchIn(normalizedBlock)
        }

        if (normalizedBlock.contains(cleanAreaKey)) return true

        val aliases = areaAliases[cleanAreaKey]
        if (aliases != null) {
            for (alias in aliases) {
                val normalizedAlias = normalizeLocationText(alias)
                if (normalizedAlias.isNotEmpty() && normalizedBlock.contains(normalizedAlias)) return true
            }
        }
        return false
    }

    private fun findSliderTrackNodeAndBounds(
        node: AccessibilityNodeInfo?,
        screenW: Int,
        screenH: Int
    ): Pair<AccessibilityNodeInfo, Rect>? {
        if (node == null) return null
        val targetRect = Rect()
        node.getBoundsInScreen(targetRect)
        val minTrackW = (screenW * 0.50f).toInt()
        val minTrackH = dpToPx(34)
        val maxTrackH = dpToPx(130)
        val maxYDiff = dpToPx(28)

        var current: AccessibilityNodeInfo? = node
        var bestNode: AccessibilityNodeInfo? = null
        var bestTrack: Rect? = null
        var depth = 0

        while (current != null && depth < 6) {
            val rect = Rect()
            current.getBoundsInScreen(rect)
            if (rect.width() >= minTrackW &&
                rect.width() <= screenW + dpToPx(4) &&
                rect.height() in minTrackH..maxTrackH &&
                rect.bottom < screenH &&
                abs(rect.centerY() - targetRect.centerY()) <= maxYDiff
            ) {
                // Keep the tightest track container whose height fits a slider bar
                if (bestTrack == null || rect.height() <= bestTrack.height() + dpToPx(8)) {
                    bestTrack = rect
                    bestNode = current
                }
            }
            current = current.parent
            depth++
        }
        return if (bestNode != null && bestTrack != null) Pair(bestNode, bestTrack) else null
    }

    private fun findRightSideSiblingX(node: AccessibilityNodeInfo?, acceptRect: Rect, screenW: Int): Int? {
        if (node == null) return null
        val acceptCy = acceptRect.centerY()
        var ancestor = node.parent
        var depth = 0
        var minRightBlockerX: Int? = null
        while (ancestor != null && depth < 2) {
            for (i in 0 until ancestor.childCount) {
                val child = ancestor.getChild(i) ?: continue
                if (!child.isVisibleToUser) continue
                val childRect = Rect()
                child.getBoundsInScreen(childRect)
                if (childRect.width() <= dpToPx(96) &&
                    childRect.height() in dpToPx(24)..dpToPx(90) &&
                    kotlin.math.abs(childRect.centerY() - acceptCy) <= dpToPx(38) &&
                    childRect.left >= (screenW * 0.62f).toInt() &&
                    childRect.left >= acceptRect.right - dpToPx(12)
                ) {
                    if (minRightBlockerX == null || childRect.left < minRightBlockerX) {
                        minRightBlockerX = childRect.left
                    }
                }
            }
            ancestor = ancestor.parent
            depth++
        }
        return minRightBlockerX
    }

    private fun findPorterThumbCenterX(
        trackNode: AccessibilityNodeInfo?,
        acceptNode: AccessibilityNodeInfo?,
        trackRect: Rect,
        screenW: Int
    ): Float? {
        if (trackNode == null && acceptNode == null) return null
        val minThumb = dpToPx(24)
        val maxThumb = dpToPx(92)
        val maxThumbLeft = trackRect.left + dpToPx(36)
        val trackCy = trackRect.centerY()

        var bestCx: Float? = null
        var bestLeft = Int.MAX_VALUE

        fun scanContainer(container: AccessibilityNodeInfo?, depth: Int) {
            if (container == null || depth > 5) return
            val count = try { container.childCount } catch (_: Exception) { 0 }
            for (i in 0 until count) {
                val ch = try { container.getChild(i) } catch (_: Exception) { null } ?: continue
                try {
                    val r = Rect()
                    ch.getBoundsInScreen(r)
                    if (r.width() in minThumb..maxThumb &&
                        r.height() in minThumb..maxThumb &&
                        r.left >= trackRect.left - dpToPx(6) &&
                        r.left <= maxThumbLeft &&
                        kotlin.math.abs(r.centerY() - trackCy) <= dpToPx(20) &&
                        r.centerX() in (screenW * 0.07f).toInt()..(screenW * 0.28f).toInt()
                    ) {
                        if (r.left < bestLeft) {
                            bestLeft = r.left
                            bestCx = r.centerX().toFloat()
                        }
                    }
                    scanContainer(ch, depth + 1)
                } catch (_: Exception) {}
            }
        }

        // Inspect full slider track container first, then acceptNode & its parent
        scanContainer(trackNode, 0)
        if (bestCx == null && acceptNode !== trackNode) {
            scanContainer(acceptNode, 0)
        }
        if (bestCx == null) {
            scanContainer(acceptNode?.parent, 0)
        }
        return bestCx
    }

    private fun performPorterSwipeGesture(
        acceptNode: NodeItem,
        screenW: Int,
        screenH: Int,
        speedMode: String,
        swipeStartXFraction: Float? = null,
        swipeAttempt: Int = 1,
        prefs: SharedPreferences? = null,
        onSuccess: () -> Unit,
        onCancelled: () -> Unit
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return

        val acceptRect = acceptNode.bounds
        val trimmedAccept = acceptNode.text.trim()
        val isCountdownOverlay = acceptInSecondsRegex.matches(trimmedAccept) ||
            porterAcceptCountdownRegex.containsMatchIn(trimmedAccept)
        val rightBlockerX = if (isCountdownOverlay) null else findRightSideSiblingX(acceptNode.node, acceptRect, screenW)
        val trackPair = findSliderTrackNodeAndBounds(acceptNode.node, screenW, screenH)
        val rawTrackRect = trackPair?.second
        val trackRect = if (
            rawTrackRect != null &&
            kotlin.math.abs(rawTrackRect.centerY() - acceptRect.centerY()) <= dpToPx(20) &&
            (rightBlockerX == null || rawTrackRect.right <= rightBlockerX + dpToPx(2))
        ) rawTrackRect else null

        val effectiveTrackRect = trackRect ?: if (acceptRect.width() >= (screenW * 0.50f).toInt()) acceptRect else null
        val trackNodeForThumb = if (trackRect != null) trackPair?.first else acceptNode.node
        val thumbCx = if (effectiveTrackRect != null) {
            findPorterThumbCenterX(trackNodeForThumb, acceptNode.node, effectiveTrackRect, screenW)
        } else {
            null
        }

        val swipeY: Float = (effectiveTrackRect ?: acceptRect).centerY().toFloat()
        val startX: Float
        var endX: Float

        // Porter slider geometry measured from real device screenshots (702x1600):
        // Blue track = 0.060W..0.940W (42..660px), white '>>' thumb = 0.088W..0.208W (62..146px), thumb center = 0.148W (104px)
        startX = when {
            swipeStartXFraction != null -> screenW * swipeStartXFraction
            thumbCx != null -> thumbCx.coerceIn(screenW * 0.09f, screenW * 0.24f)
            effectiveTrackRect != null ->
                (effectiveTrackRect.left + effectiveTrackRect.height() * 0.58f)
                    .coerceIn(screenW * 0.115f, screenW * 0.185f)
            else -> screenW * 0.148f
        }

        // Drag cleanly to the right end INSIDE the blue slider pill (0.88W..0.92W) — never spill into Samsung's >=0.94W right-edge back gesture zone
        endX = if (effectiveTrackRect != null) {
            (effectiveTrackRect.right - dpToPx(10)).toFloat()
                .coerceIn(screenW * 0.86f, screenW * 0.92f)
        } else {
            screenW * 0.90f
        }
        if (swipeAttempt == 2) {
            endX = maxOf(endX, screenW * 0.905f).coerceAtMost(screenW * 0.925f)
        } else if (swipeAttempt >= 3) {
            endX = maxOf(endX, screenW * 0.918f).coerceAtMost(screenW * 0.93f)
        }

        if (rightBlockerX != null) {
            val safeCap = (rightBlockerX - dpToPx(10)).toFloat().coerceAtLeast(screenW * 0.68f)
            if (endX > safeCap) endX = safeCap
        }

        // Hard guard: never dispatch a Porter swipe in the bottom GO OFFLINE / GO ONLINE strip (>= 0.90H)
        val minSafeY = (screenH * 0.15f).coerceAtLeast(dpToPx(48).toFloat())
        val maxSafeY = (screenH * 0.90f).coerceAtMost((screenH - dpToPx(88)).toFloat())
        if (swipeY <= minSafeY || swipeY >= maxSafeY || endX - startX < dpToPx(80)) {
            prefs?.let {
                porterDiagSync(it, "PORTER SWIPE SKIP: duty/edge zone y=${swipeY.toInt()} span=${(endX - startX).toInt()}")
            }
            onCancelled()
            return
        }

        val baseDurationMs = when (speedMode.uppercase(Locale.getDefault())) {
            "NORMAL" -> 420L
            "NATURAL" -> 500L
            else -> 350L
        }
        val attemptBonusMs = when {
            swipeAttempt >= 3 -> 170L
            swipeAttempt == 2 -> 80L
            else -> 0L
        }
        val durationMs = baseDurationMs + attemptBonusMs
        val useLatchHoldStages = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && swipeAttempt >= 2

        prefs?.let {
            porterDiagSync(
                it,
                "PORTER SWIPE [x=${startX.toInt()}->${endX.toInt()} y=${swipeY.toInt()} att=$swipeAttempt dur=${durationMs}ms${if (useLatchHoldStages) "+hold" else ""} via=${if (acceptNode.node == null) "SYNTH" else "ACC"}]"
            )
        }

        val hidOverlayForSwipe = FloatingOverlayService.isRunning
        if (hidOverlayForSwipe) {
            FloatingOverlayService.temporarilyHideForTap((durationMs + 340L).coerceAtLeast(680L))
        }

        val finishSuccess = {
            if (hidOverlayForSwipe) {
                FloatingOverlayService.restoreAfterTap()
            }
            onSuccess()
        }
        val finishCancelled = {
            if (hidOverlayForSwipe) {
                FloatingOverlayService.restoreAfterTap()
            }
            onCancelled()
        }

        val dispatchNow = {
            try {
                if (useLatchHoldStages && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    // 3-stage continued gesture: press-hold thumb -> smooth horizontal drag -> end-hold commit before ACTION_UP
                    val latchMs = if (swipeAttempt >= 3) 70L else 50L
                    val endHoldMs = if (swipeAttempt >= 3) 75L else 60L
                    val p1 = Path().apply {
                        moveTo(startX, swipeY)
                        lineTo(startX + 2f, swipeY)
                    }
                    val stroke1 = GestureDescription.StrokeDescription(p1, 0L, latchMs, true)
                    val g1 = GestureDescription.Builder().addStroke(stroke1).build()
                    val ok1 = dispatchGesture(
                        g1,
                        object : GestureResultCallback() {
                            override fun onCompleted(gestureDescription: GestureDescription?) {
                                try {
                                    val p2 = Path().apply {
                                        moveTo(startX + 2f, swipeY)
                                        lineTo(endX, swipeY)
                                    }
                                    val stroke2 = stroke1.continueStroke(p2, 0L, durationMs, true)
                                    val g2 = GestureDescription.Builder().addStroke(stroke2).build()
                                    val ok2 = dispatchGesture(
                                        g2,
                                        object : GestureResultCallback() {
                                            override fun onCompleted(gestureDescription: GestureDescription?) {
                                                try {
                                                    val p3 = Path().apply {
                                                        moveTo(endX, swipeY)
                                                        lineTo(endX, swipeY)
                                                    }
                                                    val stroke3 = stroke2.continueStroke(p3, 0L, endHoldMs, false)
                                                    val g3 = GestureDescription.Builder().addStroke(stroke3).build()
                                                    val ok3 = dispatchGesture(
                                                        g3,
                                                        object : GestureResultCallback() {
                                                            override fun onCompleted(gestureDescription: GestureDescription?) {
                                                                finishSuccess()
                                                            }
                                                            override fun onCancelled(gestureDescription: GestureDescription?) {
                                                                finishCancelled()
                                                            }
                                                        },
                                                        mainHandler
                                                    )
                                                    if (!ok3) finishCancelled()
                                                } catch (_: Exception) {
                                                    finishCancelled()
                                                }
                                            }
                                            override fun onCancelled(gestureDescription: GestureDescription?) {
                                                finishCancelled()
                                            }
                                        },
                                        mainHandler
                                    )
                                    if (!ok2) finishCancelled()
                                } catch (_: Exception) {
                                    finishCancelled()
                                }
                            }
                            override fun onCancelled(gestureDescription: GestureDescription?) {
                                finishCancelled()
                            }
                        },
                        mainHandler
                    )
                    if (!ok1) finishCancelled()
                } else {
                    val path = Path().apply {
                        moveTo(startX, swipeY)
                        lineTo(endX, swipeY)
                    }
                    val gesture = GestureDescription.Builder()
                        .addStroke(GestureDescription.StrokeDescription(path, 0L, durationMs))
                        .build()

                    val dispatched = dispatchGesture(
                        gesture,
                        object : GestureResultCallback() {
                            override fun onCompleted(gestureDescription: GestureDescription?) {
                                finishSuccess()
                            }

                            override fun onCancelled(gestureDescription: GestureDescription?) {
                                finishCancelled()
                            }
                        },
                        mainHandler
                    )

                    if (!dispatched) {
                        finishCancelled()
                    }
                }
            } catch (_: Exception) {
                finishCancelled()
            }
        }

        if (hidOverlayForSwipe) {
            mainHandler.postDelayed({ dispatchNow() }, 60L)
        } else {
            dispatchNow()
        }
    }

    private fun isSafeClickableButtonContainer(
        container: AccessibilityNodeInfo,
        containerRect: Rect,
        acceptBounds: Rect,
        screenW: Int
    ): Boolean {
        if (!container.isClickable) return false
        if (containerRect.width() < acceptBounds.width() || containerRect.width() > screenW) {
            return false
        }
        if (containerRect.height() !in dpToPx(24)..dpToPx(116)) return false
        if (abs(containerRect.centerX() - acceptBounds.centerX()) > dpToPx(48)) return false
        for (i in 0 until container.childCount) {
            val ch = container.getChild(i) ?: continue
            if (ch.isClickable) {
                val cr = Rect()
                ch.getBoundsInScreen(cr)
                if (!Rect.intersects(cr, acceptBounds)) {
                    return false
                }
            }
        }
        return true
    }

    private fun tryAccessibilityClick(
        node: AccessibilityNodeInfo?,
        acceptBounds: Rect? = null,
        screenW: Int = 1080
    ): Boolean {
        var current: AccessibilityNodeInfo? = node ?: return false
        var depth = 0
        while (current != null && depth < 10) {
            if (current.isClickable) {
                val boundsOk = if (acceptBounds == null) {
                    true
                } else {
                    val r = Rect()
                    current.getBoundsInScreen(r)
                    current == node || isSafeClickableButtonContainer(current, r, acceptBounds, screenW)
                }
                if (boundsOk && current.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
                    return true
                }
            }
            current = current.parent
            depth++
        }
        return false
    }

    private fun performTapAction(
        acceptNode: NodeItem,
        screenW: Int,
        screenH: Int,
        speedMode: String = "QUICK",
        allowActionClickBackup: Boolean = false,
        deferSuccessUntilDismissed: Boolean = false,
        onSuccess: () -> Unit,
        onCancelled: () -> Unit
    ) {
        // Resolve the clickable button container wrapping Confirm / Match / Accept without capturing adjacent icon buttons
        var targetRect = Rect(acceptNode.bounds)
        val rawNode = acceptNode.node
        var resolvedClickableNode: AccessibilityNodeInfo? = if (rawNode != null && rawNode.isClickable) rawNode else null
        var parentCur = rawNode?.parent
        var depth = 0
        while (parentCur != null && depth < 10) {
            val r = Rect()
            parentCur.getBoundsInScreen(r)
            if (isSafeClickableButtonContainer(parentCur, r, acceptNode.bounds, screenW)) {
                targetRect = r
                resolvedClickableNode = parentCur
                break
            }
            parentCur = parentCur.parent
            depth++
        }

        fun isTargetNodeVisible(): Boolean {
            return try {
                (rawNode != null && rawNode.refresh() && rawNode.isVisibleToUser) ||
                    (resolvedClickableNode != null && resolvedClickableNode.refresh() && resolvedClickableNode.isVisibleToUser)
            } catch (_: Exception) {
                false
            }
        }

        fun tryFallbackClickOrCancel() {
            if (tryAccessibilityClick(rawNode, acceptNode.bounds, screenW)) {
                if (!deferSuccessUntilDismissed) {
                    onSuccess()
                } else {
                    mainHandler.postDelayed({
                        if (!isTargetNodeVisible()) {
                            onSuccess()
                        } else {
                            lastActionTimestamp = 0L
                        }
                    }, 280L)
                }
            } else {
                onCancelled()
            }
        }

        val x = targetRect.centerX().toFloat().coerceIn(dpToPx(8).toFloat(), (screenW - dpToPx(8)).toFloat())
        val y = targetRect.centerY().toFloat().coerceIn(dpToPx(24).toFloat(), (screenH - dpToPx(8)).toFloat())

        val (tapDelayMs, tapDurationMs) = when (speedMode.uppercase(Locale.getDefault())) {
            "NORMAL" -> Pair(95L, 95L)
            "NATURAL" -> Pair(230L, 120L)
            else -> Pair(0L, 95L)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            val hidOverlayForTap = allowActionClickBackup && FloatingOverlayService.isRunning
            if (hidOverlayForTap) {
                FloatingOverlayService.temporarilyHideForTap(450L)
            }
            val effectiveDelayMs = if (hidOverlayForTap) tapDelayMs.coerceAtLeast(75L) else tapDelayMs
            val effectiveDurationMs = tapDurationMs.coerceAtLeast(95L)
            val endX = (x + 1f).coerceAtMost((screenW - 1).toFloat())
            val endY = (y + 1f).coerceAtMost((screenH - 1).toFloat())
            val path = Path().apply {
                moveTo(x, y)
                lineTo(endX, endY)
            }
            val gesture = GestureDescription.Builder()
                .addStroke(GestureDescription.StrokeDescription(path, effectiveDelayMs, effectiveDurationMs))
                .build()

            val dispatched = dispatchGesture(
                gesture,
                object : GestureResultCallback() {
                    override fun onCompleted(gestureDescription: GestureDescription?) {
                        if (!deferSuccessUntilDismissed) {
                            onSuccess()
                        }
                        if ((allowActionClickBackup || deferSuccessUntilDismissed) && rawNode != null) {
                            mainHandler.postDelayed({
                                try {
                                    if (isTargetNodeVisible()) {
                                        val clicked = tryAccessibilityClick(rawNode, acceptNode.bounds, screenW)
                                        if (!clicked && resolvedClickableNode != null) {
                                            resolvedClickableNode.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                                        }
                                    }
                                } catch (_: Exception) {}
                            }, 110L)
                            mainHandler.postDelayed({
                                try {
                                    if (isTargetNodeVisible()) {
                                        lastActionTimestamp = 0L
                                        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                                        logOnce(prefs, "OVERLAY DIAG: ${acceptNode.text.take(18)} still visible after tap (${targetRect.toShortString()})")
                                    } else if (deferSuccessUntilDismissed) {
                                        onSuccess()
                                    }
                                } catch (_: Exception) {}
                            }, 420L)
                        }
                    }

                    override fun onCancelled(gestureDescription: GestureDescription?) {
                        tryFallbackClickOrCancel()
                    }
                },
                mainHandler
            )
            if (!dispatched) {
                tryFallbackClickOrCancel()
            }
        } else {
            tryFallbackClickOrCancel()
        }
    }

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
                        val isExplicitAc = !lowerText.contains("non ac") && Regex("""\bac\b""").containsMatchIn(lowerText)
                        val isPremium = lowerText.contains("sedan") || lowerText.contains("suv") || Regex("""\bxl\b""").containsMatchIn(lowerText) || isExplicitAc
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

    private fun hasAnyEnabledApp(prefs: SharedPreferences): Boolean {
        val selectedAppsRaw = prefs.getString("flutter.selected_apps", "porter,rapido,ola,uber") ?: "porter,rapido,ola,uber"
        val selectedApps = selectedAppsRaw.split(",").map { it.trim().lowercase(Locale.getDefault()) }.toSet()
        for (key in selectedApps) {
            if (prefs.getBoolean("flutter.${key}_enabled", false)) return true
        }
        return false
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
            if (key == "porter" && (
                    pkg.equals("com.theporter.android.driverapp", ignoreCase = true) ||
                        pkg.equals("com.theporter.android.partnerapp", ignoreCase = true) ||
                        pkg.equals("in.theporter.driverapp", ignoreCase = true) ||
                        pkg.contains("porter", ignoreCase = true)
                    )
            ) return key
            if (key == "rapido" && (
                    pkg.equals("com.rapido.rider", ignoreCase = true) ||
                        pkg.equals("com.rapido.captain", ignoreCase = true) ||
                        pkg.equals("com.rapido.partner", ignoreCase = true) ||
                        (pkg.contains("rapido", ignoreCase = true) &&
                            !pkg.contains("passenger", ignoreCase = true) &&
                            !pkg.contains("customer", ignoreCase = true))
                    )
            ) return key
            if (key == "ola" && (
                    pkg.equals("com.olacabs.oladriver", ignoreCase = true) ||
                        pkg.equals("com.olacabs.partner", ignoreCase = true) ||
                        pkg.contains("oladriver", ignoreCase = true) ||
                        (pkg.contains("olacabs", ignoreCase = true) &&
                            !pkg.contains("passenger", ignoreCase = true) &&
                            !pkg.contains("consumer", ignoreCase = true) &&
                            !pkg.contains("customer", ignoreCase = true)) ||
                        (pkg.contains("ola", ignoreCase = true) &&
                            (pkg.contains("driver", ignoreCase = true) ||
                                pkg.contains("partner", ignoreCase = true) ||
                                pkg.contains("captain", ignoreCase = true)))
                    )
            ) return key
            if (key == "uber" && (
                    pkg.contains("ubercab.driver", ignoreCase = true) ||
                        pkg.equals("com.ubercab.uberdriver", ignoreCase = true) ||
                        (pkg.contains("uber", ignoreCase = true) &&
                            (pkg.contains("driver", ignoreCase = true) || pkg.contains("fleet", ignoreCase = true)) &&
                            !pkg.contains("eats", ignoreCase = true))
                    )
            ) return key
        }
        return null
    }

    private fun inferEnabledAppKeyFromNodes(prefs: SharedPreferences, nodes: List<NodeItem>): String? {
        if (nodes.isEmpty()) return null
        val joined = nodes.joinToString(" | ") { it.text }.lowercase(Locale.getDefault())

        val isEnabled = { key: String ->
            prefs.getBoolean("flutter.${key}_enabled", false) &&
                (prefs.getString("flutter.selected_apps", "porter,rapido,ola,uber") ?: "porter,rapido,ola,uber")
                    .lowercase(Locale.getDefault()).contains(key)
        }

        val hasPorterAccept = nodes.any {
            val t = it.text.trim()
            val l = t.lowercase(Locale.getDefault())
            l.contains("swipe to accept") ||
                l.contains("swipe right to accept") ||
                l.contains("slide to accept") ||
                l.contains("slide right to accept") ||
                l.contains("drag to accept") ||
                acceptInSecondsRegex.matches(t) ||
                porterAcceptCountdownRegex.containsMatchIn(l)
        }
        val hasKm = kmAnchorRegex.containsMatchIn(joined)
        val hasPickupDrop = joined.contains("pickup") && joined.contains("drop")

        // Porter unlabeled overlay windows can have merged nodes or split '₹' from fare digits
        if (isEnabled("porter") && (hasPorterAccept || (nodes.size >= 2 && ((joined.contains("porter") && (hasKm || hasPickupDrop)) || (hasKm && hasPickupDrop))))) {
            return "porter"
        }

        if (nodes.size < 3) return null

        val hasOfferBody = inlineCurrencyRegex.containsMatchIn(joined) && hasKm
        if (!hasOfferBody) return null

        val hasUberAction = nodes.any {
            val t = it.text.trim()
            exactBareMatchRegex.matches(t) || exactBareConfirmRegex.matches(t)
        }
        if (isEnabled("uber") && (
                joined.contains("uber") ||
                    joined.contains("/km est") ||
                    joined.contains("priority pickup") ||
                    joined.contains("non ac") ||
                    joined.contains("go ac") ||
                    joined.contains("go priority") ||
                    joined.contains("long trip") ||
                    joined.contains("trip radar") ||
                    joined.contains("cash payment") ||
                    joined.contains("0% tax") ||
                    (joined.contains("premium") && inlineCurrencyRegex.containsMatchIn(joined)) ||
                    hasUberAction
                )
        ) {
            return "uber"
        }
        if (isEnabled("ola") && (
                joined.contains("ola") ||
                    joined.contains("old to new") ||
                    joined.contains("unfulfilled") ||
                    joined.contains("bike • cash") ||
                    Regex("""₹\s*\d+\s*\|\s*₹""").containsMatchIn(joined)
                )
        ) {
            return "ola"
        }
        if (isEnabled("rapido") && joined.contains("rapido")) return "rapido"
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
                if (kmValue in 0.0..300.0) {
                    results.add(kmValue)
                }
            }
        }
        return results
    }

    private fun recordAndSyncAcceptedOrder(
        prefs: SharedPreferences,
        appKey: String,
        displayTitle: String,
        matchedSubLabel: String,
        fare: Double?,
        pickupKm: Double?,
        dropKm: Double?,
        pickupAddr: String,
        dropAddr: String,
        areaHint: String?
    ) {
        incrementAcceptedCount(prefs)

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
            "accept booking", "slide to accept", "swipe to accept", "confirm", "confirm trip",
            "confirm ride", "confirm delivery", "confirm order", "match", "close", "decline",
            "reject", "skip", "cancel", "cash", "cash payment", "online", "upi", "verified",
            "pickup", "pick up", "drop", "drop off", "delivery", "trip details",
            "order details", "new order", "trip radar"
        )
        val currencyOnly = Pattern.compile("^(?:₹|rs\\.?|inr)\\s*\\d+(?:,\\d{2,3})*(?:\\.\\d+)?$", Pattern.CASE_INSENSITIVE)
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
            if (lower.contains("to accept") || lower.contains("auto accept") || lower.contains("go online") || lower.contains("go offline")) continue
            if (porterDashboardMarkers.any { lower.contains(it) }) continue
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
        if (message == lastLogHash && now - lastLogTimestamp < 15000L) return
        lastLogHash = message
        lastLogTimestamp = now
        addLog(prefs, message)
    }

    private fun debugTrace(prefs: SharedPreferences, message: String) {
        if (prefs.getBoolean("flutter.debug_window_enabled", false)) {
            FloatingOverlayService.pushDebugEvent(message)
        }
    }

    private fun porterDiagSync(prefs: SharedPreferences, message: String) {
        debugTrace(prefs, message)
        val now = System.currentTimeMillis()
        if (message == lastPorterDiagMsg && now - lastPorterDiagAtMs < 4000L) return
        if (now - lastPorterDiagAtMs < 650L && !message.contains("SWIPE") && !message.contains("VERIFY") && !message.contains("TOAST")) return
        lastPorterDiagMsg = message
        lastPorterDiagAtMs = now
        val timeStr = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date(now))
        syncDiagnosticToServer(prefs, "[$timeStr] $message")
    }

    private fun addLog(prefs: SharedPreferences, message: String) {
        debugTrace(prefs, message)
        val timeStr = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date())
        val entry = "[$timeStr] $message"
        val raw = prefs.getString("flutter.activity_logs", "[]") ?: "[]"
        val arr = try { JSONArray(raw) } catch (_: Exception) { JSONArray() }
        val updated = JSONArray()
        updated.put(entry)
        val maxItems = minOf(arr.length(), 29)
        for (i in 0 until maxItems) {
            updated.put(arr.getString(i))
        }
        prefs.edit().putString("flutter.activity_logs", updated.toString()).apply()

        val upper = message.uppercase(Locale.getDefault())
        if (upper.startsWith("PORTER") ||
            upper.startsWith("RAPIDO") ||
            upper.startsWith("UBER") ||
            upper.startsWith("OLA") ||
            upper.contains("SCAN:") ||
            upper.contains("RETRY:") ||
            upper.contains("OVERLAY") ||
            upper.contains("WIN ERR") ||
            upper.contains("POPUP")
        ) {
            syncDiagnosticToServer(prefs, entry)
        }
    }

    private fun syncDiagnosticToServer(prefs: SharedPreferences, entry: String) {
        val baseUrl = (prefs.getString("flutter.backend_url", "") ?: "").trim().trimEnd('/')
        val jwt = (prefs.getString("flutter.backend_jwt", "") ?: "").trim()
        if (baseUrl.isEmpty() || jwt.isEmpty()) return
        Thread {
            try {
                val payload = JSONObject().apply { put("entry", entry) }
                val conn = (URL("$baseUrl/api/driver/diagnostic").openConnection() as HttpURLConnection).apply {
                    requestMethod = "POST"
                    doOutput = true
                    connectTimeout = 6000
                    readTimeout = 6000
                    setRequestProperty("Content-Type", "application/json")
                    setRequestProperty("Authorization", "Bearer $jwt")
                }
                OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { w ->
                    w.write(payload.toString())
                    w.flush()
                }
                conn.responseCode
                conn.disconnect()
            } catch (_: Exception) {}
        }.start()
    }

    override fun onInterrupt() {}
}
