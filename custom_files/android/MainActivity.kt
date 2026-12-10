package com.autoaccept.ride_auto_accept

import android.Manifest
import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationManager
import android.util.Base64
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.text.TextUtils
import androidx.core.app.ActivityCompat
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
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.sin
import kotlin.math.tanh

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.autoaccept.ride_auto_accept/accessibility"
    private var methodChannel: MethodChannel? = null
    private var mediaPlayer: MediaPlayer? = null
    private var pendingLocationResult: MethodChannel.Result? = null
    private var pendingSelfieResult: MethodChannel.Result? = null

    companion object {
        private const val REQ_LIVENESS_SELFIE = 2001
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannel()
        requestNotificationPermissionIfNeeded()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "ridovexa_alerts",
                "RIDOVEXA Push Alerts",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Live announcements, order alerts, and update notices from RIDOVEXA"
            }
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.createNotificationChannel(channel)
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
                    1001
                )
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isAccessibilityEnabled" -> {
                    result.success(isAccessibilityServiceEnabled() && OrderAccessibilityService.isServiceConnected())
                }
                "getAccessibilityStatus" -> {
                    result.success(
                        mapOf(
                            "settingEnabled" to isAccessibilityServiceEnabled(),
                            "serviceConnected" to OrderAccessibilityService.isServiceConnected()
                        )
                    )
                }
                "openAccessibilitySettings" -> {
                    val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    result.success(true)
                }
                "disableAccessibilityForPayment" -> {
                    val disabled = OrderAccessibilityService.disableForPayment(this)
                    if (!disabled) {
                        val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                    }
                    result.success(disabled)
                }
                "requestIgnoreBatteryOptimization" -> {
                    requestBatteryExemption()
                    result.success(true)
                }
                "isBatteryOptimizationIgnored" -> {
                    result.success(isBatteryIgnored())
                }
                "playStartupSound" -> {
                    playStartupChime()
                    result.success(true)
                }
                "launchApp" -> {
                    val pkg = call.argument<String>("packageName")?.trim().orEmpty()
                    result.success(launchTargetApp(pkg))
                }
                "getInstalledApps" -> {
                    val pkgs = call.argument<Map<String, String>>("packages").orEmpty()
                    val statusMap = mutableMapOf<String, Boolean>()
                    for ((key, pkg) in pkgs) {
                        val trimmed = pkg.trim()
                        val candidates = candidatePackagesFor(key, trimmed)
                        statusMap[key] = candidates.any {
                            packageManager.getLaunchIntentForPackage(it) != null
                        }
                    }
                    result.success(statusMap)
                }
                "openPlayStore" -> {
                    val pkg = call.argument<String>("packageName")?.trim().orEmpty()
                    result.success(openPlayStoreFor(pkg))
                }
                "openExternalUrl" -> {
                    val url = call.argument<String>("url")?.trim().orEmpty()
                    result.success(openUrl(url))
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
                "canDrawOverlays" -> {
                    result.success(canDrawOverlays())
                }
                "requestOverlayPermission" -> {
                    requestOverlayPermission()
                    result.success(true)
                }
                "startFloatingHud" -> {
                    result.success(startFloatingHud())
                }
                "stopFloatingHud" -> {
                    stopFloatingHud()
                    result.success(true)
                }
                "refreshFloatingHud" -> {
                    refreshFloatingHud()
                    result.success(true)
                }
                "isFloatingHudRunning" -> {
                    result.success(FloatingOverlayService.isRunning)
                }
                "setDebugWindowEnabled" -> {
                    val enable = call.argument<Boolean>("enabled") ?: false
                    result.success(setDebugWindowEnabled(enable))
                }
                "getDeviceId" -> {
                    result.success(getStableDeviceId())
                }
                "getDeviceHealthInfo" -> {
                    result.success(getDeviceHealthInfoMap())
                }
                "openOemAutostartSettings" -> {
                    result.success(openOemAutostartSettings())
                }
                "openAppDetailsSettings" -> {
                    result.success(openAppDetailsSettings())
                }
                "getCurrentGpsLocation" -> {
                    handleGetCurrentGpsLocation(result)
                }
                "openLocationSettings" -> {
                    result.success(openLocationSettings())
                }
                "captureLivenessSelfie" -> {
                    val blinkReq = call.argument<Boolean>("blinkRequired") ?: true
                    pendingSelfieResult?.success(mapOf("ok" to false, "cancelled" to true, "error" to "superseded"))
                    pendingSelfieResult = result
                    try {
                        val intent = Intent(this, SelfieLivenessActivity::class.java).apply {
                            putExtra(SelfieLivenessActivity.EXTRA_BLINK_REQUIRED, blinkReq)
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_LIVENESS_SELFIE)
                    } catch (e: Exception) {
                        pendingSelfieResult = null
                        result.success(mapOf("ok" to false, "error" to (e.message ?: "launch_failed")))
                    }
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
                val bustSep = if (urlStr.contains("?")) "&" else "?"
                var currentUrl = "$urlStr${bustSep}cb=${System.currentTimeMillis()}"
                var redirects = 0
                while (redirects < 5) {
                    val url = URL(currentUrl)
                    val nextConn = (url.openConnection() as HttpURLConnection).apply {
                        instanceFollowRedirects = false
                        useCaches = false
                        connectTimeout = 20000
                        readTimeout = 60000
                        setRequestProperty("User-Agent", "RIDOVEXA-Updater/1.0")
                        setRequestProperty("Cache-Control", "no-cache, no-store, must-revalidate")
                        setRequestProperty("Pragma", "no-cache")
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

                val tempFile = File(cacheDir, "ridovexa_update.apk.part")
                val outFile = File(cacheDir, "ridovexa_update.apk")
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
                                    methodChannel?.invokeMethod("onApkDownloadProgress", pct)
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

                val installedCode = getCurrentVersionCode()
                val archiveInfo = packageManager.getPackageArchiveInfo(outFile.absolutePath, 0)
                val archiveCode = if (archiveInfo != null) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        archiveInfo.longVersionCode
                    } else {
                        @Suppress("DEPRECATION")
                        archiveInfo.versionCode.toLong()
                    }
                } else {
                    -1L
                }
                if (archiveCode in 1..installedCode) {
                    throw IllegalStateException(
                        "New update APK is still compiling on cloud server (~2 mins). Please tap Update & Install again in 1-2 minutes."
                    )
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
                        methodChannel?.invokeMethod("onApkDownloadProgress", 100)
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

    private fun openUrl(url: String): Boolean {
        if (url.isEmpty()) return false
        return try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun candidatePackagesFor(keyOrPkg: String, primary: String = keyOrPkg): List<String> {
        val lower = keyOrPkg.lowercase()
        return when {
            lower == "porter" || lower.contains("porter") -> listOf(
                primary,
                "com.theporter.android.driverapp",
                "com.theporter.android.partnerapp",
                "in.theporter.driverapp"
            )
            lower == "rapido" || lower.contains("rapido") -> listOf(
                primary,
                "com.rapido.rider",
                "com.rapido.captain",
                "com.rapido.partner"
            )
            lower == "ola" || lower.contains("ola") -> listOf(
                primary,
                "com.olacabs.oladriver",
                "com.olacabs.partner",
                "com.olacabs.driver"
            )
            lower == "uber" || lower.contains("uber") -> listOf(
                primary,
                "com.ubercab.driver",
                "com.ubercab.uberdriver"
            )
            else -> listOf(primary)
        }.map { it.trim() }.filter { it.isNotEmpty() }.distinct()
    }

    private fun launchTargetApp(pkg: String): Boolean {
        if (pkg.isEmpty()) return false
        val candidates = candidatePackagesFor(pkg, pkg)
        for (candidate in candidates) {
            try {
                val launchIntent = packageManager.getLaunchIntentForPackage(candidate) ?: continue
                launchIntent.addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED
                )
                startActivity(launchIntent)
                return true
            } catch (_: Exception) {}
        }
        val keyword = when {
            pkg.contains("porter", ignoreCase = true) -> "porter"
            pkg.contains("rapido", ignoreCase = true) -> "rapido"
            pkg.contains("ola", ignoreCase = true) -> "ola"
            pkg.contains("uber", ignoreCase = true) -> "uber"
            else -> null
        }
        if (keyword != null) {
            try {
                val mainIntent = Intent(Intent.ACTION_MAIN, null).apply {
                    addCategory(Intent.CATEGORY_LAUNCHER)
                }
                val apps = packageManager.queryIntentActivities(mainIntent, 0)
                for (info in apps) {
                    val pName = info.activityInfo.packageName
                    if (!pName.equals(packageName, ignoreCase = true) &&
                        pName.contains(keyword, ignoreCase = true) &&
                        !pName.contains("passenger", ignoreCase = true) &&
                        !pName.contains("customer", ignoreCase = true)
                    ) {
                        val intent = packageManager.getLaunchIntentForPackage(pName) ?: continue
                        intent.addFlags(
                            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED
                        )
                        startActivity(intent)
                        return true
                    }
                }
            } catch (_: Exception) {}
        }
        return false
    }

    private fun openPlayStoreFor(pkg: String): Boolean {
        if (pkg.isEmpty()) return false
        return try {
            val marketIntent = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$pkg")).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(marketIntent)
            true
        } catch (_: Exception) {
            try {
                val webIntent = Intent(
                    Intent.ACTION_VIEW,
                    Uri.parse("https://play.google.com/store/apps/details?id=$pkg")
                ).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(webIntent)
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    private fun playStartupChime() {
        try {
            val oldFile = File(cacheDir, "zup_whoosh_v2.wav")
            if (oldFile.exists()) oldFile.delete()

            val wavFile = File(cacheDir, "ridovexa_chime_v3.wav")
            if (!wavFile.exists() || wavFile.length() < 1000L) {
                generateRidovexaChimeWav(wavFile)
            }

            mediaPlayer?.release()
            mediaPlayer = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                setDataSource(wavFile.absolutePath)
                setVolume(0.90f, 0.90f)
                setOnCompletionListener { mp ->
                    mp.release()
                    if (mediaPlayer === mp) mediaPlayer = null
                }
                prepare()
                start()
            }
        } catch (_: Exception) {
        }
    }

    private fun generateRidovexaChimeWav(targetFile: File) {
        val sampleRate = 44100
        val durationSec = 1.15
        val numSamples = (sampleRate * durationSec).toInt()
        val pcmBytes = ByteArray(numSamples * 2)
        val buffer = ByteBuffer.wrap(pcmBytes).order(ByteOrder.LITTLE_ENDIAN)

        // Warm ascending C-Major crystal bell-marimba arpeggio (C5 -> E5 -> G5 -> C6)
        val noteStarts = doubleArrayOf(0.00, 0.095, 0.19, 0.295)
        val noteFreqs = doubleArrayOf(523.25, 659.25, 783.99, 1046.50)
        val noteAmps = doubleArrayOf(0.34, 0.34, 0.36, 0.44)
        val noteDecays = doubleArrayOf(5.4, 5.0, 4.6, 3.1)

        for (i in 0 until numSamples) {
            val t = i.toDouble() / sampleRate
            var mix = 0.0

            for (n in noteStarts.indices) {
                val dt = t - noteStarts[n]
                if (dt >= 0.0) {
                    val attack = (dt / 0.009).coerceIn(0.0, 1.0)
                    val env = attack * exp(-noteDecays[n] * dt)
                    val f = noteFreqs[n]
                    val tone = 0.76 * sin(2.0 * PI * f * dt) +
                        0.18 * sin(2.0 * PI * (f * 2.0) * dt) * exp(-9.5 * dt) +
                        0.06 * sin(2.0 * PI * (f * 3.0) * dt) * exp(-22.0 * dt)
                    mix += noteAmps[n] * env * tone
                }
            }

            // Soft warm harmonic pad beneath the arpeggio (C4 + G4)
            if (t >= 0.12) {
                val pt = t - 0.12
                val padAttack = (pt / 0.12).coerceIn(0.0, 1.0)
                val padEnv = padAttack * exp(-2.7 * pt)
                val padTone = 0.55 * sin(2.0 * PI * 261.63 * pt) +
                    0.45 * sin(2.0 * PI * 392.00 * pt)
                mix += 0.11 * padEnv * padTone
            }

            // Smooth end fade-out to prevent trailing click
            val endFade = ((durationSec - t) / 0.15).coerceIn(0.0, 1.0)
            val shaped = tanh(mix * 0.95) * 0.85 * endFade
            val clamped = (shaped * Short.MAX_VALUE).toInt()
                .coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
            buffer.putShort(clamped.toShort())
        }

        val byteRate = sampleRate * 2
        val dataSize = pcmBytes.size
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN).apply {
            put("RIFF".toByteArray(Charsets.US_ASCII))
            putInt(36 + dataSize)
            put("WAVE".toByteArray(Charsets.US_ASCII))
            put("fmt ".toByteArray(Charsets.US_ASCII))
            putInt(16)
            putShort(1) // PCM
            putShort(1) // Mono
            putInt(sampleRate)
            putInt(byteRate)
            putShort(2) // Block align
            putShort(16) // Bits per sample
            put("data".toByteArray(Charsets.US_ASCII))
            putInt(dataSize)
        }

        FileOutputStream(targetFile).use { fos ->
            fos.write(header.array())
            fos.write(pcmBytes)
        }
    }

    private fun isAccessibilityServiceEnabled(): Boolean {
        val expectedComponentName = ComponentName(this, OrderAccessibilityService::class.java)
        val enabledServicesSetting = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false

        val colonSplitter = TextUtils.SimpleStringSplitter(':')
        colonSplitter.setString(enabledServicesSetting)
        while (colonSplitter.hasNext()) {
            val componentNameString = colonSplitter.next()
            val enabledComponent = ComponentName.unflattenFromString(componentNameString)
            if (enabledComponent != null && enabledComponent == expectedComponentName) {
                return true
            }
        }
        return false
    }

    private fun isBatteryIgnored(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            return pm.isIgnoringBatteryOptimizations(packageName)
        }
        return true
    }

    private fun requestBatteryExemption() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            if (!pm.isIgnoringBatteryOptimizations(packageName)) {
                try {
                    val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                        data = Uri.parse("package:$packageName")
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(intent)
                } catch (e: Exception) {
                    val fallback = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(fallback)
                }
            }
        }
    }

    private fun canDrawOverlays(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }
    }

    private fun requestOverlayPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
            try {
                val intent = Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:$packageName")
                ).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
            } catch (_: Exception) {}
        }
    }

    private fun launchOverlayService(): Boolean {
        if (!canDrawOverlays()) return false
        return try {
            val intent = Intent(this, FloatingOverlayService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun startFloatingHud(): Boolean {
        if (!canDrawOverlays()) return false
        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        prefs.edit().putBoolean("flutter.hud_active", true).apply()
        return launchOverlayService()
    }

    private fun setDebugWindowEnabled(enabled: Boolean): Boolean {
        if (enabled && !canDrawOverlays()) return false
        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        prefs.edit().putBoolean("flutter.debug_window_enabled", enabled).apply()
        if (enabled) {
            val started = if (!FloatingOverlayService.isRunning) launchOverlayService() else true
            refreshFloatingHud()
            return started
        }
        refreshFloatingHud()
        return true
    }

    private fun stopFloatingHud() {
        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        prefs.edit().putBoolean("flutter.hud_active", false).apply()
        val keepForDebug = prefs.getBoolean("flutter.debug_window_enabled", false)
        if (keepForDebug && FloatingOverlayService.isRunning) {
            refreshFloatingHud()
        } else {
            try {
                stopService(Intent(this, FloatingOverlayService::class.java))
            } catch (_: Exception) {}
        }
    }

    private fun refreshFloatingHud() {
        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (!FloatingOverlayService.isRunning) {
            if (prefs.getBoolean("flutter.debug_window_enabled", false) && canDrawOverlays()) {
                launchOverlayService()
            }
            return
        }
        try {
            val intent = Intent(FloatingOverlayService.ACTION_REFRESH).apply {
                setPackage(packageName)
            }
            sendBroadcast(intent)
        } catch (_: Exception) {}
    }

    private fun getStableDeviceId(): String {
        val prefs = getSharedPreferences("ridovexa_device_prefs", Context.MODE_PRIVATE)
        val cached = prefs.getString("stable_device_id", "")?.trim().orEmpty()
        if (cached.isNotEmpty()) return cached

        val androidId = try {
            Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID)?.trim().orEmpty()
        } catch (_: Exception) {
            ""
        }
        val validAndroidId = androidId.isNotEmpty() && androidId != "9774d56d682e549c"
        val resolved = if (validAndroidId) "AND-$androidId" else "UUID-${UUID.randomUUID()}"
        prefs.edit().putString("stable_device_id", resolved).apply()
        return resolved
    }

    private fun prettyDeviceName(): String {
        val mfg = Build.MANUFACTURER.orEmpty().trim()
        val model = Build.MODEL.orEmpty().trim()
        val capMfg = if (mfg.isNotEmpty()) {
            mfg.replaceFirstChar { if (it.isLowerCase()) it.titlecase() else it.toString() }
        } else ""
        return when {
            model.isEmpty() && capMfg.isEmpty() -> "Android Device"
            model.lowercase().startsWith(capMfg.lowercase()) -> model
            else -> "$capMfg $model".trim()
        }
    }

    private fun getDeviceHealthInfoMap(): Map<String, Any> {
        return mapOf(
            "deviceId" to getStableDeviceId(),
            "deviceName" to prettyDeviceName(),
            "brand" to Build.MANUFACTURER.orEmpty().trim(),
            "model" to Build.MODEL.orEmpty().trim(),
            "androidVersion" to "Android ${Build.VERSION.RELEASE ?: ""} (API ${Build.VERSION.SDK_INT})",
            "accessibilityOk" to (isAccessibilityServiceEnabled() && OrderAccessibilityService.isServiceConnected()),
            "accessibilitySettingEnabled" to isAccessibilityServiceEnabled(),
            "accessibilityConnected" to OrderAccessibilityService.isServiceConnected(),
            "batteryOk" to isBatteryIgnored(),
            "overlayOk" to canDrawOverlays(),
            "hudRunning" to FloatingOverlayService.isRunning
        )
    }

    private fun openAppDetailsSettings(): Boolean {
        return try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:$packageName")
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openOemAutostartSettings(): Boolean {
        val candidates = listOf(
            ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity"),
            ComponentName("com.miui.securitycenter", "com.miui.powercenter.PowerSettings"),
            ComponentName("com.coloros.safecenter", "com.coloros.safecenter.permission.startup.StartupAppListActivity"),
            ComponentName("com.coloros.safecenter", "com.coloros.safecenter.startupapp.StartupAppListActivity"),
            ComponentName("com.oppo.safe", "com.oppo.safe.permission.startup.StartupAppListActivity"),
            ComponentName("com.oplus.battery", "com.oplus.powermanager.fuelgaue.PowerControlActivity"),
            ComponentName("com.oneplus.security", "com.oneplus.security.chainlaunch.view.ChainLaunchAppListActivity"),
            ComponentName("com.iqoo.secure", "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity"),
            ComponentName("com.iqoo.secure", "com.iqoo.secure.ui.phoneoptimize.BgStartUpManagerActivity"),
            ComponentName("com.vivo.permissionmanager", "com.vivo.permissionmanager.activity.BgStartUpManagerActivity"),
            ComponentName("com.samsung.android.lool", "com.samsung.android.sm.battery.ui.BatteryActivity"),
            ComponentName("com.samsung.android.sm", "com.samsung.android.sm.ui.battery.BatteryActivity"),
            ComponentName("com.huawei.systemmanager", "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"),
            ComponentName("com.huawei.systemmanager", "com.huawei.systemmanager.optimize.process.ProtectActivity"),
            ComponentName("com.asus.mobilemanager", "com.asus.mobilemanager.entry.FunctionActivity"),
            ComponentName("com.letv.android.letvsafe", "com.letv.android.letvsafe.AutobootManageActivity"),
            ComponentName("com.transsion.phonemanager", "com.itel.autobootmanager.activity.AutoBootMgrActivity")
        )
        for (comp in candidates) {
            try {
                val intent = Intent().apply {
                    component = comp
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                if (packageManager.resolveActivity(intent, 0) != null) {
                    startActivity(intent)
                    return true
                }
            } catch (_: Exception) {}
        }
        return openAppDetailsSettings()
    }

    private fun openLocationSettings(): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun handleGetCurrentGpsLocation(result: MethodChannel.Result) {
        val fineGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        val coarseGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_COARSE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED

        if (!fineGranted && !coarseGranted) {
            pendingLocationResult?.success(mapOf("ok" to false, "error" to "superseded"))
            pendingLocationResult = result
            ActivityCompat.requestPermissions(
                this,
                arrayOf(
                    Manifest.permission.ACCESS_FINE_LOCATION,
                    Manifest.permission.ACCESS_COARSE_LOCATION
                ),
                1002
            )
            return
        }
        fetchBestGpsLocation(result)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 1002) {
            val res = pendingLocationResult
            pendingLocationResult = null
            if (res == null) return
            val granted = grantResults.any { it == PackageManager.PERMISSION_GRANTED }
            if (granted) {
                fetchBestGpsLocation(res)
            } else {
                res.success(mapOf("ok" to false, "error" to "permission_denied"))
            }
        }
    }

    @Suppress("MissingPermission")
    private fun fetchBestGpsLocation(result: MethodChannel.Result) {
        try {
            val lm = getSystemService(Context.LOCATION_SERVICE) as LocationManager
            val gpsOn = try { lm.isProviderEnabled(LocationManager.GPS_PROVIDER) } catch (_: Exception) { false }
            val netOn = try { lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER) } catch (_: Exception) { false }

            val candidates = mutableListOf<Location>()
            for (prov in listOf(
                LocationManager.GPS_PROVIDER,
                LocationManager.NETWORK_PROVIDER,
                LocationManager.PASSIVE_PROVIDER
            )) {
                try {
                    lm.getLastKnownLocation(prov)?.let { candidates.add(it) }
                } catch (_: Exception) {}
            }
            val bestLast = candidates.maxByOrNull { it.time }

            if (bestLast != null &&
                (System.currentTimeMillis() - bestLast.time) <= 180_000L &&
                bestLast.accuracy <= 250f
            ) {
                result.success(
                    mapOf(
                        "ok" to true,
                        "lat" to bestLast.latitude,
                        "lng" to bestLast.longitude,
                        "accuracy" to bestLast.accuracy.toDouble()
                    )
                )
                return
            }

            if (!gpsOn && !netOn) {
                if (bestLast != null) {
                    result.success(
                        mapOf(
                            "ok" to true,
                            "lat" to bestLast.latitude,
                            "lng" to bestLast.longitude,
                            "accuracy" to bestLast.accuracy.toDouble()
                        )
                    )
                } else {
                    result.success(mapOf("ok" to false, "error" to "location_disabled"))
                }
                return
            }

            val replied = AtomicBoolean(false)
            val handler = Handler(Looper.getMainLooper())
            val activeSignals = mutableListOf<CancellationSignal>()
            val activeListeners = mutableListOf<LocationListener>()

            fun finishWith(loc: Location?, err: String? = null) {
                if (!replied.compareAndSet(false, true)) return
                for (sig in activeSignals) {
                    try { sig.cancel() } catch (_: Exception) {}
                }
                for (lst in activeListeners) {
                    try { lm.removeUpdates(lst) } catch (_: Exception) {}
                }
                handler.removeCallbacksAndMessages(null)
                runOnUiThread {
                    if (loc != null) {
                        result.success(
                            mapOf(
                                "ok" to true,
                                "lat" to loc.latitude,
                                "lng" to loc.longitude,
                                "accuracy" to loc.accuracy.toDouble()
                            )
                        )
                    } else {
                        result.success(mapOf("ok" to false, "error" to (err ?: "location_unavailable")))
                    }
                }
            }

            val providers = mutableListOf<String>()
            if (netOn) providers.add(LocationManager.NETWORK_PROVIDER)
            if (gpsOn) providers.add(LocationManager.GPS_PROVIDER)

            for (prov in providers) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    val sig = CancellationSignal()
                    activeSignals.add(sig)
                    try {
                        lm.getCurrentLocation(
                            prov,
                            sig,
                            mainExecutor,
                            java.util.function.Consumer { loc ->
                                if (loc != null) finishWith(loc)
                            }
                        )
                    } catch (_: Exception) {}
                } else {
                    val listener = object : LocationListener {
                        override fun onLocationChanged(location: Location) {
                            finishWith(location)
                        }
                        @Deprecated("Deprecated in Java")
                        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                        override fun onProviderEnabled(provider: String) {}
                        override fun onProviderDisabled(provider: String) {}
                    }
                    activeListeners.add(listener)
                    try {
                        lm.requestLocationUpdates(prov, 0L, 0f, listener, Looper.getMainLooper())
                    } catch (_: Exception) {}
                }
            }

            handler.postDelayed({
                finishWith(bestLast, if (bestLast == null) "timeout" else null)
            }, 6500L)
        } catch (e: Exception) {
            result.success(mapOf("ok" to false, "error" to (e.message ?: "gps_error")))
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_LIVENESS_SELFIE) {
            val res = pendingSelfieResult
            pendingSelfieResult = null
            if (res == null) return

            if (resultCode == Activity.RESULT_OK && data != null) {
                val path = data.getStringExtra(SelfieLivenessActivity.EXTRA_FILE_PATH).orEmpty()
                val verified = data.getBooleanExtra(SelfieLivenessActivity.EXTRA_LIVENESS_VERIFIED, false)
                val method = data.getStringExtra(SelfieLivenessActivity.EXTRA_LIVENESS_METHOD).orEmpty()
                if (path.isNotEmpty()) {
                    try {
                        val f = File(path)
                        val bytes = f.readBytes()
                        f.delete()
                        val b64 = Base64.encodeToString(bytes, Base64.NO_WRAP)
                        res.success(
                            mapOf(
                                "ok" to true,
                                "photoBase64" to b64,
                                "livenessVerified" to verified,
                                "livenessMethod" to method
                            )
                        )
                        return
                    } catch (e: Exception) {
                        res.success(mapOf("ok" to false, "error" to (e.message ?: "read_failed")))
                        return
                    }
                }
            }
            val errMsg = data?.getStringExtra(SelfieLivenessActivity.EXTRA_ERROR)
            res.success(
                mapOf(
                    "ok" to false,
                    "cancelled" to (errMsg.isNullOrBlank()),
                    "error" to (errMsg ?: "Cancelled")
                )
            )
        }
    }

    override fun onDestroy() {
        mediaPlayer?.release()
        mediaPlayer = null
        super.onDestroy()
    }
}
