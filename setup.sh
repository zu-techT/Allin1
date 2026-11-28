#!/bin/bash
set -e

echo "Creating project directories..."
mkdir -p .github/workflows
mkdir -p custom_files/lib
mkdir -p custom_files/android

# 1. pubspec.yaml
cat << 'INNER_EOF' > custom_files/pubspec.yaml
name: ride_auto_accept
description: Unified Auto Order Accept for Porter, Rapido, Ola, and Uber
publish_to: 'none'
version: 1.0.0+1

environment:
  sdk: '>=3.0.0 <4.0.0'

dependencies:
  flutter:
    sdk: flutter
  shared_preferences: ^2.3.2

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^4.0.0

flutter:
  uses-material-design: true
INNER_EOF

# 2. AndroidManifest.xml
cat << 'INNER_EOF' > custom_files/android/AndroidManifest.xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />

    <application
        android:label="Auto Order Accept"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher">

        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop"
            android:taskAffinity=""
            android:theme="@style/LaunchTheme"
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
            android:hardwareAccelerated="true"
            android:windowSoftInputMode="adjustResize">
            <meta-data
                android:name="io.flutter.embedding.android.NormalTheme"
                android:resource="@style/NormalTheme" />
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <service
            android:name=".OrderAccessibilityService"
            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE"
            android:exported="true">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService" />
            </intent-filter>
            <meta-data
                android:name="android.accessibilityservice"
                android:resource="@xml/accessibility_service_config" />
        </service>

        <meta-data
            android:name="flutterEmbedding"
            android:value="2" />
    </application>

    <queries>
        <intent>
            <action android:name="android.intent.action.PROCESS_TEXT" />
            <data android:mimeType="text/plain" />
        </intent>
    </queries>
</manifest>
INNER_EOF

# 3. accessibility_service_config.xml
cat << 'INNER_EOF' > custom_files/android/accessibility_service_config.xml
<?xml version="1.0" encoding="utf-8"?>
<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android"
    android:accessibilityEventTypes="typeWindowContentChanged|typeWindowStateChanged"
    android:accessibilityFeedbackType="feedbackGeneric"
    android:accessibilityFlags="flagDefault|flagRetrieveInteractiveWindows|flagReportViewIds|flagIncludeNotImportantViews"
    android:canPerformGestures="true"
    android:canRetrieveWindowContent="true"
    android:description="@string/app_name"
    android:notificationTimeout="80" />
INNER_EOF

# 4. MainActivity.kt
cat << 'INNER_EOF' > custom_files/android/MainActivity.kt
package com.autoaccept.ride_auto_accept

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.text.TextUtils
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.autoaccept.ride_auto_accept/accessibility"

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
                else -> result.notImplemented()
            }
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
}
INNER_EOF

# 5. OrderAccessibilityService.kt
cat << 'INNER_EOF' > custom_files/android/OrderAccessibilityService.kt
package com.autoaccept.ride_auto_accept

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Context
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

        // Sort top to bottom
        allNodes.sortBy { it.bounds.top }

        // 1. Detect Accept Button or Slider
        val acceptNode = findAcceptNode(allNodes, appKey) ?: return

        // Cooldown check (2.5 sec) so same order isn't triggered twice
        val now = System.currentTimeMillis()
        if (now - lastActionTimestamp < 2500L) return

        // 2. Parse screen info (Fare, Pickup km, Drop km, Full text)
        val combinedText = allNodes.joinToString(" | ") { it.text }
        val lowerCombined = combinedText.lowercase(Locale.getDefault())

        val fare = extractFare(allNodes)
        val distances = extractDistancesKm(allNodes)
        val pickupKm = if (distances.isNotEmpty()) distances[0] else null
        val dropKm = if (distances.size >= 2) distances[1] else null

        // 3. Read Filters for this specific app
        val minFareEnabled = prefs.getBoolean("flutter.${appKey}_min_fare_enabled", true)
        val minFare = prefs.getString("flutter.${appKey}_min_fare", "50")?.toDoubleOrNull() ?: 50.0

        val pickupRangeEnabled = prefs.getBoolean("flutter.${appKey}_pickup_enabled", true)
        val maxPickupKm = prefs.getString("flutter.${appKey}_max_pickup", "3.0")?.toDoubleOrNull() ?: 3.0

        val dropRangeEnabled = prefs.getBoolean("flutter.${appKey}_drop_range_enabled", false)
        val maxDropKm = prefs.getString("flutter.${appKey}_max_drop", "15.0")?.toDoubleOrNull() ?: 15.0

        val dropLocationEnabled = prefs.getBoolean("flutter.${appKey}_drop_loc_enabled", false)
        val dropLocationsRaw = prefs.getString("flutter.${appKey}_drop_locations", "") ?: ""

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

        // Filter C: Drop Location (Auto-disables Minimum Fare check)
        if (dropLocationEnabled) {
            val keywords = dropLocationsRaw.split(",")
                .map { it.trim().lowercase(Locale.getDefault()) }
                .filter { it.isNotEmpty() }

            if (keywords.isEmpty()) {
                logOnce(prefs, "$displayTitle SKIP: Drop Location ON hai par area empty hai")
                return
            }

            val matchedArea = keywords.firstOrNull { lowerCombined.contains(it) }
            if (matchedArea == null) {
                logOnce(prefs, "$displayTitle SKIP: Drop area match nahi hua ($dropLocationsRaw)")
                return
            }

            // Matched Drop Location -> Accept!
            lastActionTimestamp = now
            executeAccept(appKey, acceptNode)
            incrementAcceptedCount(prefs)
            val fareStr = if (fare != null) "₹${fare.toInt()}" else "N/A"
            val pickStr = if (pickupKm != null) "${pickupKm}km" else "N/A"
            addLog(prefs, "$displayTitle ACCEPTED [Area: $matchedArea | Fare: $fareStr | Pick: $pickStr]")
            return
        }

        // Filter D: Minimum Fare (Runs when Drop Location is OFF)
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

        // All conditions passed -> Accept Order!
        lastActionTimestamp = now
        executeAccept(appKey, acceptNode)
        incrementAcceptedCount(prefs)
        val fareStr = if (fare != null) "₹${fare.toInt()}" else "Any"
        val pickStr = if (pickupKm != null) "${pickupKm}km" else "-"
        addLog(prefs, "$displayTitle ACCEPTED [Fare: $fareStr | Pickup: $pickStr]")
    }

    private fun resolveEnabledAppKey(pkg: String, prefs: android.content.SharedPreferences): String? {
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
            // Smart fallback matching for regional/partner package variants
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
            "accept"
        )

        // Prefer bottom half of screen where accept sliders/buttons reside
        val screenHeight = resources.displayMetrics.heightPixels
        val candidates = nodes.filter { item ->
            val lower = item.text.lowercase(Locale.getDefault())
            // Exclude "auto accept" or "accepted" history labels
            !lower.contains("accepted") &&
            !lower.contains("auto accept") &&
            acceptKeywords.any { kw -> lower == kw || lower.startsWith(kw) || lower.contains("to accept") }
        }

        if (candidates.isEmpty()) return null
        return candidates.maxByOrNull { it.bounds.centerY() }
    }

    private fun extractFare(nodes: List<NodeItem>): Double? {
        // Priority 1: Explicit ₹ / Rs / INR symbol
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
        // 1. Try standard AccessibilityNodeInfo ACTION_CLICK on node or clickable parent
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

        // 2. Also dispatch physical tap gesture on center coordinates for custom UI buttons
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

    private fun incrementAcceptedCount(prefs: android.content.SharedPreferences) {
        val current = prefs.getString("flutter.total_accepted", "0")?.toIntOrNull() ?: 0
        prefs.edit().putString("flutter.total_accepted", (current + 1).toString()).apply()
    }

    private fun logOnce(prefs: android.content.SharedPreferences, message: String) {
        val now = System.currentTimeMillis()
        if (message == lastLogHash && now - lastLogTimestamp < 4000L) return
        lastLogHash = message
        lastLogTimestamp = now
        addLog(prefs, message)
    }

    private fun addLog(prefs: android.content.SharedPreferences, message: String) {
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
INNER_EOF

# 6. Flutter UI (lib/main.dart)
cat << 'INNER_EOF' > custom_files/lib/main.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AutoOrderApp());
}

class AutoOrderApp extends StatelessWidget {
  const AutoOrderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Auto Order Accept',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0B0F17),
        cardColor: const Color(0xFF151C28),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF2979FF),
          secondary: Color(0xFF00E676),
          surface: Color(0xFF151C28),
        ),
        useMaterial3: true,
      ),
      home: const DashboardScreen(),
    );
  }
}

class PlatformConfig {
  final String keyName;
  final String title;
  final String actionMode;
  final String defaultPkg;
  final Color accentColor;
  final IconData icon;

  bool enabled;
  bool minFareEnabled;
  String minFare;
  bool pickupEnabled;
  double maxPickupKm;
  bool dropRangeEnabled;
  double maxDropKm;
  bool dropLocEnabled;
  String dropLocations;
  String packageName;

  PlatformConfig({
    required this.keyName,
    required this.title,
    required this.actionMode,
    required this.defaultPkg,
    required this.accentColor,
    required this.icon,
    this.enabled = false,
    this.minFareEnabled = true,
    this.minFare = '50',
    this.pickupEnabled = true,
    this.maxPickupKm = 3.0,
    this.dropRangeEnabled = false,
    this.maxDropKm = 15.0,
    this.dropLocEnabled = false,
    this.dropLocations = '',
    String? packageName,
  }) : packageName = packageName ?? defaultPkg;
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with WidgetsBindingObserver {
  static const _channel = MethodChannel('com.autoaccept.ride_auto_accept/accessibility');

  bool _accessibilityEnabled = false;
  bool _batteryIgnored = true;
  int _selectedTab = 0;
  int _totalAccepted = 0;
  List<String> _logs = [];
  Timer? _pollTimer;

  late List<PlatformConfig> _platforms;
  final Map<String, TextEditingController> _fareControllers = {};
  final Map<String, TextEditingController> _locControllers = {};
  final Map<String, TextEditingController> _pkgControllers = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _platforms = [
      PlatformConfig(
        keyName: 'porter',
        title: 'Porter',
        actionMode: 'SWIPE ACCEPT',
        defaultPkg: 'com.theporter.android.driverapp',
        accentColor: const Color(0xFF2979FF),
        icon: Icons.local_shipping_rounded,
      ),
      PlatformConfig(
        keyName: 'rapido',
        title: 'Rapido',
        actionMode: 'TAP ACCEPT',
        defaultPkg: 'com.rapido.rider',
        accentColor: const Color(0xFFFFD600),
        icon: Icons.two_wheeler_rounded,
      ),
      PlatformConfig(
        keyName: 'ola',
        title: 'Ola',
        actionMode: 'TAP ACCEPT',
        defaultPkg: 'com.olacabs.oladriver',
        accentColor: const Color(0xFF76FF03),
        icon: Icons.directions_car_rounded,
      ),
      PlatformConfig(
        keyName: 'uber',
        title: 'Uber',
        actionMode: 'TAP ACCEPT',
        defaultPkg: 'com.ubercab.driver',
        accentColor: const Color(0xFF00E5FF),
        icon: Icons.local_taxi_rounded,
      ),
    ];

    for (final p in _platforms) {
      _fareControllers[p.keyName] = TextEditingController(text: p.minFare);
      _locControllers[p.keyName] = TextEditingController(text: p.dropLocations);
      _pkgControllers[p.keyName] = TextEditingController(text: p.packageName);
    }

    _loadAllSettings();
    _checkSystemPermissions();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _refreshLiveStats();
      _checkSystemPermissions();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    for (final c in _fareControllers.values) {
      c.dispose();
    }
    for (final c in _locControllers.values) {
      c.dispose();
    }
    for (final c in _pkgControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkSystemPermissions();
      _refreshLiveStats();
    }
  }

  Future<void> _checkSystemPermissions() async {
    try {
      final acc = await _channel.invokeMethod<bool>('isAccessibilityEnabled') ?? false;
      final bat = await _channel.invokeMethod<bool>('isBatteryOptimizationIgnored') ?? true;
      if (mounted) {
        setState(() {
          _accessibilityEnabled = acc;
          _batteryIgnored = bat;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadAllSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      for (final p in _platforms) {
        p.enabled = prefs.getBool('${p.keyName}_enabled') ?? false;
        p.minFareEnabled = prefs.getBool('${p.keyName}_min_fare_enabled') ?? true;
        p.minFare = prefs.getString('${p.keyName}_min_fare') ?? '50';
        p.pickupEnabled = prefs.getBool('${p.keyName}_pickup_enabled') ?? true;
        p.maxPickupKm = double.tryParse(prefs.getString('${p.keyName}_max_pickup') ?? '3.0') ?? 3.0;
        p.dropRangeEnabled = prefs.getBool('${p.keyName}_drop_range_enabled') ?? false;
        p.maxDropKm = double.tryParse(prefs.getString('${p.keyName}_max_drop') ?? '15.0') ?? 15.0;
        p.dropLocEnabled = prefs.getBool('${p.keyName}_drop_loc_enabled') ?? false;
        p.dropLocations = prefs.getString('${p.keyName}_drop_locations') ?? '';
        p.packageName = prefs.getString('${p.keyName}_pkg') ?? p.defaultPkg;

        // Enforce rule: if drop location is ON, minFare must be OFF
        if (p.dropLocEnabled && p.minFareEnabled) {
          p.minFareEnabled = false;
          prefs.setBool('${p.keyName}_min_fare_enabled', false);
        }

        _fareControllers[p.keyName]?.text = p.minFare;
        _locControllers[p.keyName]?.text = p.dropLocations;
        _pkgControllers[p.keyName]?.text = p.packageName;
      }
    });
    await _refreshLiveStats();
  }

  Future<void> _refreshLiveStats() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final accepted = int.tryParse(prefs.getString('total_accepted') ?? '0') ?? 0;
    final rawLogs = prefs.getString('activity_logs') ?? '[]';
    List<String> parsedLogs = [];
    try {
      parsedLogs = List<String>.from(jsonDecode(rawLogs));
    } catch (_) {}

    if (mounted) {
      setState(() {
        _totalAccepted = accepted;
        _logs = parsedLogs;
      });
    }
  }

  Future<void> _savePlatform(PlatformConfig p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('${p.keyName}_enabled', p.enabled);
    await prefs.setBool('${p.keyName}_min_fare_enabled', p.minFareEnabled);
    await prefs.setString('${p.keyName}_min_fare', p.minFare.trim().isEmpty ? '50' : p.minFare.trim());
    await prefs.setBool('${p.keyName}_pickup_enabled', p.pickupEnabled);
    await prefs.setString('${p.keyName}_max_pickup', p.maxPickupKm.toStringAsFixed(1));
    await prefs.setBool('${p.keyName}_drop_range_enabled', p.dropRangeEnabled);
    await prefs.setString('${p.keyName}_max_drop', p.maxDropKm.toStringAsFixed(1));
    await prefs.setBool('${p.keyName}_drop_loc_enabled', p.dropLocEnabled);
    await prefs.setString('${p.keyName}_drop_locations', p.dropLocations.trim());
    await prefs.setString('${p.keyName}_pkg', p.packageName.trim().isEmpty ? p.defaultPkg : p.packageName.trim());
  }

  Future<void> _clearLogs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('activity_logs', '[]');
    setState(() => _logs = []);
  }

  @override
  Widget build(BuildContext context) {
    final activePlatform = _platforms[_selectedTab];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0F17),
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF2979FF).withOpacity(0.18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.bolt_rounded, color: Color(0xFF2979FF), size: 22),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Auto Order Accept',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Porter • Rapido • Ola • Uber',
                  style: TextStyle(fontSize: 11, color: Colors.white60),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 14),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF00E676).withOpacity(0.15),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF00E676).withOpacity(0.4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle, color: Color(0xFF00E676), size: 15),
                const SizedBox(width: 5),
                Text(
                  '$_totalAccepted',
                  style: const TextStyle(
                    color: Color(0xFF00E676),
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          )
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
        children: [
          _buildServiceStatusBanner(),
          const SizedBox(height: 12),
          _buildQuickMasterStrip(),
          const SizedBox(height: 14),
          _buildPlatformSelectorTabs(),
          const SizedBox(height: 12),
          _buildPlatformConfigCard(activePlatform),
          const SizedBox(height: 14),
          _buildLiveLogsCard(),
        ],
      ),
    );
  }

  Widget _buildServiceStatusBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: _accessibilityEnabled
              ? [const Color(0xFF0E2A1E), const Color(0xFF13222E)]
              : [const Color(0xFF2D1216), const Color(0xFF1C1622)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _accessibilityEnabled
              ? const Color(0xFF00E676).withOpacity(0.5)
              : const Color(0xFFFF5252).withOpacity(0.6),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                _accessibilityEnabled ? Icons.verified_user_rounded : Icons.warning_amber_rounded,
                color: _accessibilityEnabled ? const Color(0xFF00E676) : const Color(0xFFFF5252),
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _accessibilityEnabled
                          ? 'Accessibility Service ACTIVE'
                          : 'Accessibility Service OFF Hai',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _accessibilityEnabled
                          ? 'Background me auto order scanning chalu hai'
                          : 'Auto accept chalane ke liye permission ON karein',
                      style: const TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              ElevatedButton(
                onPressed: () => _channel.invokeMethod('openAccessibilitySettings'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accessibilityEnabled ? Colors.white12 : const Color(0xFFFF5252),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: Text(_accessibilityEnabled ? 'Settings' : 'Enable'),
              ),
            ],
          ),
          if (!_batteryIgnored) ...[
            const Divider(height: 18, color: Colors.white12),
            Row(
              children: [
                const Icon(Icons.battery_alert_rounded, color: Colors.amber, size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Background kill rokne ke liye Battery Optimization OFF karein',
                    style: TextStyle(fontSize: 11.5, color: Colors.amberAccent),
                  ),
                ),
                TextButton(
                  onPressed: () => _channel.invokeMethod('requestIgnoreBatteryOptimization'),
                  child: const Text('Allow', style: TextStyle(color: Colors.amber)),
                ),
              ],
            ),
          ]
        ],
      ),
    );
  }

  Widget _buildQuickMasterStrip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF151C28),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: _platforms.map((p) {
          return GestureDetector(
            onTap: () {
              setState(() {
                p.enabled = !p.enabled;
                _selectedTab = _platforms.indexOf(p);
              });
              _savePlatform(p);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: p.enabled ? p.accentColor.withOpacity(0.18) : Colors.white.withOpacity(0.04),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: p.enabled ? p.accentColor : Colors.white12,
                  width: 1.2,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.enabled ? const Color(0xFF00E676) : Colors.grey,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    p.title,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: p.enabled ? Colors.white : Colors.white54,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildPlatformSelectorTabs() {
    return Row(
      children: List.generate(_platforms.length, (index) {
        final p = _platforms[index];
        final isSelected = _selectedTab == index;
        return Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _selectedTab = index),
            child: Container(
              margin: EdgeInsets.only(right: index < 3 ? 6 : 0),
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                color: isSelected ? p.accentColor : const Color(0xFF151C28),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected ? p.accentColor : Colors.white12,
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    p.icon,
                    size: 20,
                    color: isSelected ? Colors.black : p.accentColor,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    p.title,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? Colors.black : Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildPlatformConfigCard(PlatformConfig p) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF151C28),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.accentColor.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row with Master Toggle
          Row(
            children: [
              CircleAvatar(
                backgroundColor: p.accentColor.withOpacity(0.18),
                child: Icon(p.icon, color: p.accentColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${p.title} Auto Accept',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: p.accentColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        p.actionMode,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: p.accentColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: p.enabled,
                activeColor: const Color(0xFF00E676),
                onChanged: (val) {
                  setState(() => p.enabled = val);
                  _savePlatform(p);
                },
              ),
            ],
          ),

          const Divider(height: 24, color: Colors.white12),

          // 1. Minimum Fare Filter
          _buildFilterHeader(
            icon: Icons.currency_rupee_rounded,
            title: 'Minimum Fare Filter (₹)',
            subtitle: p.dropLocEnabled
                ? 'Drop Location ON hone se ye auto-OFF hai'
                : '₹${p.minFare} ya usse upar ka order accept hoga',
            value: p.minFareEnabled,
            accent: p.accentColor,
            onChanged: (val) {
              setState(() {
                p.minFareEnabled = val;
                if (val && p.dropLocEnabled) {
                  p.dropLocEnabled = false;
                }
              });
              _savePlatform(p);
            },
          ),
          if (p.minFareEnabled) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _fareControllers[p.keyName],
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      prefixText: '₹ ',
                      hintText: '50',
                      filled: true,
                      fillColor: const Color(0xFF0B0F17),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (val) {
                      p.minFare = val;
                      _savePlatform(p);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                ...['50', '80', '100', '150'].map((preset) => Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: ActionChip(
                        label: Text('₹$preset', style: const TextStyle(fontSize: 11.5)),
                        backgroundColor: p.minFare == preset
                            ? p.accentColor.withOpacity(0.25)
                            : const Color(0xFF0B0F17),
                        onPressed: () {
                          setState(() {
                            p.minFare = preset;
                            _fareControllers[p.keyName]?.text = preset;
                          });
                          _savePlatform(p);
                        },
                      ),
                    )),
              ],
            ),
          ],

          const Divider(height: 22, color: Colors.white10),

          // 2. Pickup Range Filter
          _buildFilterHeader(
            icon: Icons.my_location_rounded,
            title: 'Pickup Range (${p.maxPickupKm.toStringAsFixed(1)} km)',
            subtitle: 'Max ${p.maxPickupKm.toStringAsFixed(1)} km door tak ka pickup uthayega',
            value: p.pickupEnabled,
            accent: p.accentColor,
            onChanged: (val) {
              setState(() => p.pickupEnabled = val);
              _savePlatform(p);
            },
          ),
          if (p.pickupEnabled)
            Slider(
              value: p.maxPickupKm,
              min: 0.5,
              max: 10.0,
              divisions: 19,
              activeColor: p.accentColor,
              label: '${p.maxPickupKm.toStringAsFixed(1)} km',
              onChanged: (val) {
                setState(() => p.maxPickupKm = val);
                _savePlatform(p);
              },
            ),

          const Divider(height: 18, color: Colors.white10),

          // 3. Drop Range Filter
          _buildFilterHeader(
            icon: Icons.route_rounded,
            title: 'Drop Range (${p.maxDropKm.toStringAsFixed(1)} km)',
            subtitle: 'ON karne par max ${p.maxDropKm.toStringAsFixed(1)} km drop limit lagegi',
            value: p.dropRangeEnabled,
            accent: p.accentColor,
            onChanged: (val) {
              setState(() => p.dropRangeEnabled = val);
              _savePlatform(p);
            },
          ),
          if (p.dropRangeEnabled)
            Slider(
              value: p.maxDropKm,
              min: 1.0,
              max: 40.0,
              divisions: 39,
              activeColor: p.accentColor,
              label: '${p.maxDropKm.toStringAsFixed(1)} km',
              onChanged: (val) {
                setState(() => p.maxDropKm = val);
                _savePlatform(p);
              },
            ),

          const Divider(height: 18, color: Colors.white10),

          // 4. Drop Location Area Filter (Auto-disables Min Fare when ON)
          _buildFilterHeader(
            icon: Icons.location_on_rounded,
            title: 'Drop Location Area Filter',
            subtitle: 'ON karte hi Minimum Fare automatically OFF ho jayega',
            value: p.dropLocEnabled,
            accent: p.accentColor,
            onChanged: (val) {
              setState(() {
                p.dropLocEnabled = val;
                if (val) {
                  p.minFareEnabled = false;
                }
              });
              _savePlatform(p);
              if (val && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      '${p.title}: Drop Location ON -> Minimum Fare auto-OFF kar diya gaya',
                    ),
                    duration: const Duration(seconds: 2),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
          ),
          if (p.dropLocEnabled) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _locControllers[p.keyName],
              decoration: InputDecoration(
                hintText: 'Area likhein (e.g. Hoodi, Whitefield, KR Puram)',
                prefixIcon: const Icon(Icons.search, size: 19),
                filled: true,
                fillColor: const Color(0xFF0B0F17),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (val) {
                p.dropLocations = val;
                _savePlatform(p);
              },
            ),
          ],

          const SizedBox(height: 10),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text(
              'Advanced: Target App Package Name',
              style: TextStyle(fontSize: 12.5, color: Colors.white60),
            ),
            children: [
              TextField(
                controller: _pkgControllers[p.keyName],
                style: const TextStyle(fontSize: 12.5),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFF0B0F17),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (val) {
                  p.packageName = val;
                  _savePlatform(p);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterHeader({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required Color accent,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Icon(icon, size: 20, color: value ? accent : Colors.white38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: value ? Colors.white : Colors.white60,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 11.5, color: Colors.white54),
              ),
            ],
          ),
        ),
        Switch(
          value: value,
          activeColor: accent,
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _buildLiveLogsCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF151C28),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.terminal_rounded, size: 18, color: Color(0xFF00E676)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Live Order Activity Logs',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
              if (_logs.isNotEmpty)
                GestureDetector(
                  onTap: _clearLogs,
                  child: const Text(
                    'Clear',
                    style: TextStyle(fontSize: 12, color: Colors.redAccent),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 90, maxHeight: 190),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF0B0F17),
              borderRadius: BorderRadius.circular(10),
            ),
            child: _logs.isEmpty
                ? const Center(
                    child: Text(
                      'Abhi koi order detect nahi hua hai.\nAccessibility ON karke app open rakhein.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.white38),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: _logs.length,
                    itemBuilder: (_, idx) {
                      final line = _logs[idx];
                      final isAccepted = line.contains('ACCEPTED');
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          line,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontFamily: 'monospace',
                            color: isAccepted ? const Color(0xFF00E676) : Colors.white70,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
INNER_EOF

# 7. GitHub Actions Workflow (.github/workflows/build.yml)
cat << 'INNER_EOF' > .github/workflows/build.yml
name: Build Auto Order Accept APK

on:
  push:
    branches: [ main, master ]
  workflow_dispatch:

jobs:
  build-apk:
    runs-on: ubuntu-latest

    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Setup Java 17
        uses: actions/setup-java@v4
        with:
          distribution: 'temurin'
          java-version: '17'

      - name: Setup Flutter
        uses: subosito/flutter-action@v2
        with:
          channel: 'stable'
          cache: true

      - name: Generate Android Flutter skeleton
        run: |
          flutter create --org com.autoaccept --project-name ride_auto_accept --platforms=android .

      - name: Inject custom Dart, Kotlin, and Manifest files
        run: |
          cp custom_files/pubspec.yaml pubspec.yaml
          cp custom_files/lib/main.dart lib/main.dart
          cp custom_files/android/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
          mkdir -p android/app/src/main/res/xml
          cp custom_files/android/accessibility_service_config.xml android/app/src/main/res/xml/accessibility_service_config.xml
          mkdir -p android/app/src/main/kotlin/com/autoaccept/ride_auto_accept
          cp custom_files/android/MainActivity.kt android/app/src/main/kotlin/com/autoaccept/ride_auto_accept/MainActivity.kt
          cp custom_files/android/OrderAccessibilityService.kt android/app/src/main/kotlin/com/autoaccept/ride_auto_accept/OrderAccessibilityService.kt

          # Ensure minSdk is at least 24 for GestureDescription API
          if [ -f android/app/build.gradle.kts ]; then
            sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/g' android/app/build.gradle.kts
            sed -i 's/minSdk = 21/minSdk = 24/g' android/app/build.gradle.kts
          fi
          if [ -f android/app/build.gradle ]; then
            sed -i 's/minSdkVersion flutter.minSdkVersion/minSdkVersion 24/g' android/app/build.gradle
            sed -i 's/minSdkVersion 21/minSdkVersion 24/g' android/app/build.gradle
          fi

      - name: Get Flutter dependencies
        run: flutter pub get

      - name: Build Release APK
        run: flutter build apk --release

      - name: Upload APK Artifact
        uses: actions/upload-artifact@v4
        with:
          name: AutoOrderAccept-APK
          path: build/app/outputs/flutter-apk/app-release.apk
INNER_EOF

echo "Setup complete! Ab git add, commit aur push karein."
