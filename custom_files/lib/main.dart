import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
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

class OrderCategoryOption {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color badgeBg;
  final Color iconColor;
  bool enabled;

  OrderCategoryOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.badgeBg,
    required this.iconColor,
    this.enabled = true,
  });
}

class PlatformConfig {
  final String keyName;
  final String title;
  final String modeLabel;
  final IconData modeIcon;
  final String defaultPkg;
  final Color iconColor;
  final IconData icon;
  final bool usesDropLocation;
  final List<OrderCategoryOption> categories;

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
    this.usesDropLocation = false,
    this.categories = const [],
    this.enabled = false,
    this.minFareEnabled = true,
    this.minFare = '50',
    this.pickupEnabled = false,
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

  static const String _deliveryRiderSvg = '''
<svg viewBox="0 0 190 135" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="bagGrad" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#FF9838"/>
      <stop offset="100%" stop-color="#E8640C"/>
    </linearGradient>
    <linearGradient id="scootGrad" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#FF8C2E"/>
      <stop offset="100%" stop-color="#D95B08"/>
    </linearGradient>
    <linearGradient id="helmGrad" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#FFD54F"/>
      <stop offset="100%" stop-color="#F59E0B"/>
    </linearGradient>
  </defs>

  <rect x="14" y="34" width="22" height="90" rx="2" fill="#E8E1D5" opacity="0.7"/>
  <rect x="42" y="16" width="28" height="108" rx="2" fill="#E2D9C8" opacity="0.75"/>
  <rect x="76" y="38" width="22" height="86" rx="2" fill="#E8E1D5" opacity="0.7"/>
  <rect x="104" y="20" width="32" height="104" rx="2" fill="#DFD5C3" opacity="0.75"/>
  <rect x="142" y="32" width="26" height="92" rx="2" fill="#E8E1D5" opacity="0.7"/>

  <ellipse cx="102" cy="123" rx="68" ry="6" fill="#D5C8B4" opacity="0.7"/>

  <path d="M36 28 C28.5 28 23 33.5 23 40.5 C23 49.5 36 61 36 61 C36 61 49 49.5 49 40.5 C49 33.5 43.5 28 36 28 Z" fill="#E53935"/>
  <circle cx="36" cy="40.5" r="5" fill="#FFFFFF"/>

  <circle cx="136" cy="108" r="14" fill="#1E293B"/>
  <circle cx="136" cy="108" r="7" fill="#94A3B8"/>
  <circle cx="136" cy="108" r="3" fill="#1E293B"/>

  <circle cx="62" cy="108" r="14" fill="#1E293B"/>
  <circle cx="62" cy="108" r="7" fill="#94A3B8"/>
  <circle cx="62" cy="108" r="3" fill="#1E293B"/>
  <path d="M68 78 L60 108 L66 108 L75 80 Z" fill="#334155"/>

  <path d="M62 82 C62 68 72 62 82 64 L84 96 L112 96 L118 82 L152 84 C156 84 158 92 152 102 L72 104 C64 104 60 94 62 82 Z" fill="url(#scootGrad)"/>
  <ellipse cx="63" cy="72" rx="4" ry="6" fill="#FFF9C4" stroke="#1E293B" stroke-width="1.5"/>
  <rect x="68" y="58" width="16" height="6" rx="3" fill="#1E293B"/>
  <line x1="76" y1="58" x2="73" y2="48" stroke="#1E293B" stroke-width="2.2" stroke-linecap="round"/>
  <ellipse cx="72" cy="47" rx="5.5" ry="3.2" fill="#1E293B"/>

  <path d="M96 76 L86 96 L98 98 L108 78 Z" fill="#1E3A5F"/>
  <rect x="82" y="95" width="16" height="6" rx="3" fill="#0F172A"/>

  <path d="M88 44 C98 42 110 48 112 76 L88 78 C86 64 85 52 88 44 Z" fill="#162B49"/>
  <path d="M96 50 L76 61" stroke="#223E66" stroke-width="8" stroke-linecap="round"/>
  <circle cx="75" cy="61" r="4" fill="#F1C29B"/>

  <circle cx="94" cy="31" r="10.5" fill="#F1C29B"/>
  <path d="M83 31 C83 20 92 16 101 18 C108 20 110 29 106 36 L95 36 L92 31 Z" fill="url(#helmGrad)"/>
  <path d="M83 27 L93 27 L91 33 L83 32 Z" fill="#1E293B"/>

  <rect x="110" y="38" width="38" height="44" rx="7" fill="url(#bagGrad)" stroke="#C25106" stroke-width="1.2"/>
  <rect x="110" y="46" width="38" height="4" fill="#FFB74D" opacity="0.6"/>
  <path d="M129 54 C124.5 54 121 57.5 121 61.5 C121 67 129 74 129 74 C129 74 137 67 137 61.5 C137 57.5 133.5 54 129 54 Z" fill="#FFFFFF"/>
  <circle cx="129" cy="61.5" r="3" fill="#F47B1E"/>
</svg>
''';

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
        usesDropLocation: true,
      ),
      PlatformConfig(
        keyName: 'rapido',
        title: 'Rapido',
        modeLabel: 'Tap Accept Mode',
        modeIcon: Icons.touch_app_rounded,
        defaultPkg: 'com.rapido.rider',
        iconColor: const Color(0xFFF47B1E),
        icon: Icons.two_wheeler_rounded,
        categories: [
          OrderCategoryOption(
            title: 'Bike / Direct Bike',
            subtitle: 'Sirf Bike Taxi aur Direct Bike rides accept hongi',
            icon: Icons.two_wheeler_rounded,
            badgeBg: const Color(0xFFFFF3E0),
            iconColor: const Color(0xFFE65100),
          ),
          OrderCategoryOption(
            title: 'Parcel',
            subtitle: 'Sirf Rapido Parcel pickup/drop orders accept honge',
            icon: Icons.inventory_2_rounded,
            badgeBg: const Color(0xFFE3F2FD),
            iconColor: const Color(0xFF1565C0),
          ),
          OrderCategoryOption(
            title: 'Delivery',
            subtitle: 'Sirf Food, Grocery aur Store delivery orders accept honge',
            icon: Icons.shopping_bag_rounded,
            badgeBg: const Color(0xFFE8F5E9),
            iconColor: const Color(0xFF2E7D32),
          ),
        ],
      ),
      PlatformConfig(
        keyName: 'ola',
        title: 'Ola',
        modeLabel: 'Tap Accept Mode',
        modeIcon: Icons.touch_app_rounded,
        defaultPkg: 'com.olacabs.oladriver',
        iconColor: const Color(0xFF4CAF50),
        icon: Icons.directions_car_rounded,
        categories: [
          OrderCategoryOption(
            title: 'Bike / Auto',
            subtitle: 'Ola Bike Taxi aur Ola Auto bookings accept hongi',
            icon: Icons.electric_rickshaw_rounded,
            badgeBg: const Color(0xFFE8F5E9),
            iconColor: const Color(0xFF2E7D32),
          ),
          OrderCategoryOption(
            title: 'Mini / Prime Cab',
            subtitle: 'Ola Mini, Prime Sedan, SUV aur Outstation rides',
            icon: Icons.directions_car_rounded,
            badgeBg: const Color(0xFFE3F2FD),
            iconColor: const Color(0xFF1565C0),
          ),
          OrderCategoryOption(
            title: 'Ola Parcel',
            subtitle: 'Sirf Ola Parcel package delivery orders accept honge',
            icon: Icons.local_shipping_rounded,
            badgeBg: const Color(0xFFFFF3E0),
            iconColor: const Color(0xFFE65100),
          ),
        ],
      ),
      PlatformConfig(
        keyName: 'uber',
        title: 'Uber',
        modeLabel: 'Tap Accept Mode',
        modeIcon: Icons.touch_app_rounded,
        defaultPkg: 'com.ubercab.driver',
        iconColor: const Color(0xFF111827),
        icon: Icons.local_taxi_rounded,
        categories: [
          OrderCategoryOption(
            title: 'Uber Moto / Auto',
            subtitle: 'Uber Moto bike aur Uber Auto trips accept hongi',
            icon: Icons.two_wheeler_rounded,
            badgeBg: const Color(0xFFECEFF1),
            iconColor: const Color(0xFF111827),
          ),
          OrderCategoryOption(
            title: 'Uber Go / Premier',
            subtitle: 'UberGo, Premier, XL aur Intercity cab trips',
            icon: Icons.local_taxi_rounded,
            badgeBg: const Color(0xFFE3F2FD),
            iconColor: const Color(0xFF1565C0),
          ),
          OrderCategoryOption(
            title: 'Uber Courier / Package',
            subtitle: 'Uber Connect / Courier parcel delivery trips',
            icon: Icons.inventory_2_rounded,
            badgeBg: const Color(0xFFFFF3E0),
            iconColor: const Color(0xFFE65100),
          ),
        ],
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
        p.pickupEnabled = prefs.getBool('${p.keyName}_pickup_enabled') ?? false;
        p.maxPickupKm = double.tryParse(prefs.getString('${p.keyName}_max_pickup') ?? '3.0') ?? 3.0;
        p.dropRangeEnabled = prefs.getBool('${p.keyName}_drop_range_enabled') ?? false;
        p.maxDropKm = double.tryParse(prefs.getString('${p.keyName}_max_drop') ?? '15.0') ?? 15.0;
        p.dropLocEnabled = prefs.getBool('${p.keyName}_drop_loc_enabled') ?? false;
        p.dropLocations = prefs.getString('${p.keyName}_drop_locations') ?? '';
        p.packageName = prefs.getString('${p.keyName}_pkg') ?? p.defaultPkg;

        for (int i = 0; i < p.categories.length; i++) {
          p.categories[i].enabled = prefs.getBool('${p.keyName}_cat_$i') ?? true;
        }

        if (p.usesDropLocation && p.dropLocEnabled && p.minFareEnabled) {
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

    for (int i = 0; i < p.categories.length; i++) {
      await prefs.setBool('${p.keyName}_cat_$i', p.categories[i].enabled);
    }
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
        final bottomPad = MediaQuery.of(ctx).padding.bottom;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomPad),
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
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: bgCream,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          _buildPlatformGlyph(p, isSelected: false, size: 23),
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
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: navyDark,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.moped_rounded,
              color: Color(0xFFFFC107),
              size: 22,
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

    return ListView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 20),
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
              right: 2,
              top: 0,
              bottom: 0,
              width: 158,
              child: SvgPicture.string(
                _deliveryRiderSvg,
                fit: BoxFit.contain,
                alignment: Alignment.bottomRight,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 9, 136, 9),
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
                  _buildBannerBullet('Filter by Fare, Distance & Type'),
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
          borderRadius: BorderRadius.circular(16),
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
                        ? 'Background auto scanning active'
                        : 'ON karne ke liye yahan tap karein',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10.8,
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
                          _buildPlatformGlyph(p, isSelected: isSelected, size: 20),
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

  Widget _buildPlatformGlyph(PlatformConfig p, {required bool isSelected, double size = 20}) {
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
    final activeCats = p.categories.where((c) => c.enabled).toList();
    final fourthLabel = p.usesDropLocation ? 'Drop\nRange' : 'Active\nTypes';
    final fourthValue = p.usesDropLocation
        ? '${p.maxDropKm.toStringAsFixed(1)} km'
        : (activeCats.length == 1
            ? activeCats.first.title.split('/').first.trim()
            : '${activeCats.length}/${p.categories.length} ON');

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE7E5DF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.025),
            blurRadius: 6,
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
              icon: p.usesDropLocation ? Icons.route_rounded : Icons.category_rounded,
              iconColor: orangeAccent,
              label: fourthLabel,
              value: fourthValue,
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
        Icon(icon, color: iconColor, size: 18),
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
              const SizedBox(height: 1),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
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
            color: Colors.black.withOpacity(0.035),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          children: [
            // Top Navy Banner inside Card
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
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(p.modeIcon, size: 12.5, color: navyDark),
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
                              (p.usesDropLocation && p.dropLocEnabled)
                                  ? 'Drop Location ON hone se auto-OFF hai'
                                  : '₹${p.minFare.isEmpty ? "50" : p.minFare} ya usse upar ka order accept hoga',
                              style: const TextStyle(
                                fontSize: 10.8,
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
                            if (val && p.usesDropLocation && p.dropLocEnabled) {
                              p.dropLocEnabled = false;
                            }
                          });
                          _savePlatform(p);
                        },
                      ),
                    ],
                  ),
                  if (p.minFareEnabled) ...[
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        SizedBox(
                          width: 82,
                          height: 32,
                          child: TextField(
                            controller: _fareControllers[p.keyName],
                            keyboardType: TextInputType.number,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: navyDark,
                              fontSize: 13,
                            ),
                            decoration: InputDecoration(
                              prefixText: '₹ ',
                              prefixStyle: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: orangeAccent,
                                fontSize: 13,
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
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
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
                                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: active ? orangeAccent : bgCream,
                                        borderRadius: BorderRadius.circular(7),
                                        border: Border.all(
                                          color: active ? orangeAccent : const Color(0xFFE2DFD7),
                                        ),
                                      ),
                                      child: Text(
                                        '₹$amt',
                                        style: TextStyle(
                                          fontSize: 11.5,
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

            // 2. Pickup Range
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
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
                              style: const TextStyle(
                                fontSize: 10.8,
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
                    const SizedBox(height: 6),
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

            // 3. Drop Range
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
                              style: const TextStyle(
                                fontSize: 10.8,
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
                    const SizedBox(height: 6),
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

            // 4. Porter -> Drop Location Area Filter | Rapido/Ola/Uber -> 3 Order Type Toggles
            if (p.usesDropLocation) ...[
              const Divider(height: 1, color: Color(0xFFECEAE4)),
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
                                style: TextStyle(
                                  fontSize: 10.5,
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
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: Color(0xFF6B7280),
                          size: 19,
                        ),
                      ],
                    ),
                    if (p.dropLocEnabled) ...[
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: SizedBox(
                          height: 38,
                          child: TextField(
                            controller: _locControllers[p.keyName],
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: navyDark,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Area dalein (jaise: Hoodi, Whitefield)',
                              hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade500),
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
            ] else ...[
              // Render the 3 Order / Ride Type Toggles (e.g., Bike/Direct Bike, Parcel, Delivery)
              for (int i = 0; i < p.categories.length; i++) ...[
                const Divider(height: 1, color: Color(0xFFECEAE4)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
                  child: Row(
                    children: [
                      _FilterSquareBadge(
                        bgColor: p.categories[i].badgeBg,
                        child: Icon(
                          p.categories[i].icon,
                          color: p.categories[i].iconColor,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.categories[i].title,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: navyDark,
                              ),
                            ),
                            Text(
                              p.categories[i].subtitle,
                              style: const TextStyle(
                                fontSize: 10.6,
                                color: Color(0xFF4B5563),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _CustomPillSwitch(
                        value: p.categories[i].enabled,
                        onChanged: (val) {
                          setState(() => p.categories[i].enabled = val);
                          _savePlatform(p);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildOrdersTab() {
    final acceptedLogs = _logs.where((e) => e.contains('ACCEPTED')).toList();
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: navyDark,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: orangeAccent, size: 34),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total Auto-Accepted Orders',
                      style: TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                    Text(
                      '$_totalAccepted Orders',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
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
        const SizedBox(height: 12),
        if (acceptedLogs.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              children: [
                Icon(Icons.inbox_rounded, size: 40, color: Colors.grey),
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
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE7E5DF)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.verified_rounded, color: greenActive, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item,
                        style: const TextStyle(
                          fontSize: 12,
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
      padding: const EdgeInsets.all(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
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
                      fontSize: 15.5,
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
                          margin: const EdgeInsets.only(bottom: 7),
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
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE7E5DF)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Service & Background Permissions',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: navyDark,
                ),
              ),
              const SizedBox(height: 10),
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
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE7E5DF)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Target Driver App Package Names',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: navyDark,
                ),
              ),
              const SizedBox(height: 10),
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
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      height: 66 + bottomInset,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.07),
            blurRadius: 14,
            offset: const Offset(0, -3),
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
              const SizedBox(width: 58),
              _buildNavItem(2, Icons.bar_chart_rounded, 'Logs'),
              _buildNavItem(3, Icons.person_outline_rounded, 'Profile'),
            ],
          ),
          Positioned(
            top: -15,
            child: GestureDetector(
              onTap: _openQuickMasterSheet,
              child: Container(
                width: 56,
                height: 56,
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
                  size: 30,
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
        const bubbleW = 54.0;
        final bubbleLeft = (thumbX - bubbleW / 2).clamp(0.0, width - bubbleW);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _updateFromLocalX(d.localPosition.dx, width),
          onHorizontalDragUpdate: (d) => _updateFromLocalX(d.localPosition.dx, width),
          child: Column(
            children: [
              SizedBox(
                height: 46,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: bubbleLeft,
                      top: 0,
                      child: Container(
                        width: bubbleW,
                        padding: const EdgeInsets.symmetric(vertical: 2.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF47B1E),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${value.toStringAsFixed(1)} km',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: pad,
                      right: pad,
                      top: 30,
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
                      top: 29.2,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(
                          10,
                          (_) => Container(
                            width: 5.5,
                            height: 5.5,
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
                      top: 29.5,
                      child: Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF47B1E),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Positioned(
                      left: thumbX - 10,
                      top: 22,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF47B1E),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.2),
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
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF162B49),
                    ),
                  ),
                  Text(
                    '${max.toStringAsFixed(1)} km',
                    style: const TextStyle(
                      fontSize: 11,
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
