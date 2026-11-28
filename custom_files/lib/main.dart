import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const AutoOrderApp());
}

class AutoOrderApp extends StatelessWidget {
  const AutoOrderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Auto Order Accept',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF6F5F0),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF162B49),
          primary: const Color(0xFF162B49),
          secondary: const Color(0xFFF47B1E),
          surface: Colors.white,
        ),
      ),
      home: const MainShellScreen(),
    );
  }
}

class PlatformConfig {
  final String keyName;
  final String title;
  final String modeLabel;
  final IconData modeIcon;
  final String defaultPkg;
  final Color iconColor;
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
    required this.modeLabel,
    required this.modeIcon,
    required this.defaultPkg,
    required this.iconColor,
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

class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> with WidgetsBindingObserver {
  static const _channel = MethodChannel('com.autoaccept.ride_auto_accept/accessibility');

  static const Color navyDark = Color(0xFF162B49);
  static const Color orangeAccent = Color(0xFFF47B1E);
  static const Color bgCream = Color(0xFFF6F5F0);
  static const Color greenActive = Color(0xFF3FA438);

  bool _accessibilityEnabled = false;
  bool _batteryIgnored = true;
  int _selectedPlatformIdx = 0;
  int _bottomNavIdx = 0;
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
        modeLabel: 'Swipe Accept Mode',
        modeIcon: Icons.swipe_right_rounded,
        defaultPkg: 'com.theporter.android.driverapp',
        iconColor: const Color(0xFF2979FF),
        icon: Icons.local_shipping_rounded,
      ),
      PlatformConfig(
        keyName: 'rapido',
        title: 'Rapido',
        modeLabel: 'Tap Accept Mode',
        modeIcon: Icons.touch_app_rounded,
        defaultPkg: 'com.rapido.rider',
        iconColor: const Color(0xFFF47B1E),
        icon: Icons.two_wheeler_rounded,
      ),
      PlatformConfig(
        keyName: 'ola',
        title: 'Ola',
        modeLabel: 'Tap Accept Mode',
        modeIcon: Icons.touch_app_rounded,
        defaultPkg: 'com.olacabs.oladriver',
        iconColor: const Color(0xFF4CAF50),
        icon: Icons.directions_car_rounded,
      ),
      PlatformConfig(
        keyName: 'uber',
        title: 'Uber',
        modeLabel: 'Tap Accept Mode',
        modeIcon: Icons.touch_app_rounded,
        defaultPkg: 'com.ubercab.driver',
        iconColor: const Color(0xFF111827),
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

  Future<void> _resetOrderCount() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('total_accepted', '0');
    setState(() => _totalAccepted = 0);
  }

  void _openQuickMasterSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Row(
                    children: [
                      Icon(Icons.bolt_rounded, color: orangeAccent, size: 24),
                      SizedBox(width: 8),
                      Text(
                        'Quick Master Control',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: navyDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ..._platforms.map((p) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: bgCream,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          _buildPlatformGlyph(p, isSelected: false, size: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: navyDark,
                                  ),
                                ),
                                Text(
                                  p.modeLabel,
                                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                                ),
                              ],
                            ),
                          ),
                          _CustomPillSwitch(
                            value: p.enabled,
                            onChanged: (val) {
                              setState(() => p.enabled = val);
                              setModalState(() {});
                              _savePlatform(p);
                            },
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgCream,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildTopHeader(),
            Expanded(
              child: IndexedStack(
                index: _bottomNavIdx,
                children: [
                  _buildHomeTab(),
                  _buildOrdersTab(),
                  _buildLogsTab(),
                  _buildProfileTab(),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNavBar(),
    );
  }

  Widget _buildTopHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Row(
        children: [
          _HeaderIconButton(
            icon: Icons.menu_rounded,
            onTap: _openQuickMasterSheet,
          ),
          const SizedBox(width: 10),
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: navyDark,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.moped_rounded,
              color: Color(0xFFFFC107),
              size: 24,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Auto Order Accept',
                  style: TextStyle(
                    fontSize: 18.5,
                    fontWeight: FontWeight.w800,
                    color: navyDark,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  'Porter • Rapido • Ola • Uber',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF5E6D82),
                  ),
                ),
              ],
            ),
          ),
          _HeaderIconButton(
            icon: Icons.notifications_rounded,
            showBadgeDot: true,
            onTap: () => setState(() => _bottomNavIdx = 2),
          ),
          const SizedBox(width: 8),
          _HeaderIconButton(
            icon: Icons.settings_rounded,
            onTap: () => setState(() => _bottomNavIdx = 3),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeTab() {
    final activePlatform = _platforms[_selectedPlatformIdx];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 26),
      children: [
        _buildHeroBannerCard(),
        const SizedBox(height: 12),
        _buildAccessibilityNavyCard(),
        const SizedBox(height: 12),
        _buildPlatformTabsRow(),
        const SizedBox(height: 12),
        _buildStatsStripCard(activePlatform),
        const SizedBox(height: 12),
        _buildMainPlatformControlCard(activePlatform),
      ],
    );
  }

  Widget _buildHeroBannerCard() {
    return Container(
      height: 134,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFFFFFDF9), Color(0xFFFBE9D4)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEDE4D7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 155,
              child: CustomPaint(
                painter: _RiderBannerPainter(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 132, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  RichText(
                    text: const TextSpan(
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                      ),
                      children: [
                        TextSpan(
                          text: 'Smart Order ',
                          style: TextStyle(color: navyDark),
                        ),
                        TextSpan(
                          text: 'Automation',
                          style: TextStyle(color: orangeAccent),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildBannerBullet('Auto Scan & Accept Orders'),
                  const SizedBox(height: 4),
                  _buildBannerBullet('Filter by Fare, Distance & Area'),
                  const SizedBox(height: 4),
                  _buildBannerBullet('Runs in Background (24×7)'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBannerBullet(String text) {
    return Row(
      children: [
        const Icon(Icons.check_circle_rounded, color: orangeAccent, size: 15.5),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF263548),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAccessibilityNavyCard() {
    return GestureDetector(
      onTap: () => _channel.invokeMethod('openAccessibilitySettings'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: navyDark,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: navyDark.withOpacity(0.18),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.accessibility_new_rounded,
                color: navyDark,
                size: 28,
              ),
            ),
            Container(
              height: 36,
              width: 1,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              color: Colors.white24,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Accessibility Service',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _accessibilityEnabled
                        ? 'Background me auto order scanning chalu hai'
                        : 'Service ON karne ke liye yahan tap karein',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11.2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: _accessibilityEnabled ? greenActive : const Color(0xFFD9383A),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: _accessibilityEnabled
                      ? const Color(0xFF81E07A)
                      : const Color(0xFFFF8A80),
                  width: 1.3,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _accessibilityEnabled ? Icons.check_circle : Icons.error_outline,
                    color: Colors.white,
                    size: 16,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _accessibilityEnabled ? 'ACTIVE' : 'ENABLE',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlatformTabsRow() {
    return Row(
      children: List.generate(_platforms.length, (index) {
        final p = _platforms[index];
        final isSelected = _selectedPlatformIdx == index;

        return Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _selectedPlatformIdx = index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: EdgeInsets.only(right: index < 3 ? 8 : 0),
              height: 68,
              decoration: BoxDecoration(
                color: isSelected ? navyDark : Colors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: isSelected ? navyDark : const Color(0xFFE7E5DF),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Stack(
                  children: [
                    if (p.enabled)
                      Positioned(
                        top: 7,
                        right: 7,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: Color(0xFF00E676),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _buildPlatformGlyph(p, isSelected: isSelected, size: 24),
                          const SizedBox(height: 5),
                          Text(
                            p.title,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: isSelected ? Colors.white : navyDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isSelected)
                      Positioned(
                        bottom: 0,
                        left: 14,
                        right: 14,
                        child: Container(
                          height: 3.5,
                          decoration: const BoxDecoration(
                            color: orangeAccent,
                            borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildPlatformGlyph(PlatformConfig p, {required bool isSelected, double size = 24}) {
    if (p.keyName == 'uber') {
      return Text(
        'U',
        style: TextStyle(
          fontSize: size,
          height: 1.0,
          fontWeight: FontWeight.w900,
          color: isSelected ? Colors.white : const Color(0xFF111827),
        ),
      );
    }
    return Icon(
      p.icon,
      size: size,
      color: isSelected ? Colors.white : p.iconColor,
    );
  }

  Widget _buildStatsStripCard(PlatformConfig p) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE7E5DF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildStatItem(
              icon: Icons.assignment_turned_in_rounded,
              iconColor: const Color(0xFF3B82F6),
              label: 'Today\nOrders',
              value: '$_totalAccepted',
            ),
          ),
          _verticalThinDivider(),
          Expanded(
            child: _buildStatItem(
              icon: Icons.monetization_on_rounded,
              iconColor: orangeAccent,
              label: 'Min Fare',
              value: '₹${p.minFare.isEmpty ? "50" : p.minFare}',
            ),
          ),
          _verticalThinDivider(),
          Expanded(
            child: _buildStatItem(
              icon: Icons.location_on_rounded,
              iconColor: const Color(0xFF3B82F6),
              label: 'Pickup\nRange',
              value: '${p.maxPickupKm.toStringAsFixed(1)} km',
            ),
          ),
          _verticalThinDivider(),
          Expanded(
            child: _buildStatItem(
              icon: Icons.route_rounded,
              iconColor: orangeAccent,
              label: 'Drop\nRange',
              value: '${p.maxDropKm.toStringAsFixed(1)} km',
            ),
          ),
        ],
      ),
    );
  }

  Widget _verticalThinDivider() {
    return Container(
      height: 34,
      width: 1,
      color: const Color(0xFFECEAE4),
    );
  }

  Widget _buildStatItem({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: iconColor, size: 21),
        const SizedBox(width: 5),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  height: 1.15,
                  color: Color(0xFF6B7280),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: navyDark,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMainPlatformControlCard(PlatformConfig p) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE7E5DF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          children: [
            // Top Navy Header inside Card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              color: navyDark,
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: p.keyName == 'uber'
                          ? const Text(
                              'U',
                              style: TextStyle(
                                fontSize: 25,
                                fontWeight: FontWeight.w900,
                                color: navyDark,
                              ),
                            )
                          : Icon(p.icon, color: navyDark, size: 26),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${p.title} Auto Accept',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(p.modeIcon, size: 14, color: navyDark),
                              const SizedBox(width: 5),
                              Text(
                                p.modeLabel,
                                style: const TextStyle(
                                  color: navyDark,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  _CustomPillSwitch(
                    value: p.enabled,
                    onChanged: (val) {
                      setState(() => p.enabled = val);
                      _savePlatform(p);
                    },
                  ),
                ],
              ),
            ),

            // Filter 1: Minimum Fare Filter (₹)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      _FilterSquareBadge(
                        bgColor: const Color(0xFFFDECD8),
                        child: const Text(
                          '₹',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: navyDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Minimum Fare Filter (₹)',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: navyDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              p.dropLocEnabled
                                  ? 'Drop Location ON hone se auto-OFF hai'
                                  : '₹${p.minFare.isEmpty ? "50" : p.minFare} ya usse upar ka order accept hoga',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF4B5563),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _CustomPillSwitch(
                        value: p.minFareEnabled,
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
                    ],
                  ),
                  if (p.minFareEnabled) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        SizedBox(
                          width: 96,
                          height: 38,
                          child: TextField(
                            controller: _fareControllers[p.keyName],
                            keyboardType: TextInputType.number,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: navyDark,
                              fontSize: 14,
                            ),
                            decoration: InputDecoration(
                              prefixText: '₹ ',
                              prefixStyle: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: orangeAccent,
                              ),
                              filled: true,
                              fillColor: bgCream,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: Color(0xFFE2DFD7)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: Color(0xFFE2DFD7)),
                              ),
                            ),
                            onChanged: (val) {
                              p.minFare = val;
                              _savePlatform(p);
                              setState(() {});
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: ['50', '80', '100', '150'].map((amt) {
                                final active = p.minFare == amt;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        p.minFare = amt;
                                        _fareControllers[p.keyName]?.text = amt;
                                      });
                                      _savePlatform(p);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: active ? orangeAccent : bgCream,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: active ? orangeAccent : const Color(0xFFE2DFD7),
                                        ),
                                      ),
                                      child: Text(
                                        '₹$amt',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: active ? Colors.white : navyDark,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const Divider(height: 1, color: Color(0xFFECEAE4)),

            // Filter 2: Pickup Range (3.0 km)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      _FilterSquareBadge(
                        bgColor: const Color(0xFFE3F0FF),
                        child: const Icon(
                          Icons.my_location_rounded,
                          color: navyDark,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pickup Range (${p.maxPickupKm.toStringAsFixed(1)} km)',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: navyDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Max ${p.maxPickupKm.toStringAsFixed(1)} km door tak ka pickup uthayega',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF4B5563),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _CustomPillSwitch(
                        value: p.pickupEnabled,
                        onChanged: (val) {
                          setState(() => p.pickupEnabled = val);
                          _savePlatform(p);
                        },
                      ),
                    ],
                  ),
                  if (p.pickupEnabled) ...[
                    const SizedBox(height: 8),
                    _RangeSliderWithBubble(
                      value: p.maxPickupKm,
                      min: 0.5,
                      max: 10.0,
                      step: 0.5,
                      onChanged: (val) {
                        setState(() => p.maxPickupKm = val);
                        _savePlatform(p);
                      },
                    ),
                  ],
                ],
              ),
            ),

            const Divider(height: 1, color: Color(0xFFECEAE4)),

            // Filter 3: Drop Range (15.0 km)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      _FilterSquareBadge(
                        bgColor: const Color(0xFFEDE7F6),
                        child: const Icon(
                          Icons.route_rounded,
                          color: Color(0xFF5E35B1),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Drop Range (${p.maxDropKm.toStringAsFixed(1)} km)',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: navyDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'ON karne par max ${p.maxDropKm.toStringAsFixed(1)} km drop limit lagegi',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF4B5563),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _CustomPillSwitch(
                        value: p.dropRangeEnabled,
                        onChanged: (val) {
                          setState(() => p.dropRangeEnabled = val);
                          _savePlatform(p);
                        },
                      ),
                    ],
                  ),
                  if (p.dropRangeEnabled) ...[
                    const SizedBox(height: 8),
                    _RangeSliderWithBubble(
                      value: p.maxDropKm,
                      min: 1.0,
                      max: 40.0,
                      step: 1.0,
                      onChanged: (val) {
                        setState(() => p.maxDropKm = val);
                        _savePlatform(p);
                      },
                    ),
                  ],
                ],
              ),
            ),

            const Divider(height: 1, color: Color(0xFFECEAE4)),

            // Filter 4: Drop Location Area Filter
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
              child: Column(
                children: [
                  Row(
                    children: [
                      _FilterSquareBadge(
                        bgColor: const Color(0xFFE2F5E9),
                        child: const Icon(
                          Icons.pin_drop_rounded,
                          color: Color(0xFF2E7D32),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Drop Location Area Filter',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: navyDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'ON karte hi Minimum Fare automatically OFF ho jayega',
                              style: TextStyle(
                                fontSize: 11.2,
                                color: Color(0xFF4B5563),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _CustomPillSwitch(
                        value: p.dropLocEnabled,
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
                                backgroundColor: navyDark,
                                content: Text(
                                  '${p.title}: Drop Location ON -> Minimum Fare auto-OFF ho gaya',
                                ),
                                duration: const Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Color(0xFF6B7280),
                        size: 20,
                      ),
                    ],
                  ),
                  if (p.dropLocEnabled) ...[
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: TextField(
                        controller: _locControllers[p.keyName],
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: navyDark,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Area dalein (jaise: Hoodi, Whitefield, KR Puram)',
                          hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade500),
                          prefixIcon: const Icon(Icons.search_rounded, color: orangeAccent, size: 20),
                          filled: true,
                          fillColor: bgCream,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFFE2DFD7)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFFE2DFD7)),
                          ),
                        ),
                        onChanged: (val) {
                          p.dropLocations = val;
                          _savePlatform(p);
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrdersTab() {
    final acceptedLogs = _logs.where((e) => e.contains('ACCEPTED')).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: navyDark,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: orangeAccent, size: 36),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total Auto-Accepted Orders',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    Text(
                      '$_totalAccepted Orders',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              if (_totalAccepted > 0)
                TextButton(
                  onPressed: _resetOrderCount,
                  child: const Text('Reset', style: TextStyle(color: orangeAccent)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (acceptedLogs.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              children: [
                Icon(Icons.inbox_rounded, size: 42, color: Colors.grey),
                SizedBox(height: 8),
                Text(
                  'Abhi tak koi order accept nahi hua hai',
                  style: TextStyle(color: navyDark, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          )
        else
          ...acceptedLogs.map((item) => Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE7E5DF)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.verified_rounded, color: greenActive, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: navyDark,
                        ),
                      ),
                    ),
                  ],
                ),
              )),
      ],
    );
  }

  Widget _buildLogsTab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE7E5DF)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.bar_chart_rounded, color: orangeAccent),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Live Scanner Activity Logs',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: navyDark,
                    ),
                  ),
                ),
                if (_logs.isNotEmpty)
                  TextButton(
                    onPressed: _clearLogs,
                    child: const Text('Clear', style: TextStyle(color: Colors.red)),
                  ),
              ],
            ),
            const Divider(),
            Expanded(
              child: _logs.isEmpty
                  ? const Center(
                      child: Text(
                        'Koi activity log nahi hai.\nAccessibility service ON karke driver app kholein.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _logs.length,
                      itemBuilder: (_, idx) {
                        final entry = _logs[idx];
                        final accepted = entry.contains('ACCEPTED');
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: accepted
                                ? const Color(0xFFE8F5E9)
                                : const Color(0xFFF6F5F0),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            entry,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: accepted ? const Color(0xFF1B5E20) : navyDark,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE7E5DF)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Service & Background Permissions',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: navyDark,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE3F0FF),
                  child: Icon(Icons.accessibility_new_rounded, color: navyDark),
                ),
                title: const Text('Accessibility Permission', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(_accessibilityEnabled ? 'Active & Running' : 'Tap to Enable'),
                trailing: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: navyDark, foregroundColor: Colors.white),
                  onPressed: () => _channel.invokeMethod('openAccessibilitySettings'),
                  child: const Text('Open'),
                ),
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFFDECD8),
                  child: Icon(Icons.battery_saver_rounded, color: orangeAccent),
                ),
                title: const Text('24×7 Background Battery', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(_batteryIgnored ? 'Unrestricted Allowed' : 'Allow background run'),
                trailing: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: orangeAccent, foregroundColor: Colors.white),
                  onPressed: () => _channel.invokeMethod('requestIgnoreBatteryOptimization'),
                  child: const Text('Allow'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE7E5DF)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Target Driver App Package Names',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: navyDark,
                ),
              ),
              const SizedBox(height: 12),
              ..._platforms.map((p) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(
                      controller: _pkgControllers[p.keyName],
                      style: const TextStyle(fontSize: 13, color: navyDark),
                      decoration: InputDecoration(
                        labelText: '${p.title} Package',
                        filled: true,
                        fillColor: bgCream,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onChanged: (val) {
                        p.packageName = val;
                        _savePlatform(p);
                      },
                    ),
                  )),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBottomNavBar() {
    return Container(
      height: 76,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavItem(0, Icons.home_rounded, 'Home'),
              _buildNavItem(1, Icons.assignment_outlined, 'Orders'),
              const SizedBox(width: 64),
              _buildNavItem(2, Icons.bar_chart_rounded, 'Logs'),
              _buildNavItem(3, Icons.person_outline_rounded, 'Profile'),
            ],
          ),
          Positioned(
            top: -14,
            child: GestureDetector(
              onTap: _openQuickMasterSheet,
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: orangeAccent,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3.5),
                  boxShadow: [
                    BoxShadow(
                      color: orangeAccent.withOpacity(0.38),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.bolt_rounded,
                  color: Colors.white,
                  size: 34,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem(int idx, IconData icon, String label) {
    final active = _bottomNavIdx == idx;
    if (active) {
      return GestureDetector(
        onTap: () => setState(() => _bottomNavIdx = idx),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: navyDark,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: orangeAccent, size: 22),
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(
                  color: orangeAccent,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return GestureDetector(
      onTap: () => setState(() => _bottomNavIdx = idx),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: navyDark, size: 22),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                color: navyDark,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool showBadgeDot;

  const _HeaderIconButton({
    required this.icon,
    required this.onTap,
    this.showBadgeDot = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: const Color(0xFFE7E5DF)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, color: const Color(0xFF162B49), size: 20),
            if (showBadgeDot)
              Positioned(
                top: 8,
                right: 9,
                child: Container(
                  width: 7.5,
                  height: 7.5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE53935),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FilterSquareBadge extends StatelessWidget {
  final Color bgColor;
  final Widget child;

  const _FilterSquareBadge({required this.bgColor, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(child: child),
    );
  }
}

class _CustomPillSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _CustomPillSwitch({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 52,
        height: 30,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: value ? const Color(0xFFF47B1E) : const Color(0xFFCBD2D9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.16),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RangeSliderWithBubble extends StatelessWidget {
  final double value;
  final double min;
  final double max;
  final double step;
  final ValueChanged<double> onChanged;

  const _RangeSliderWithBubble({
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.onChanged,
  });

  void _updateFromLocalX(double dx, double width) {
    const horizontalPad = 14.0;
    final usable = (width - horizontalPad * 2).clamp(1.0, double.infinity);
    final ratio = ((dx - horizontalPad) / usable).clamp(0.0, 1.0);
    final raw = min + ratio * (max - min);
    final snapped = ((raw / step).round() * step).clamp(min, max);
    onChanged(double.parse(snapped.toStringAsFixed(1)));
  }

  @override
  Widget build(BuildContext context) {
    final ratio = ((value - min) / (max - min)).clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const pad = 14.0;
        final usable = width - pad * 2;
        final thumbX = pad + usable * ratio;
        const bubbleW = 58.0;
        final bubbleLeft = (thumbX - bubbleW / 2).clamp(0.0, width - bubbleW);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _updateFromLocalX(d.localPosition.dx, width),
          onHorizontalDragUpdate: (d) => _updateFromLocalX(d.localPosition.dx, width),
          child: Column(
            children: [
              SizedBox(
                height: 52,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: bubbleLeft,
                      top: 0,
                      child: Container(
                        width: bubbleW,
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF47B1E),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${value.toStringAsFixed(1)} km',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: pad,
                      right: pad,
                      top: 34,
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD5D9DF),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Positioned(
                      left: pad,
                      right: pad,
                      top: 33,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(
                          10,
                          (_) => Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: Color(0xFFBFC5CE),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: pad,
                      width: (thumbX - pad).clamp(0.0, usable),
                      top: 33.5,
                      child: Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF47B1E),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Positioned(
                      left: thumbX - 11,
                      top: 25,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF47B1E),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.22),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${min.toStringAsFixed(1)} km',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF162B49),
                    ),
                  ),
                  Text(
                    '${max.toStringAsFixed(1)} km',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF162B49),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RiderBannerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cityPaint = Paint()..color = const Color(0xFFEAE4D9).withOpacity(0.8);

    // City skyline silhouettes
    canvas.drawRect(Rect.fromLTWH(16, 36, 22, size.height - 36), cityPaint);
    canvas.drawRect(Rect.fromLTWH(42, 16, 28, size.height - 16), cityPaint);
    canvas.drawRect(Rect.fromLTWH(76, 42, 20, size.height - 42), cityPaint);
    canvas.drawRect(Rect.fromLTWH(102, 22, 32, size.height - 22), cityPaint);

    // Red map pin floating
    final pinPaint = Paint()..color = const Color(0xFFE53935);
    canvas.drawCircle(const Offset(34, 48), 9.5, pinPaint);
    final pinTip = Path()
      ..moveTo(25.5, 51)
      ..lineTo(34, 65)
      ..lineTo(42.5, 51)
      ..close();
    canvas.drawPath(pinTip, pinPaint);
    canvas.drawCircle(const Offset(34, 48), 3.8, Paint()..color = Colors.white);

    final scooterOrange = Paint()..color = const Color(0xFFF47B1E);
    final darkNavy = Paint()..color = const Color(0xFF283D58);
    final yellowHelmet = Paint()..color = const Color(0xFFFFB300);

    // Scooter front & lower body
    final scooterPath = Path()
      ..moveTo(42, size.height)
      ..quadraticBezierTo(48, 86, 68, 88)
      ..lineTo(132, 96)
      ..lineTo(132, size.height)
      ..close();
    canvas.drawPath(scooterPath, scooterOrange);

    // Handlebar mirror & grip
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(45, 73, 22, 8), const Radius.circular(4)),
      darkNavy,
    );

    // Rider torso jacket
    final jacketPath = Path()
      ..moveTo(73, 52)
      ..quadraticBezierTo(96, 52, 102, 90)
      ..lineTo(66, 94)
      ..close();
    canvas.drawPath(jacketPath, darkNavy);

    // Arm reaching handlebar
    final armPaint = Paint()
      ..color = const Color(0xFF334C6C)
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(80, 62), const Offset(55, 78), armPaint);

    // Rider head & yellow helmet
    canvas.drawCircle(const Offset(80, 38), 13, Paint()..color = const Color(0xFFF3C6A5));
    final helmetPath = Path()
      ..addArc(Rect.fromCircle(center: const Offset(81, 36), radius: 15), 2.7, 3.7);
    canvas.drawPath(helmetPath, yellowHelmet);

    // Orange delivery bag
    final bagRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(98, 46, 38, 46),
      const Radius.circular(8),
    );
    canvas.drawRRect(bagRect, scooterOrange);

    // White pin icon on delivery bag
    canvas.drawCircle(const Offset(117, 66), 7, Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(117, 66), 3, scooterOrange);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
