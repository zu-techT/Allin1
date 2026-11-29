package com.autoaccept.ride_auto_accept

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.text.TextUtils
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.sin
import kotlin.math.tanh

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.autoaccept.ride_auto_accept/accessibility"
    private var mediaPlayer: MediaPlayer? = null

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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isAccessibilityEnabled" -> {
                    result.success(isAccessibilityServiceEnabled())
                }
                "openAccessibilitySettings" -> {
                    val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    result.success(true)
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
                        statusMap[key] = trimmed.isNotEmpty() &&
                            packageManager.getLaunchIntentForPackage(trimmed) != null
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

    private fun launchTargetApp(pkg: String): Boolean {
        if (pkg.isEmpty()) return false
        return try {
            val launchIntent = packageManager.getLaunchIntentForPackage(pkg) ?: return false
            launchIntent.addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED
            )
            startActivity(launchIntent)
            true
        } catch (_: Exception) {
            false
        }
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

    override fun onDestroy() {
        mediaPlayer?.release()
        mediaPlayer = null
        super.onDestroy()
    }
}
