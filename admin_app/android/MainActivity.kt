package com.autoaccept.ridovexa_admin

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.autoaccept.ridovexa_admin/alerts"
        private const val NOTIF_CHANNEL_ID = "ridovexa_admin_alerts"
        private const val EXTRA_NOTIF_PAYLOAD = "admin_notif_payload"
    }

    private var channel: MethodChannel? = null
    private var pendingTapPayload: String? = null
    private var receiverRegistered = false

    private val liveAlertReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val payload = intent?.getStringExtra(EXTRA_NOTIF_PAYLOAD)
            if (!payload.isNullOrBlank()) {
                channel?.invokeMethod("onAdminLiveAlert", payload)
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannel()
        requestNotificationPermissionIfNeeded()
        pendingTapPayload = intent?.getStringExtra(EXTRA_NOTIF_PAYLOAD)
    }

    override fun onStart() {
        super.onStart()
        if (!receiverRegistered) {
            val filter = IntentFilter(AdminAlertService.ACTION_LIVE_ALERT)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(liveAlertReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                registerReceiver(liveAlertReceiver, filter)
            }
            receiverRegistered = true
        }
    }

    override fun onStop() {
        if (receiverRegistered) {
            try { unregisterReceiver(liveAlertReceiver) } catch (_: Exception) {}
            receiverRegistered = false
        }
        super.onStop()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = intent.getStringExtra(EXTRA_NOTIF_PAYLOAD)
        if (!payload.isNullOrBlank()) {
            if (channel != null) {
                channel?.invokeMethod("onAdminNotifTap", payload)
            } else {
                pendingTapPayload = payload
            }
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                NOTIF_CHANNEL_ID,
                "RIDOVEXA Admin Alerts",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Support ticket alerts, KYC photo reviews, and order alerts"
                enableVibration(true)
            }
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.createNotificationChannel(ch)
        }
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) {
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    2001
                )
            }
        }
    }

    private fun isBatteryIgnored(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "startAlertService" -> {
                    val baseUrl = call.argument<String>("baseUrl") ?: ""
                    val token = call.argument<String>("token") ?: ""
                    val lastAlertId = call.argument<Int>("lastAlertId") ?: 0
                    if (baseUrl.isNotBlank() && token.isNotBlank()) {
                        AdminAlertService.saveSessionAndStart(this, baseUrl, token, lastAlertId)
                    }
                    result.success(true)
                }
                "stopAlertService" -> {
                    AdminAlertService.stop(this)
                    result.success(true)
                }
                "isBatteryOptimizationIgnored" -> {
                    result.success(isBatteryIgnored())
                }
                "requestIgnoreBatteryOptimization" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        try {
                            val i = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(i)
                        } catch (_: Exception) {
                            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                        }
                    }
                    result.success(true)
                }
                "showAdminNotification" -> {
                    val id = call.argument<Int>("id") ?: (System.currentTimeMillis() % 100000).toInt()
                    val title = call.argument<String>("title") ?: "RIDOVEXA Admin"
                    val body = call.argument<String>("body") ?: ""
                    val payload = call.argument<String>("payload") ?: "{}"
                    showSystemNotification(id, title, body, payload)
                    result.success(true)
                }
                "consumePendingNotifTap" -> {
                    val p = pendingTapPayload
                    pendingTapPayload = null
                    result.success(p)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun showSystemNotification(id: Int, title: String, body: String, payloadJson: String) {
        val tapIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_NOTIF_PAYLOAD, payloadJson)
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pendingIntent = PendingIntent.getActivity(this, id, tapIntent, piFlags)

        val builder = NotificationCompat.Builder(this, NOTIF_CHANNEL_ID)
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)

        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(id, builder.build())
    }
}
