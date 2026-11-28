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
            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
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
                    const SizedBox(height: 12),
                    const Row(
                      children: [
                        Icon(Icons.bolt_rounded, color: orangeAccent, size: 22),
                        SizedBox(width: 8),
                        Text(
                          'Quick Master Control',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: navyDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ..._platforms.map((p) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: bgCream,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            _buildPlatformGlyph(p, isSelected: false, size: 22),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14.5,
                                      color: navyDark,
                                    ),
                                  ),
                                  Text(
                                    p.modeLabel,
                                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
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
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Row(
        children: [
          _HeaderIconButton(
            icon: Icons.menu_rounded,
            onTap: _openQuickMasterSheet,
          ),
          const SizedBox(width: 9),
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: navyDark,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.moped_rounded,
              color: Color(0xFFFFC107),
              size: 21,
            ),
          ),
          const SizedBox(width: 9),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Auto Order Accept',
                  style: TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                    color: navyDark,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  'Porter • Rapido • Ola • Uber',
                  style: TextStyle(
                    fontSize: 11,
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
          const SizedBox(width: 7),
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

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
      child: Column(
        children: [
          _buildHeroBannerCard(),
          const SizedBox(height: 8),
          _buildAccessibilityNavyCard(),
          const SizedBox(height: 8),
          _buildPlatformTabsRow(),
          const SizedBox(height: 8),
          _buildStatsStripCard(activePlatform),
          const SizedBox(height: 8),
          _buildMainPlatformControlCard(activePlatform),
        ],
      ),
    );
  }

  Widget _buildHeroBannerCard() {
    return Container(
      height: 112,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFFFFFDF9), Color(0xFFFBE9D4)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEDE4D7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 155,
              child: CustomPaint(
                painter: _DeliveryBikerBannerPainter(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 8, 134, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  RichText(
                    text: const TextSpan(
                      style: TextStyle(
                        fontSize: 15.5,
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
                  const SizedBox(height: 6),
                  _buildBannerBullet('Auto Scan & Accept Orders'),
                  const SizedBox(height: 3),
                  _buildBannerBullet('Filter by Fare, Distance & Area'),
                  const SizedBox(height: 3),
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
        const Icon(Icons.check_circle_rounded, color: orangeAccent, size: 14),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: navyDark,
          borderRadius: BorderRadius.circular(15),
          boxShadow: [
            BoxShadow(
              color: navyDark.withOpacity(0.16),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.accessibility_new_rounded,
                color: navyDark,
                size: 24,
              ),
            ),
            Container(
              height: 30,
              width: 1,
              margin: const EdgeInsets.symmetric(horizontal: 10),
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
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    _accessibilityEnabled
                        ? 'Background me auto order scanning chalu hai'
                        : 'Service ON karne ke liye yahan tap karein',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
              decoration: BoxDecoration(
                color: _accessibilityEnabled ? greenActive : const Color(0xFFD9383A),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _accessibilityEnabled
                      ? const Color(0xFF81E07A)
                      : const Color(0xFFFF8A80),
                  width: 1.2,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _accessibilityEnabled ? Icons.check_circle : Icons.error_outline,
                    color: Colors.white,
                    size: 14,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _accessibilityEnabled ? 'ACTIVE' : 'ENABLE',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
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
              duration: const Duration(milliseconds: 180),
              margin: EdgeInsets.only(right: index < 3 ? 7 : 0),
              height: 56,
              decoration: BoxDecoration(
                color: isSelected ? navyDark : Colors.white,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: isSelected ? navyDark : const Color(0xFFE7E5DF),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: Stack(
                  children: [
                    if (p.enabled)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          width: 6.5,
                          height: 6.5,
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
                          _buildPlatformGlyph(p, isSelected: isSelected, size: 21),
                          const SizedBox(height: 3),
                          Text(
                            p.title,
                            style: TextStyle(
                              fontSize: 12,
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
                        left: 12,
                        right: 12,
                        child: Container(
                          height: 3,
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

  Widget _buildPlatformGlyph(PlatformConfig p, {required bool isSelected, double size = 22}) {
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
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE7E5DF)),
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
      height: 28,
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
        Icon(icon, color: iconColor, size: 19),
        const SizedBox(width: 4),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 9.5,
                  height: 1.1,
                  color: Color(0xFF6B7280),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 1.5),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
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
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE7E5DF)),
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
        child: Column(
          children: [
            // Navy Header Banner inside Card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: navyDark,
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: p.keyName == 'uber'
                          ? const Text(
                              'U',
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w900,
                                color: navyDark,
                              ),
                            )
                          : Icon(p.icon, color: navyDark, size: 22),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${p.title} Auto Accept',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(p.modeIcon, size: 13, color: navyDark),
                              const SizedBox(width: 4),
                              Text(
                                p.modeLabel,
                                style: const TextStyle(
                                  color: navyDark,
                                  fontSize: 10.5,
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

            // 1. Minimum Fare Filter (₹)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
              child: Column(
                children: [
                  Row(
                    children: [
                      _FilterSquareBadge(
                        bgColor: const Color(0xFFFDECD8),
                        child: const Text(
                          '₹',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: navyDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Minimum Fare Filter (₹)',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: navyDark,
                              ),
                            ),
                            Text(
                              p.dropLocEnabled
                                  ? 'Drop Location ON hone se auto-OFF hai'
                                  : '₹${p.minFare.isEmpty ? "50" : p.minFare} ya usse upar ka order accept hoga',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.8,
                                color: Color(0xFF4B5563),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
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
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 31,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 82,
                            child: TextField(
                              controller: _fareControllers[p.keyName],
                              keyboardType: TextInputType.number,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: navyDark,
                                fontSize: 12.5,
                              ),
                              decoration: InputDecoration(
                                prefixText: '₹ ',
                                prefixStyle: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: orangeAccent,
                                  fontSize: 12.5,
                                ),
                                filled: true,
                                fillColor: bgCream,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(color: Color(0xFFE2DFD7)),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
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
                          const SizedBox(width: 6),
                          Expanded(
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: ['50', '80', '100', '150'].map((amt) {
                                final active = p.minFare == amt;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 5),
                                  child: GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        p.minFare = amt;
                                        _fareControllers[p.keyName]?.text = amt;
                                      });
                                      _savePlatform(p);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 9),
                                      alignment: Alignment.center,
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
                                          fontSize: 11,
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
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const Divider(height: 1, color: Color(0xFFECEAE4)),

            // 2. Pickup Range (3.0 km)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      _FilterSquareBadge(
                        bgColor: const Color(0xFFE3F0FF),
                        child: const Icon(
                          Icons.my_location_rounded,
                          color: navyDark,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pickup Range (${p.maxPickupKm.toStringAsFixed(1)} km)',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: navyDark,
                              ),
                            ),
                            Text(
                              'Max ${p.maxPickupKm.toStringAsFixed(1)} km door tak ka pickup uthayega',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.8,
                                color: Color(0xFF4B5563),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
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
                    const SizedBox(height: 4),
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

            // 3. Drop Range (15.0 km)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
              child: Column(
                children: [
                  Row(
                    children: [
                      _FilterSquareBadge(
                        bgColor: const Color(0xFFEDE7F6),
                        child: const Icon(
                          Icons.route_rounded,
                          color: Color(0xFF5E35B1),
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Drop Range (${p.maxDropKm.toStringAsFixed(1)} km)',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: navyDark,
                              ),
                            ),
                            Text(
                              'ON karne par max ${p.maxDropKm.toStringAsFixed(1)} km drop limit lagegi',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.8,
                                color: Color(0xFF4B5563),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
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
                    const SizedBox(height: 4),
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

            // 4. Drop Location Area Filter
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 10, 10),
              child: Column(
                children: [
                  Row(
                    children: [
                      _FilterSquareBadge(
                        bgColor: const Color(0xFFE2F5E9),
                        child: const Icon(
                          Icons.pin_drop_rounded,
                          color: Color(0xFF2E7D32),
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Drop Location Area Filter',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: navyDark,
                              ),
                            ),
                            const Text(
                              'ON karte hi Minimum Fare automatically OFF ho jayega',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: Color(0xFF4B5563),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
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
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Color(0xFF6B7280),
                        size: 18,
                      ),
                    ],
                  ),
                  if (p.dropLocEnabled) ...[
                    const SizedBox(height: 7),
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: SizedBox(
                        height: 36,
                        child: TextField(
                          controller: _locControllers[p.keyName],
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: navyDark,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Area dalein (jaise: Hoodi, Whitefield, KR Puram)',
                            hintStyle: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
                            prefixIcon: const Icon(Icons.search_rounded, color: orangeAccent, size: 18),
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
                            p.dropLocations = val;
                            _savePlatform(p);
                          },
                        ),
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
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 4),
        child: SizedBox(
          height: 66,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildNavItem(0, Icons.home_rounded, 'Home'),
                  _buildNavItem(1, Icons.assignment_outlined, 'Orders'),
                  const SizedBox(width: 60),
                  _buildNavItem(2, Icons.bar_chart_rounded, 'Logs'),
                  _buildNavItem(3, Icons.person_outline_rounded, 'Profile'),
                ],
              ),
              Positioned(
                top: -15,
                child: GestureDetector(
                  onTap: _openQuickMasterSheet,
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: orangeAccent,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3.5),
                      boxShadow: [
                        BoxShadow(
                          color: orangeAccent.withOpacity(0.38),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.bolt_rounded,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int idx, IconData icon, String label) {
    final active = _bottomNavIdx == idx;
    if (active) {
      return GestureDetector(
        onTap: () => setState(() => _bottomNavIdx = idx),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
          decoration: BoxDecoration(
            color: navyDark,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: orangeAccent, size: 20),
              const SizedBox(height: 1.5),
              Text(
                label,
                style: const TextStyle(
                  color: orangeAccent,
                  fontSize: 10.5,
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: navyDark, size: 20),
            const SizedBox(height: 1.5),
            Text(
              label,
              style: const TextStyle(
                color: navyDark,
                fontSize: 10.5,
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
        width: 35,
        height: 35,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE7E5DF)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 5,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, color: const Color(0xFF162B49), size: 19),
            if (showBadgeDot)
              Positioned(
                top: 7,
                right: 8,
                child: Container(
                  width: 7,
                  height: 7,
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
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(9),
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
        duration: const Duration(milliseconds: 180),
        width: 48,
        height: 27,
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          color: value ? const Color(0xFFF47B1E) : const Color(0xFFCBD2D9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.16),
                  blurRadius: 3,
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
    const horizontalPad = 12.0;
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
        const pad = 12.0;
        final usable = width - pad * 2;
        final thumbX = pad + usable * ratio;
        const bubbleW = 54.0;
        final bubbleLeft = (thumbX - bubbleW / 2).clamp(0.0, width - bubbleW);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _updateFromLocalX(d.localPosition.dx, width),
          onHorizontalDragUpdate: (d) => _updateFromLocalX(d.localPosition.dx, width),
          child: Column(
            children: [
              SizedBox(
                height: 42,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: bubbleLeft,
                      top: 0,
                      child: Container(
                        width: bubbleW,
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF47B1E),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${value.toStringAsFixed(1)} km',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: pad,
                      right: pad,
                      top: 27,
                      child: Container(
                        height: 3.5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD5D9DF),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Positioned(
                      left: pad,
                      right: pad,
                      top: 26,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(
                          10,
                          (_) => Container(
                            width: 5,
                            height: 5,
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
                      top: 26.5,
                      child: Container(
                        height: 4.5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF47B1E),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Positioned(
                      left: thumbX - 9.5,
                      top: 19,
                      child: Container(
                        width: 19,
                        height: 19,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF47B1E),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.22),
                              blurRadius: 3,
                              offset: const Offset(0, 1.5),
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
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF162B49),
                    ),
                  ),
                  Text(
                    '${max.toStringAsFixed(1)} km',
                    style: const TextStyle(
                      fontSize: 10.5,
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

class _DeliveryBikerBannerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // 1. Soft City Skyline Silhouettes
    final buildingLight = Paint()..color = const Color(0xFFE9E4DA).withOpacity(0.85);
    final buildingMid = Paint()..color = const Color(0xFFDFD9CD).withOpacity(0.75);

    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(10, 34, 22, size.height - 34),
        topLeft: const Radius.circular(3),
        topRight: const Radius.circular(3),
      ),
      buildingLight,
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(36, 14, 28, size.height - 14),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      ),
      buildingMid,
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(70, 28, 24, size.height - 28),
        topLeft: const Radius.circular(3),
        topRight: const Radius.circular(3),
      ),
      buildingLight,
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(102, 16, 36, size.height - 16),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      ),
      buildingMid,
    );

    // 2. Floating Red Location Pin
    final pinShadow = Paint()..color = Colors.black.withOpacity(0.10);
    canvas.drawOval(const Rect.fromLTWH(19, 54, 16, 5), pinShadow);

    final pinPaint = Paint()..color = const Color(0xFFE53935);
    canvas.drawCircle(const Offset(27, 36), 8.5, pinPaint);
    final pinTip = Path()
      ..moveTo(19.5, 39)
      ..lineTo(27, 52)
      ..lineTo(34.5, 39)
      ..close();
    canvas.drawPath(pinTip, pinPaint);
    canvas.drawCircle(const Offset(27, 36), 3.4, Paint()..color = Colors.white);

    // 3. Scooter Front Apron, Headlight & Handlebar
    final scooterOrange = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFF9838), Color(0xFFF47B1E), Color(0xFFD9620B)],
      ).createShader(Rect.fromLTWH(38, 62, 95, size.height - 62));

    // Scooter front curved shield + footboard
    final scooterBody = Path()
      ..moveTo(41, size.height)
      ..quadraticBezierTo(39, 76, 53, 68)
      ..lineTo(66, 68)
      ..quadraticBezierTo(65, 88, 86, 90)
      ..lineTo(132, 93)
      ..lineTo(132, size.height)
      ..close();
    canvas.drawPath(scooterBody, scooterOrange);

    // Scooter front accent stripe
    final stripePaint = Paint()
      ..color = const Color(0xFFFFD54F)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final stripePath = Path()
      ..moveTo(46, size.height - 2)
      ..quadraticBezierTo(45, 81, 55, 73);
    canvas.drawPath(stripePath, stripePaint);

    // Headlight on scooter nose
    canvas.drawOval(
      const Rect.fromLTWH(41, 72, 6, 10),
      Paint()..color = const Color(0xFFFFF9C4),
    );

    // Side Mirror & Handlebar
    final darkMetal = Paint()
      ..color = const Color(0xFF162B49)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(56, 67), const Offset(52, 54), darkMetal);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(45, 51, 11, 6), const Radius.circular(3)),
      Paint()..color = const Color(0xFF1E3557),
    );
    // Handlebar grip
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(51, 64, 16, 6.5), const Radius.circular(3.5)),
      Paint()..color = const Color(0xFF162B49),
    );

    // 4. Rider Legs & Navy Jacket
    final pantsPaint = Paint()..color = const Color(0xFF162B49);
    final pantsPath = Path()
      ..moveTo(74, 74)
      ..lineTo(96, 74)
      ..lineTo(92, 96)
      ..lineTo(67, 96)
      ..close();
    canvas.drawPath(pantsPath, pantsPaint);

    final jacketPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF284773), Color(0xFF162B49)],
      ).createShader(const Rect.fromLTWH(68, 40, 36, 42));

    final jacketPath = Path()
      ..moveTo(74, 42)
      ..quadraticBezierTo(94, 41, 98, 76)
      ..lineTo(69, 77)
      ..quadraticBezierTo(68, 56, 74, 42)
      ..close();
    canvas.drawPath(jacketPath, jacketPaint);

    // Rider Arm reaching Handlebar
    final sleevePaint = Paint()
      ..color = const Color(0xFF2B4C7A)
      ..strokeWidth = 9.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(81, 50), const Offset(59, 66), sleevePaint);

    // Hand/Glove on handlebar
    canvas.drawCircle(const Offset(58, 66), 4.2, Paint()..color = const Color(0xFF162B49));

    // 5. Rider Head & Yellow Helmet with Visor
    // Neck
    canvas.drawRect(const Rect.fromLTWH(78, 36, 8, 8), Paint()..color = const Color(0xFFE5B08A));

    // Face profile facing left
    canvas.drawCircle(const Offset(80, 29), 11.5, Paint()..color = const Color(0xFFF4C29F));
    // Nose bump
    final nosePath = Path()
      ..moveTo(69, 28)
      ..lineTo(66.5, 31)
      ..lineTo(69.5, 32.5)
      ..close();
    canvas.drawPath(nosePath, Paint()..color = const Color(0xFFF4C29F));

    // Yellow Helmet Dome
    final helmetPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFD54F), Color(0xFFFFB300), Color(0xFFFB8C00)],
      ).createShader(const Rect.fromLTWH(68, 13, 28, 26));

    final helmetDome = Path()
      ..moveTo(69, 25)
      ..cubicTo(69, 13, 94, 13, 94, 27)
      ..cubicTo(94, 34, 89, 38, 82, 37)
      ..lineTo(82, 27)
      ..close();
    canvas.drawPath(helmetDome, helmetPaint);

    // Dark Tinted Visor
    final visorPath = Path()
      ..moveTo(68, 24)
      ..quadraticBezierTo(75, 22, 81, 25)
      ..lineTo(79, 30)
      ..quadraticBezierTo(72, 29, 67.5, 27)
      ..close();
    canvas.drawPath(visorPath, Paint()..color = const Color(0xFF1E293B));

    // Helmet chin strap
    canvas.drawLine(
      const Offset(81, 32),
      const Offset(78, 39),
      Paint()
        ..color = const Color(0xFF162B49)
        ..strokeWidth = 2,
    );

    // 6. Orange Delivery Backpack with White Location Pin Badge
    // Backpack shoulder strap
    canvas.drawLine(
      const Offset(96, 46),
      const Offset(84, 58),
      Paint()
        ..color = const Color(0xFF102038)
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );

    // Main bag body
    final bagPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFF922E), Color(0xFFF47B1E), Color(0xFFD86008)],
      ).createShader(const Rect.fromLTWH(96, 38, 38, 46));

    final bagRRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(96, 38, 38, 46),
      const Radius.circular(8),
    );
    canvas.drawRRect(bagRRect, bagPaint);

    // Top flap seam line on delivery bag
    canvas.drawLine(
      const Offset(97, 48),
      const Offset(133, 48),
      Paint()
        ..color = const Color(0xFFC85404)
        ..strokeWidth = 1.6,
    );

    // White circular badge on bag
    canvas.drawCircle(const Offset(115, 63), 9, Paint()..color = Colors.white);
    // Orange pin inside white badge
    canvas.drawCircle(const Offset(115, 61.5), 3.6, Paint()..color = const Color(0xFFF47B1E));
    final bagPinTip = Path()
      ..moveTo(111.8, 63)
      ..lineTo(115, 68.5)
      ..lineTo(118.2, 63)
      ..close();
    canvas.drawPath(bagPinTip, Paint()..color = const Color(0xFFF47B1E));
    canvas.drawCircle(const Offset(115, 61.5), 1.4, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
