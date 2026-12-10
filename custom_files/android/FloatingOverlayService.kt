package com.autoaccept.ride_auto_accept

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.abs

class FloatingOverlayService : Service() {

    companion object {
        const val CHANNEL_ID = "ridovexa_hud_channel"
        const val NOTIF_ID = 7041
        const val ACTION_STOP = "com.autoaccept.ride_auto_accept.HUD_STOP"
        const val ACTION_REFRESH = "com.autoaccept.ride_auto_accept.HUD_REFRESH"
        @Volatile
        var isRunning: Boolean = false
        @Volatile
        private var activeHudInstance: FloatingOverlayService? = null
        private val debugLines = ArrayDeque<String>()
        private var lastDebugRaw = ""
        private var lastDebugAtMs = 0L

        fun temporarilyHideForTap(durationMs: Long = 450L) {
            activeHudInstance?.hideTemporarily(durationMs)
        }

        fun restoreAfterTap() {
            activeHudInstance?.restoreVisibilityNow()
        }

        fun isOwnOverlayWindowBounds(rect: Rect, tolerancePx: Int = 28): Boolean {
            return activeHudInstance?.matchesOwnWindowBounds(rect, tolerancePx) == true
        }

        fun pushDebugEvent(message: String) {
            val clean = message.trim()
            if (clean.isEmpty()) return
            val now = System.currentTimeMillis()
            synchronized(debugLines) {
                if (clean == lastDebugRaw && now - lastDebugAtMs < 1400L) return
                lastDebugRaw = clean
                lastDebugAtMs = now
                val ts = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date(now))
                debugLines.addLast("[$ts] $clean")
                while (debugLines.size > 14) {
                    debugLines.removeFirst()
                }
            }
            activeHudInstance?.updateDebugOverlayContent()
        }

        fun clearDebugEvents() {
            synchronized(debugLines) {
                debugLines.clear()
                lastDebugRaw = ""
            }
            activeHudInstance?.updateDebugOverlayContent()
        }
    }

    private var windowManager: WindowManager? = null
    private var rootView: LinearLayout? = null
    private var statusView: TextView? = null
    private var launchView: TextView? = null
    private var layoutParams: WindowManager.LayoutParams? = null
    private var debugRootView: LinearLayout? = null
    private var debugBodyView: TextView? = null
    private var debugScrollView: ScrollView? = null
    private var debugLayoutParams: WindowManager.LayoutParams? = null
    private var temporarilyHidden = false
    private val uiHandler = Handler(Looper.getMainLooper())
    private val restoreVisibilityRunnable = Runnable {
        restoreVisibilityNow()
    }

    private fun restoreVisibilityNow() {
        val task = {
            try {
                uiHandler.removeCallbacks(restoreVisibilityRunnable)
                temporarilyHidden = false
                val prefs = getFlutterPrefs()
                if (prefs.getBoolean("flutter.hud_active", true)) {
                    rootView?.visibility = View.VISIBLE
                }
                if (prefs.getBoolean("flutter.debug_window_enabled", false)) {
                    debugRootView?.visibility = View.VISIBLE
                }
            } catch (_: Exception) {}
        }
        if (Looper.myLooper() == Looper.getMainLooper()) {
            task()
        } else {
            uiHandler.post { task() }
        }
    }

    private fun hideTemporarily(durationMs: Long) {
        val task = {
            try {
                uiHandler.removeCallbacks(restoreVisibilityRunnable)
                temporarilyHidden = true
                rootView?.visibility = View.GONE
                debugRootView?.visibility = View.GONE
                uiHandler.postDelayed(restoreVisibilityRunnable, durationMs)
            } catch (_: Exception) {}
        }
        if (Looper.myLooper() == Looper.getMainLooper()) {
            task()
        } else {
            uiHandler.post { task() }
        }
    }

    private fun matchesOwnWindowBounds(rect: Rect, tolerancePx: Int): Boolean {
        if (rect.isEmpty) return false
        fun matchesView(view: View?): Boolean {
            val v = view ?: return false
            if (v.visibility != View.VISIBLE || v.width <= 0 || v.height <= 0) return false
            return try {
                val loc = IntArray(2)
                v.getLocationOnScreen(loc)
                val vr = Rect(loc[0], loc[1], loc[0] + v.width, loc[1] + v.height)
                abs(rect.left - vr.left) <= tolerancePx &&
                    abs(rect.top - vr.top) <= tolerancePx &&
                    abs(rect.right - vr.right) <= tolerancePx &&
                    abs(rect.bottom - vr.bottom) <= tolerancePx
            } catch (_: Exception) {
                false
            }
        }
        return matchesView(rootView) || matchesView(debugRootView)
    }

    private val refreshReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            refreshUiState()
        }
    }

    override fun onCreate() {
        super.onCreate()
        isRunning = true
        activeHudInstance = this
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        createHudNotificationChannel()
        startForegroundSafe()
        registerRefreshReceiver()
        if (canDrawOverlaySafe()) {
            refreshUiState()
        } else {
            stopSelf()
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                getFlutterPrefs().edit()
                    .putBoolean("flutter.hud_active", false)
                    .putBoolean("flutter.debug_window_enabled", false)
                    .apply()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_REFRESH -> {
                refreshUiState()
            }
            else -> {
                if (!canDrawOverlaySafe()) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                refreshUiState()
            }
        }
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        isRunning = false
        if (activeHudInstance === this) activeHudInstance = null
        uiHandler.removeCallbacksAndMessages(null)
        try {
            unregisterReceiver(refreshReceiver)
        } catch (_: Exception) {}
        removeMainHudView()
        removeDebugOverlayView(clearLines = true)
        super.onDestroy()
    }

    private fun removeMainHudView() {
        try {
            rootView?.let { windowManager?.removeView(it) }
        } catch (_: Exception) {}
        rootView = null
        statusView = null
        launchView = null
    }

    private fun removeDebugOverlayView(clearLines: Boolean = false) {
        try {
            debugRootView?.let { windowManager?.removeView(it) }
        } catch (_: Exception) {}
        debugRootView = null
        debugBodyView = null
        debugScrollView = null
        if (clearLines) {
            synchronized(debugLines) {
                debugLines.clear()
                lastDebugRaw = ""
                lastDebugAtMs = 0L
            }
        }
    }

    private fun getFlutterPrefs(): SharedPreferences =
        getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    private fun canDrawOverlaySafe(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }
    }

    private fun createHudNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val ch = NotificationChannel(
                CHANNEL_ID,
                "RIDOVEXA Floating Control HUD",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Persistent floating quick-control pill while driving"
                setShowBadge(false)
            }
            nm.createNotificationChannel(ch)
        }
    }

    private fun startForegroundSafe() {
        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val openPi = PendingIntent.getActivity(this, 0, openAppIntent, piFlags)

        val stopIntent = Intent(this, FloatingOverlayService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPi = PendingIntent.getService(this, 1, stopIntent, piFlags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        val notif = builder
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle("RIDOVEXA Floating HUD Active")
            .setContentText("Tap pill to pause/resume auto-accept or launch driver app")
            .setContentIntent(openPi)
            .addAction(
                Notification.Action.Builder(
                    android.R.drawable.ic_menu_close_clear_cancel,
                    "Hide HUD",
                    stopPi
                ).build()
            )
            .setOngoing(true)
            .build()

        if (Build.VERSION.SDK_INT >= 34) {
            // 0x40000000 == ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            startForeground(NOTIF_ID, notif, 0x40000000)
        } else {
            startForeground(NOTIF_ID, notif)
        }
    }

    private fun registerRefreshReceiver() {
        val filter = IntentFilter(ACTION_REFRESH)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(refreshReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(refreshReceiver, filter)
        }
    }

    private fun dp(value: Int): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt().coerceAtLeast(1)

    private fun makePillBg(fillHex: String, radiusDp: Int, strokeHex: String? = null): GradientDrawable {
        return GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = dp(radiusDp).toFloat()
            setColor(Color.parseColor(fillHex))
            if (strokeHex != null) {
                setStroke(dp(1), Color.parseColor(strokeHex))
            }
        }
    }

    private fun createFloatingHud() {
        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        windowManager = wm
        val prefs = getFlutterPrefs()

        val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            layoutType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = prefs.getInt("flutter.hud_pos_x", dp(16))
            y = prefs.getInt("flutter.hud_pos_y", dp(120))
        }
        layoutParams = params

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            background = makePillBg("#F00F172A", 24, "#475569")
            setPadding(dp(6), dp(5), dp(6), dp(5))
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                elevation = dp(8).toFloat()
            }
        }

        val statusBtn = TextView(this).apply {
            textSize = 12f
            setTextColor(Color.WHITE)
            setPadding(dp(11), dp(6), dp(11), dp(6))
            isSingleLine = true
        }

        val launchBtn = TextView(this).apply {
            text = "▶"
            textSize = 13f
            setTextColor(Color.WHITE)
            background = makePillBg("#334155", 18)
            setPadding(dp(10), dp(6), dp(10), dp(6))
            val lp = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                marginStart = dp(5)
            }
            layoutParams = lp
            setOnClickListener { v ->
                v.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                launchPreferredDriverApp()
            }
        }

        val settingsBtn = TextView(this).apply {
            text = "⚙"
            textSize = 13f
            setTextColor(Color.parseColor("#E2E8F0"))
            background = makePillBg("#1E293B", 18)
            setPadding(dp(9), dp(6), dp(9), dp(6))
            val lp = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                marginStart = dp(4)
            }
            layoutParams = lp
            setOnClickListener { v ->
                v.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                openMainApp()
            }
        }

        val paySafeBtn = TextView(this).apply {
            text = "🛡️"
            textSize = 12f
            background = makePillBg("#1E3A8A", 18)
            setPadding(dp(8), dp(6), dp(8), dp(6))
            val lp = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                marginStart = dp(4)
            }
            layoutParams = lp
            setOnClickListener { v ->
                v.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                val disabled = OrderAccessibilityService.disableForPayment(this@FloatingOverlayService)
                if (!disabled) {
                    val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    try { startActivity(intent) } catch (_: Exception) {}
                }
                refreshUiState()
            }
        }

        val closeBtn = TextView(this).apply {
            text = "✕"
            textSize = 12f
            setTextColor(Color.parseColor("#FCA5A5"))
            background = makePillBg("#3B1C24", 18)
            setPadding(dp(9), dp(6), dp(9), dp(6))
            val lp = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                marginStart = dp(4)
            }
            layoutParams = lp
            setOnClickListener { v ->
                v.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                prefs.edit()
                    .putBoolean("flutter.hud_active", false)
                    .putBoolean("flutter.hud_paused", false)
                    .apply()
                refreshUiState()
            }
        }

        container.addView(statusBtn)
        container.addView(launchBtn)
        container.addView(paySafeBtn)
        container.addView(settingsBtn)
        container.addView(closeBtn)

        attachDragAndTapHandler(
            dragHandle = statusBtn,
            container = container,
            params = params,
            posKeyX = "flutter.hud_pos_x",
            posKeyY = "flutter.hud_pos_y",
            onTap = { toggleHudPause() }
        )

        rootView = container
        statusView = statusBtn
        launchView = launchBtn

        try {
            wm.addView(container, params)
            updateMainHudStatusText(prefs)
        } catch (_: Exception) {
            removeMainHudView()
        }
    }

    private fun createDebugOverlay() {
        if (debugRootView != null || !canDrawOverlaySafe()) return
        val wm = (windowManager ?: (getSystemService(Context.WINDOW_SERVICE) as WindowManager)).also {
            windowManager = it
        }
        val prefs = getFlutterPrefs()

        val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val params = WindowManager.LayoutParams(
            dp(304),
            WindowManager.LayoutParams.WRAP_CONTENT,
            layoutType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = prefs.getInt("flutter.debug_pos_x", dp(12))
            y = prefs.getInt("flutter.debug_pos_y", dp(410))
        }
        debugLayoutParams = params

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = makePillBg("#EB0B1220", 14, "#38BDF8")
            setPadding(dp(10), dp(7), dp(10), dp(8))
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                elevation = dp(10).toFloat()
            }
        }

        val headerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, 0, dp(5))
        }

        val dragTitle = TextView(this).apply {
            text = "🐛 DEBUG MONITOR"
            textSize = 11f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#38BDF8"))
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
            isSingleLine = true
        }

        fun makeMiniBtn(label: String, bgHex: String, txtHex: String): TextView {
            return TextView(this).apply {
                text = label
                textSize = 10f
                setTypeface(null, Typeface.BOLD)
                setTextColor(Color.parseColor(txtHex))
                background = makePillBg(bgHex, 10)
                setPadding(dp(7), dp(3), dp(7), dp(3))
                layoutParams = LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply {
                    marginStart = dp(4)
                }
            }
        }

        val copyBtn = makeMiniBtn("Copy", "#1E293B", "#E2E8F0").apply {
            setOnClickListener { v ->
                v.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                val snapshot = synchronized(debugLines) { debugLines.joinToString("\n") }
                val content = snapshot.ifEmpty { debugBodyView?.text?.toString().orEmpty() }
                try {
                    val cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    cm.setPrimaryClip(ClipData.newPlainText("RIDOVEXA Debug", content))
                    Toast.makeText(applicationContext, "Debug logs copied", Toast.LENGTH_SHORT).show()
                } catch (_: Exception) {}
            }
        }

        val clearBtn = makeMiniBtn("Clear", "#1E293B", "#FBBF24").apply {
            setOnClickListener { v ->
                v.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                clearDebugEvents()
            }
        }

        val hideBtn = makeMiniBtn("✕", "#3B1C24", "#FCA5A5").apply {
            setOnClickListener { v ->
                v.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                prefs.edit().putBoolean("flutter.debug_window_enabled", false).apply()
                refreshUiState()
            }
        }

        headerRow.addView(dragTitle)
        headerRow.addView(copyBtn)
        headerRow.addView(clearBtn)
        headerRow.addView(hideBtn)

        val bodyTxt = TextView(this).apply {
            textSize = 10.2f
            typeface = Typeface.MONOSPACE
            setTextColor(Color.parseColor("#E2E8F0"))
            setLineSpacing(dp(2).toFloat(), 1.05f)
        }

        val scroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dp(135)
            )
            addView(bodyTxt)
        }

        container.addView(headerRow)
        container.addView(scroll)

        attachDragAndTapHandler(
            dragHandle = dragTitle,
            container = container,
            params = params,
            posKeyX = "flutter.debug_pos_x",
            posKeyY = "flutter.debug_pos_y",
            onTap = null
        )

        debugRootView = container
        debugBodyView = bodyTxt
        debugScrollView = scroll

        try {
            wm.addView(container, params)
            updateDebugOverlayContent()
        } catch (_: Exception) {
            removeDebugOverlayView()
        }
    }

    private fun updateDebugOverlayContent() {
        val applyUpdate = {
            val tv = debugBodyView
            if (tv != null) {
                val content = synchronized(debugLines) {
                    if (debugLines.isEmpty()) {
                        "Ready. Open Porter / Rapido.\nLive scan, fare, km & skip reasons appear here."
                    } else {
                        debugLines.joinToString("\n")
                    }
                }
                tv.text = content
                debugScrollView?.post {
                    try {
                        debugScrollView?.fullScroll(View.FOCUS_DOWN)
                    } catch (_: Exception) {}
                }
            }
        }
        if (Looper.myLooper() == Looper.getMainLooper()) {
            applyUpdate()
        } else {
            uiHandler.post { applyUpdate() }
        }
    }

    private fun attachDragAndTapHandler(
        dragHandle: TextView,
        container: View,
        params: WindowManager.LayoutParams,
        posKeyX: String,
        posKeyY: String,
        onTap: (() -> Unit)?
    ) {
        var initialX = 0
        var initialY = 0
        var touchX = 0f
        var touchY = 0f
        var moved = false

        dragHandle.setOnTouchListener { v, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = params.x
                    initialY = params.y
                    touchX = event.rawX
                    touchY = event.rawY
                    moved = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (event.rawX - touchX).toInt()
                    val dy = (event.rawY - touchY).toInt()
                    if (abs(dx) > 12 || abs(dy) > 12) {
                        moved = true
                        params.x = initialX + dx
                        params.y = initialY + dy
                        try {
                            windowManager?.updateViewLayout(container, params)
                        } catch (_: Exception) {}
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    val prefs = getFlutterPrefs()
                    if (moved) {
                        prefs.edit()
                            .putInt(posKeyX, params.x)
                            .putInt(posKeyY, params.y)
                            .apply()
                    } else if (onTap != null) {
                        v.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                        onTap()
                    }
                    true
                }
                else -> false
            }
        }
    }

    private fun isSubscriptionLocked(prefs: SharedPreferences): Boolean {
        if (prefs.getBoolean("flutter.remote_maintenance_mode", false)) return true
        if (prefs.getBoolean("flutter.remote_subscription_blocked", true)) return true
        val requireSub = prefs.getBoolean("flutter.remote_require_subscription", true)
        if (requireSub) {
            val plan = prefs.getString("flutter.remote_user_plan", "free") ?: "free"
            val expMs = prefs.getString("flutter.remote_plan_expires_at_ms", "0")?.toLongOrNull() ?: 0L
            if (plan == "free" || plan.isEmpty()) return true
            if (expMs > 0L && System.currentTimeMillis() > expMs) return true
        }
        return false
    }

    private fun toggleHudPause() {
        val prefs = getFlutterPrefs()
        if (isSubscriptionLocked(prefs)) {
            openMainApp()
            return
        }
        if (!OrderAccessibilityService.isServiceConnected() &&
            prefs.getBoolean("flutter.upi_safe_paused_acc", false)
        ) {
            try {
                val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
            } catch (_: Exception) {
                openMainApp()
            }
            return
        }
        val currentlyPaused = prefs.getBoolean("flutter.hud_paused", false)
        prefs.edit().putBoolean("flutter.hud_paused", !currentlyPaused).apply()
        refreshUiState()
    }

    private fun updateMainHudStatusText(prefs: SharedPreferences) {
        val locked = isSubscriptionLocked(prefs)
        val upiPaused = !OrderAccessibilityService.isServiceConnected() &&
            prefs.getBoolean("flutter.upi_safe_paused_acc", false)
        val paused = prefs.getBoolean("flutter.hud_paused", false)
        val btn = statusView ?: return
        when {
            locked -> {
                btn.text = "🔒 LOCKED"
                btn.background = makePillBg("#DC2626", 18)
            }
            upiPaused -> {
                btn.text = "🛡️ UPI SAFE • ON"
                btn.background = makePillBg("#1D4ED8", 18)
            }
            paused -> {
                btn.text = "⏸ PAUSED"
                btn.background = makePillBg("#D97706", 18)
            }
            else -> {
                btn.text = "⚡ LIVE"
                btn.background = makePillBg("#059669", 18)
            }
        }
    }

    private fun refreshUiState() {
        val prefs = getFlutterPrefs()
        val remoteAllowed = prefs.getBoolean("flutter.remote_floating_hud_enabled", true)
        if (!remoteAllowed && prefs.getBoolean("flutter.hud_active", false)) {
            prefs.edit().putBoolean("flutter.hud_active", false).apply()
        }
        val wantHud = remoteAllowed && prefs.getBoolean("flutter.hud_active", false)
        val wantDebug = prefs.getBoolean("flutter.debug_window_enabled", false)
        if (!wantHud && !wantDebug) {
            stopSelf()
            return
        }
        if (wantHud) {
            if (rootView == null) {
                createFloatingHud()
            } else {
                updateMainHudStatusText(prefs)
            }
            if (!temporarilyHidden) {
                rootView?.visibility = View.VISIBLE
            }
        } else {
            removeMainHudView()
        }
        if (wantDebug) {
            if (debugRootView == null) {
                createDebugOverlay()
            } else {
                updateDebugOverlayContent()
            }
            if (!temporarilyHidden) {
                debugRootView?.visibility = View.VISIBLE
            }
        } else {
            removeDebugOverlayView(clearLines = true)
        }
    }

    private fun openMainApp() {
        try {
            val intent = Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            }
            startActivity(intent)
        } catch (_: Exception) {}
    }

    private fun launchPreferredDriverApp() {
        val prefs = getFlutterPrefs()
        val preferred = prefs.getString("flutter.hud_target_pkg", "")?.trim().orEmpty()
        val candidates = listOf(
            preferred,
            "com.theporter.android.driverapp",
            "com.theporter.android.partnerapp",
            "in.theporter.driverapp",
            "com.rapido.rider",
            "com.rapido.captain",
            "com.rapido.partner",
            "com.olacabs.oladriver",
            "com.ubercab.driver"
        ).filter { it.isNotEmpty() }.distinct()

        for (pkg in candidates) {
            try {
                val launch = packageManager.getLaunchIntentForPackage(pkg) ?: continue
                launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
                startActivity(launch)
                return
            } catch (_: Exception) {}
        }
        openMainApp()
    }
}
