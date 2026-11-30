package com.autoaccept.ridovexa_admin

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL

class AdminAlertService : Service() {
    companion object {
        const val PREFS_NAME = "ridovexa_admin_native"
        const val ACTION_START = "com.autoaccept.ridovexa_admin.START_ALERTS"
        const val ACTION_STOP = "com.autoaccept.ridovexa_admin.STOP_ALERTS"
        const val ACTION_LIVE_ALERT = "com.autoaccept.ridovexa_admin.NEW_ALERT"
        const val EXTRA_NOTIF_PAYLOAD = "admin_notif_payload"

        private const val CHANNEL_SERVICE = "ridovexa_admin_service"
        private const val CHANNEL_ALERTS = "ridovexa_admin_alerts"
        private const val SERVICE_NOTIF_ID = 9001

        fun saveSessionAndStart(context: Context, baseUrl: String, token: String, lastAlertId: Int) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val prevLast = prefs.getInt("last_alert_id", 0)
            prefs.edit()
                .putString("base_url", baseUrl.trim().trimEnd('/'))
                .putString("token", token.trim())
                .putInt("last_alert_id", maxOf(prevLast, lastAlertId))
                .apply()

            val intent = Intent(context, AdminAlertService::class.java).apply {
                action = ACTION_START
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .remove("token")
                .apply()
            val intent = Intent(context, AdminAlertService::class.java).apply {
                action = ACTION_STOP
            }
            context.startService(intent)
        }
    }

    @Volatile
    private var isRunning = false
    private var workerThread: Thread? = null
    @Volatile
    private var activeConn: HttpURLConnection? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannels()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            isRunning = false
            try { activeConn?.disconnect() } catch (_: Exception) {}
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
            stopSelf()
            return START_NOT_STICKY
        }

        val notif = buildServiceNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(SERVICE_NOTIF_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(SERVICE_NOTIF_ID, notif)
        }

        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val token = (prefs.getString("token", "") ?: "").trim()
        val baseUrl = (prefs.getString("base_url", "") ?: "").trim()
        if (token.isEmpty() || baseUrl.isEmpty()) {
            stopSelf()
            return START_NOT_STICKY
        }

        if (!isRunning) {
            isRunning = true
            workerThread = Thread { runAlertLoop() }.apply {
                isDaemon = true
                start()
            }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        isRunning = false
        try { activeConn?.disconnect() } catch (_: Exception) {}
        super.onDestroy()
    }

    private fun ensureChannels() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val srvCh = NotificationChannel(
                CHANNEL_SERVICE,
                "RIDOVEXA Admin Monitor",
                NotificationManager.IMPORTANCE_MIN
            ).apply {
                description = "Keeps instant ticket, payment, and order push alerts active"
                setShowBadge(false)
            }
            val alertCh = NotificationChannel(
                CHANNEL_ALERTS,
                "RIDOVEXA Admin Alerts",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Real-time notifications for driver tickets, orders, and plans"
                enableVibration(true)
            }
            nm.createNotificationChannel(srvCh)
            nm.createNotificationChannel(alertCh)
        }
    }

    private fun buildServiceNotification(): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pi = PendingIntent.getActivity(this, 101, openIntent, piFlags)

        return NotificationCompat.Builder(this, CHANNEL_SERVICE)
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle("RIDOVEXA Admin Live Alerts")
            .setContentText("Listening for instant tickets, orders & plan alerts")
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .setOngoing(true)
            .setContentIntent(pi)
            .build()
    }

    private fun runAlertLoop() {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        while (isRunning) {
            val baseUrl = (prefs.getString("base_url", "") ?: "").trim().trimEnd('/')
            val token = (prefs.getString("token", "") ?: "").trim()
            if (baseUrl.isEmpty() || token.isEmpty()) break

            val sinceId = prefs.getInt("last_alert_id", 0)
            var conn: HttpURLConnection? = null
            try {
                val streamUrl = "$baseUrl/api/admin/alerts/stream?sinceId=$sinceId"
                conn = (URL(streamUrl).openConnection() as HttpURLConnection).apply {
                    requestMethod = "GET"
                    connectTimeout = 12000
                    readTimeout = 45000
                    setRequestProperty("Authorization", "Bearer $token")
                    setRequestProperty("Accept", "text/event-stream")
                    setRequestProperty("Cache-Control", "no-cache")
                }
                activeConn = conn
                val code = conn.responseCode
                if (code == 401) {
                    isRunning = false
                    break
                }
                if (code in 200..299) {
                    val reader = BufferedReader(InputStreamReader(conn.inputStream, Charsets.UTF_8))
                    var currentEvent = ""
                    val dataBuf = StringBuilder()
                    while (isRunning) {
                        val line = reader.readLine() ?: break
                        if (line.isEmpty()) {
                            if (dataBuf.isNotEmpty()) {
                                val raw = dataBuf.toString().trim()
                                dataBuf.setLength(0)
                                if (currentEvent == "alert") {
                                    handleIncomingAlertJson(prefs, raw)
                                }
                            }
                            currentEvent = ""
                        } else if (line.startsWith("event:")) {
                            currentEvent = line.substring(6).trim()
                        } else if (line.startsWith("data:")) {
                            if (dataBuf.isNotEmpty()) dataBuf.append('\n')
                            dataBuf.append(line.substring(5).trim())
                        }
                    }
                }
            } catch (_: Exception) {
            } finally {
                try { conn?.disconnect() } catch (_: Exception) {}
                activeConn = null
            }

            if (!isRunning) break
            // Fallback sync check on reconnect + brief backoff
            fetchMissedViaRest(prefs, baseUrl, token)
            try { Thread.sleep(4000L) } catch (_: InterruptedException) { break }
        }
    }

    private fun fetchMissedViaRest(prefs: android.content.SharedPreferences, baseUrl: String, token: String) {
        var conn: HttpURLConnection? = null
        try {
            conn = (URL("$baseUrl/api/admin/admin-notifications").openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 8000
                readTimeout = 8000
                setRequestProperty("Authorization", "Bearer $token")
            }
            if (conn.responseCode in 200..299) {
                val body = conn.inputStream.bufferedReader().readText()
                val json = JSONObject(body)
                val arr = json.optJSONArray("notifications") ?: return
                val lastSeen = prefs.getInt("last_alert_id", 0)
                if (lastSeen == 0 && arr.length() > 0) {
                    val topId = arr.optJSONObject(0)?.optInt("id", 0) ?: 0
                    if (topId > 0) prefs.edit().putInt("last_alert_id", topId).apply()
                    return
                }
                for (i in (arr.length() - 1) downTo 0) {
                    val obj = arr.optJSONObject(i) ?: continue
                    val id = obj.optInt("id", 0)
                    if (id > lastSeen && !obj.optBoolean("is_read", false)) {
                        handleIncomingAlertJson(prefs, obj.toString())
                    }
                }
            }
        } catch (_: Exception) {
        } finally {
            try { conn?.disconnect() } catch (_: Exception) {}
        }
    }

    private fun handleIncomingAlertJson(prefs: android.content.SharedPreferences, rawJson: String) {
        try {
            val obj = JSONObject(rawJson)
            val id = obj.optInt("id", 0)
            val prev = prefs.getInt("last_alert_id", 0)
            if (id <= 0 || id <= prev) return

            prefs.edit().putInt("last_alert_id", id).apply()
            if (!obj.optBoolean("is_read", false)) {
                val title = obj.optString("title", "RIDOVEXA Admin Alert")
                val body = obj.optString("body", "")
                showHeadsUpNotification(id, title, body, rawJson)
            }

            val bcast = Intent(ACTION_LIVE_ALERT).apply {
                setPackage(packageName)
                putExtra(EXTRA_NOTIF_PAYLOAD, rawJson)
            }
            sendBroadcast(bcast)
        } catch (_: Exception) {}
    }

    private fun showHeadsUpNotification(id: Int, title: String, body: String, payloadJson: String) {
        val tapIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_NOTIF_PAYLOAD, payloadJson)
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pendingIntent = PendingIntent.getActivity(this, id, tapIntent, piFlags)

        val builder = NotificationCompat.Builder(this, CHANNEL_ALERTS)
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
