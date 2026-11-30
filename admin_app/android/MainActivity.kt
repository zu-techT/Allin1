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
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedInputStream
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL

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
                "getAppVersionCode" -> {
                    result.success(getCurrentVersionCode())
                }
                "getAppVersionName" -> {
                    result.success(getCurrentVersionName())
                }
                "downloadAndInstallApk" -> {
                    val url = call.argument<String>("url")?.trim().orEmpty()
                    downloadAndInstallApk(url, result)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun getCurrentVersionCode(): Long {
        return try {
            val pInfo = packageManager.getPackageInfo(packageName, 0)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) pInfo.longVersionCode else pInfo.versionCode.toLong()
        } catch (_: Exception) {
            1L
        }
    }

    private fun getCurrentVersionName(): String {
        return try {
            val pInfo = packageManager.getPackageInfo(packageName, 0)
            pInfo.versionName ?: "1.0.0"
        } catch (_: Exception) {
            "1.0.0"
        }
    }

    private fun downloadAndInstallApk(urlStr: String, result: MethodChannel.Result) {
        if (urlStr.isEmpty()) {
            result.success("error:Download URL is empty")
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            try {
                val permIntent = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName")
                ).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(permIntent)
            } catch (_: Exception) {}
            result.success("needs_permission")
            return
        }

        Thread {
            var connection: HttpURLConnection? = null
            try {
                var currentUrl = urlStr
                var redirects = 0
                while (redirects < 5) {
                    val url = URL(currentUrl)
                    val nextConn = (url.openConnection() as HttpURLConnection).apply {
                        instanceFollowRedirects = false
                        connectTimeout = 20000
                        readTimeout = 60000
                        setRequestProperty("User-Agent", "RIDOVEXA-Admin-Updater/1.0")
                    }
                    connection = nextConn
                    nextConn.connect()
                    val code = nextConn.responseCode
                    if (code == HttpURLConnection.HTTP_MOVED_PERM ||
                        code == HttpURLConnection.HTTP_MOVED_TEMP ||
                        code == HttpURLConnection.HTTP_SEE_OTHER ||
                        code == 307 || code == 308
                    ) {
                        val location = nextConn.getHeaderField("Location")
                        nextConn.disconnect()
                        if (location.isNullOrBlank()) {
                            throw IllegalStateException("Redirect without Location header")
                        }
                        currentUrl = URL(url, location).toString()
                        redirects++
                        continue
                    }
                    break
                }

                val conn = connection ?: throw IllegalStateException("No HTTP connection")
                val code = conn.responseCode
                if (code !in 200..299) {
                    throw IllegalStateException("HTTP $code")
                }

                val contentLength = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    conn.contentLengthLong
                } else {
                    conn.contentLength.toLong()
                }

                val tempFile = File(cacheDir, "ridovexa_admin_update.apk.part")
                val outFile = File(cacheDir, "ridovexa_admin_update.apk")
                if (tempFile.exists()) tempFile.delete()

                BufferedInputStream(conn.inputStream, 16384).use { input ->
                    FileOutputStream(tempFile).use { output ->
                        val buffer = ByteArray(16384)
                        var downloaded = 0L
                        var lastPct = -2
                        while (true) {
                            val read = input.read(buffer)
                            if (read <= 0) break
                            output.write(buffer, 0, read)
                            downloaded += read
                            val pct = if (contentLength > 0L) {
                                ((downloaded * 100L) / contentLength).toInt().coerceIn(0, 100)
                            } else {
                                -1
                            }
                            if (pct != lastPct) {
                                lastPct = pct
                                runOnUiThread {
                                    channel?.invokeMethod("onApkDownloadProgress", pct)
                                }
                            }
                        }
                        output.flush()
                    }
                }

                if (outFile.exists()) outFile.delete()
                if (!tempFile.renameTo(outFile)) {
                    tempFile.copyTo(outFile, overwrite = true)
                    tempFile.delete()
                }

                val apkUri = FileProvider.getUriForFile(
                    this@MainActivity,
                    "$packageName.fileprovider",
                    outFile
                )
                val installIntent = Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(apkUri, "application/vnd.android.package-archive")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }

                runOnUiThread {
                    try {
                        channel?.invokeMethod("onApkDownloadProgress", 100)
                        startActivity(installIntent)
                        result.success("started")
                    } catch (e: Exception) {
                        result.success("error:${e.message ?: "Installer launch failed"}")
                    }
                }
            } catch (e: Exception) {
                runOnUiThread {
                    result.success("error:${e.message ?: "Download failed"}")
                }
            } finally {
                try {
                    connection?.disconnect()
                } catch (_: Exception) {}
            }
        }.start()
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
