package com.autoaccept.ride_auto_accept

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.PixelFormat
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
import android.widget.TextView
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

        fun temporarilyHideForTap(durationMs: Long = 450L) {
            activeHudInstance?.hideTemporarily(durationMs)
        }
    }

    private var windowManager: WindowManager? = null
    private var rootView: LinearLayout? = null
    private var statusView: TextView? = null
    private var launchView: TextView? = null
    private var layoutParams: WindowManager.LayoutParams? = null
    private val uiHandler = Handler(Looper.getMainLooper())
    private val restoreVisibilityRunnable = Runnable {
        try {
            rootView?.visibility = View.VISIBLE
        } catch (_: Exception) {}
    }

    private fun hideTemporarily(durationMs: Long) {
        val task = {
            try {
                uiHandler.removeCallbacks(restoreVisibilityRunnable)
                rootView?.visibility = View.GONE
                uiHandler.postDelayed(restoreVisibilityRunnable, durationMs)
            } catch (_: Exception) {}
        }
        if (Looper.myLooper() == Looper.getMainLooper()) {
            task()
        } else {
            uiHandler.post { task() }
        }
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
        createHudNotificationChannel()
        startForegroundSafe()
        registerRefreshReceiver()
        if (canDrawOverlaySafe()) {
            createFloatingHud()
        } else {
            stopSelf()
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                getFlutterPrefs().edit().putBoolean("flutter.hud_active", false).apply()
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
                if (rootView == null) {
                    createFloatingHud()
                } else {
                    refreshUiState()
                }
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
        try {
            rootView?.let { windowManager?.removeView(it) }
        } catch (_: Exception) {}
        rootView = null
        statusView = null
        launchView = null
        super.onDestroy()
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
                stopSelf()
            }
        }

        container.addView(statusBtn)
        container.addView(launchBtn)
        container.addView(paySafeBtn)
        container.addView(settingsBtn)
        container.addView(closeBtn)

        attachDragAndTapHandler(statusBtn, container, params)

        rootView = container
        statusView = statusBtn
        launchView = launchBtn

        try {
            wm.addView(container, params)
            refreshUiState()
        } catch (_: Exception) {
            stopSelf()
        }
    }

    private fun attachDragAndTapHandler(
        statusBtn: TextView,
        container: View,
        params: WindowManager.LayoutParams
    ) {
        var initialX = 0
        var initialY = 0
        var touchX = 0f
        var touchY = 0f
        var moved = false

        statusBtn.setOnTouchListener { v, event ->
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
                            .putInt("flutter.hud_pos_x", params.x)
                            .putInt("flutter.hud_pos_y", params.y)
                            .apply()
                    } else {
                        v.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                        toggleHudPause()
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

    private fun refreshUiState() {
        val prefs = getFlutterPrefs()
        if (!prefs.getBoolean("flutter.remote_floating_hud_enabled", true)) {
            prefs.edit().putBoolean("flutter.hud_active", false).apply()
            stopSelf()
            return
        }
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
