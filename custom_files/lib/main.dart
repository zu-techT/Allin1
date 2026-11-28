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
