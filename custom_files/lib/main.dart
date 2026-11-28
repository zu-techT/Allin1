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

class VehicleCategoryInfo {
  final String id;
  final String label;
  final String shortLabel;
  final String platformsNote;
  final IconData icon;
  final List<String> supportedApps;

  const VehicleCategoryInfo({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.platformsNote,
    required this.icon,
    required this.supportedApps,
  });
}

class SubFilterOption {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color badgeBg;
  final Color iconColor;
  bool enabled;

  SubFilterOption({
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
  final String availableVehiclesSummary;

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
  List<SubFilterOption> subFilters;

  PlatformConfig({
    required this.keyName,
    required this.title,
    required this.modeLabel,
    required this.modeIcon,
    required this.defaultPkg,
    required this.iconColor,
    required this.icon,
    required this.availableVehiclesSummary,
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
    this.subFilters = const [],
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

  static const List<VehicleCategoryInfo> allVehicleCategories = [
    VehicleCategoryInfo(
      id: '2w',
      label: '2 Wheeler (Bike / Scooter)',
      shortLabel: '2 Wheeler',
      platformsNote: 'Porter • Rapido • Ola • Uber',
      icon: Icons.two_wheeler_rounded,
      supportedApps: ['porter', 'rapido', 'ola', 'uber'],
    ),
    VehicleCategoryInfo(
      id: '3w',
      label: '3 Wheeler (Auto / Ape / Cargo 3W)',
      shortLabel: '3 Wheeler',
      platformsNote: 'Porter • Rapido • Ola • Uber',
      icon: Icons.electric_rickshaw_rounded,
      supportedApps: ['porter', 'rapido', 'ola', 'uber'],
    ),
    VehicleCategoryInfo(
      id: 'cab_mini',
      label: 'Mini / Sedan Cab (Go / Mini / Prime)',
      shortLabel: 'Mini/Sedan Cab',
      platformsNote: 'Rapido • Ola • Uber',
      icon: Icons.directions_car_rounded,
      supportedApps: ['rapido', 'ola', 'uber'],
    ),
    VehicleCategoryInfo(
      id: 'cab_suv',
      label: 'SUV / XL Cab (6-7 Seater)',
      shortLabel: 'SUV / XL Cab',
      platformsNote: 'Rapido • Ola • Uber',
      icon: Icons.airport_shuttle_rounded,
      supportedApps: ['rapido', 'ola', 'uber'],
    ),
    VehicleCategoryInfo(
      id: 'truck_mini',
      label: 'Mini Truck / Pickup (Tata Ace / 8ft / Eeco)',
      shortLabel: 'Mini Truck / 8ft',
      platformsNote: 'Porter Commercial',
      icon: Icons.local_shipping_rounded,
      supportedApps: ['porter'],
    ),
    VehicleCategoryInfo(
      id: 'truck_heavy',
      label: 'Heavy Truck (14ft / Canter)',
      shortLabel: 'Heavy Truck 14ft',
      platformsNote: 'Porter Heavy Commercial',
      icon: Icons.fire_truck_rounded,
      supportedApps: ['porter'],
    ),
  ];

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

  Set<String> _selectedAppKeys = {'porter', 'rapido', 'ola', 'uber'};
  String _selectedVehicleId = '2w';

  late List<PlatformConfig> _allPlatforms;
  final Map<String, TextEditingController> _fareControllers = {};
  final Map<String, TextEditingController> _locControllers = {};
  final Map<String, TextEditingController> _pkgControllers = {};

  List<PlatformConfig> get _visiblePlatforms {
    final filtered = _allPlatforms.where((p) => _selectedAppKeys.contains(p.keyName)).toList();
    return filtered.isEmpty ? _allPlatforms : filtered;
  }

  VehicleCategoryInfo get _currentVehicleInfo {
    return allVehicleCategories.firstWhere(
      (v) => v.id == _selectedVehicleId,
      orElse: () => allVehicleCategories.first,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _allPlatforms = [
      PlatformConfig(
        keyName: 'porter',
        title: 'Porter',
        modeLabel: 'Swipe Accept Mode',
        modeIcon: Icons.swipe_right_rounded,
        defaultPkg: 'com.theporter.android.driverapp',
        iconColor: const Color(0xFF2979FF),
        icon: Icons.local_shipping_rounded,
        availableVehiclesSummary: '2W • 3W • Tata Ace • 8ft • 14ft Truck',
      ),
      PlatformConfig(
        keyName: 'rapido',
        title: 'Rapido',
        modeLabel: 'Tap Accept Mode',
        modeIcon: Icons.touch_app_rounded,
        defaultPkg: 'com.rapido.rider',
        iconColor: const Color(0xFFF47B1E),
        icon: Icons.two_wheeler_rounded,
        availableVehiclesSummary: 'Bike • Parcel • Delivery • Auto • Cab',
      ),
      PlatformConfig(
        keyName: 'ola',
        title: 'Ola',
        modeLabel: 'Tap Accept Mode',
        modeIcon: Icons.touch_app_rounded,
        defaultPkg: 'com.olacabs.oladriver',
        iconColor: const Color(0xFF4CAF50),
        icon: Icons.directions_car_rounded,
        availableVehiclesSummary: 'Bike • Auto • Mini • Prime Sedan/SUV',
      ),
      PlatformConfig(
        keyName: 'uber',
        title: 'Uber',
        modeLabel: 'Tap Accept Mode',
        modeIcon: Icons.touch_app_rounded,
        defaultPkg: 'com.ubercab.driver',
        iconColor: const Color(0xFF111827),
        icon: Icons.local_taxi_rounded,
        availableVehiclesSummary: 'Moto • Auto • Uber Go • Premier • XL',
      ),
    ];

    for (final p in _allPlatforms) {
      _fareControllers[p.keyName] = TextEditingController(text: p.minFare);
      _locControllers[p.keyName] = TextEditingController(text: p.dropLocations);
      _pkgControllers[p.keyName] = TextEditingController(text: p.packageName);
    }

    _initializeApp();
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

  Future<void> _initializeApp() async {
    await _loadAllSettings();
    final prefs = await SharedPreferences.getInstance();
    final onboardingDone = prefs.getBool('onboarding_done') ?? false;
    if (!onboardingDone && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showOnboardingSetupPopup(isFirstTime: true);
      });
    }
  }

  List<SubFilterOption> _buildSubFiltersFor(String appKey, String vehicleId) {
    switch (appKey) {
      case 'porter':
        if (vehicleId == '2w') {
          return [
            SubFilterOption(
              title: '2W Express Delivery',
              subtitle: '2-Wheeler local parcel & box orders accept honge',
              icon: Icons.two_wheeler_rounded,
              badgeBg: const Color(0xFFE3F2FD),
              iconColor: const Color(0xFF1565C0),
            ),
            SubFilterOption(
              title: '2W Courier / Document',
              subtitle: 'Document aur small courier trips accept honge',
              icon: Icons.mark_email_unread_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
          ];
        } else {
          final vName = allVehicleCategories
              .firstWhere((v) => v.id == vehicleId, orElse: () => allVehicleCategories[4])
              .shortLabel;
          return [
            SubFilterOption(
              title: '$vName Standard Load',
              subtitle: '$vName commercial booking orders accept honge',
              icon: Icons.local_shipping_rounded,
              badgeBg: const Color(0xFFE3F2FD),
              iconColor: const Color(0xFF1565C0),
            ),
            SubFilterOption(
              title: 'Helper / Loading Orders',
              subtitle: 'Driver + Helper loading/unloading wale orders bhi lein',
              icon: Icons.people_alt_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
          ];
        }

      case 'rapido':
        if (vehicleId == '2w') {
          return [
            SubFilterOption(
              title: 'Bike / Direct Bike',
              subtitle: 'Sirf passenger Bike Taxi aur Direct Bike rides uthayega',
              icon: Icons.two_wheeler_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
            SubFilterOption(
              title: 'Parcel',
              subtitle: 'Sirf Rapido Parcel pickup/drop orders uthayega',
              icon: Icons.inventory_2_rounded,
              badgeBg: const Color(0xFFE3F2FD),
              iconColor: const Color(0xFF1565C0),
            ),
            SubFilterOption(
              title: 'Delivery',
              subtitle: 'Sirf Food, Grocery aur Store delivery orders uthayega',
              icon: Icons.shopping_bag_rounded,
              badgeBg: const Color(0xFFE8F5E9),
              iconColor: const Color(0xFF2E7D32),
            ),
          ];
        } else if (vehicleId == '3w') {
          return [
            SubFilterOption(
              title: 'Rapido Auto Ride',
              subtitle: 'Passenger Auto bookings accept honge',
              icon: Icons.electric_rickshaw_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
            SubFilterOption(
              title: 'Auto Parcel / Goods',
              subtitle: 'Auto parcel aur luggage bookings accept honge',
              icon: Icons.inventory_2_rounded,
              badgeBg: const Color(0xFFE3F2FD),
              iconColor: const Color(0xFF1565C0),
            ),
          ];
        } else {
          return [
            SubFilterOption(
              title: 'Rapido Cab Economy',
              subtitle: 'Non-AC aur Mini cab bookings accept honge',
              icon: Icons.directions_car_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
            SubFilterOption(
              title: 'Cab AC / Sedan / XL',
              subtitle: 'AC Sedan aur 6-seater cab rides accept honge',
              icon: Icons.local_taxi_rounded,
              badgeBg: const Color(0xFFE3F2FD),
              iconColor: const Color(0xFF1565C0),
            ),
          ];
        }

      case 'ola':
        if (vehicleId == '2w') {
          return [
            SubFilterOption(
              title: 'Ola Bike Ride',
              subtitle: 'Ola Bike passenger rides accept honge',
              icon: Icons.two_wheeler_rounded,
              badgeBg: const Color(0xFFE8F5E9),
              iconColor: const Color(0xFF2E7D32),
            ),
            SubFilterOption(
              title: 'Ola Parcel',
              subtitle: 'Ola Parcel package delivery orders accept honge',
              icon: Icons.inventory_2_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
          ];
        } else if (vehicleId == '3w') {
          return [
            SubFilterOption(
              title: 'Ola Auto',
              subtitle: 'Ola Auto 3-wheeler rides accept honge',
              icon: Icons.electric_rickshaw_rounded,
              badgeBg: const Color(0xFFE8F5E9),
              iconColor: const Color(0xFF2E7D32),
            ),
          ];
        } else if (vehicleId == 'cab_mini') {
          return [
            SubFilterOption(
              title: 'Ola Mini / Micro',
              subtitle: 'Hatchback Mini aur Micro rides accept honge',
              icon: Icons.directions_car_rounded,
              badgeBg: const Color(0xFFE8F5E9),
              iconColor: const Color(0xFF2E7D32),
            ),
            SubFilterOption(
              title: 'Prime Sedan / Plus',
              subtitle: 'Prime Sedan aur Prime Plus bookings accept honge',
              icon: Icons.local_taxi_rounded,
              badgeBg: const Color(0xFFE3F2FD),
              iconColor: const Color(0xFF1565C0),
            ),
          ];
        } else {
          return [
            SubFilterOption(
              title: 'Prime SUV / XL',
              subtitle: '6-7 Seater SUV bookings accept honge',
              icon: Icons.airport_shuttle_rounded,
              badgeBg: const Color(0xFFE8F5E9),
              iconColor: const Color(0xFF2E7D32),
            ),
            SubFilterOption(
              title: 'Outstation / Rentals',
              subtitle: 'Hourly rentals aur outstation trips accept honge',
              icon: Icons.map_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
          ];
        }

      case 'uber':
        if (vehicleId == '2w') {
          return [
            SubFilterOption(
              title: 'Uber Moto',
              subtitle: 'Uber Moto bike passenger trips accept honge',
              icon: Icons.two_wheeler_rounded,
              badgeBg: const Color(0xFFECEFF1),
              iconColor: const Color(0xFF111827),
            ),
            SubFilterOption(
              title: 'Uber Courier / Package',
              subtitle: 'Uber Connect parcel delivery orders accept honge',
              icon: Icons.inventory_2_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
          ];
        } else if (vehicleId == '3w') {
          return [
            SubFilterOption(
              title: 'Uber Auto',
              subtitle: 'Uber Auto 3-wheeler trips accept honge',
              icon: Icons.electric_rickshaw_rounded,
              badgeBg: const Color(0xFFECEFF1),
              iconColor: const Color(0xFF111827),
            ),
            SubFilterOption(
              title: 'Auto Courier',
              subtitle: 'Auto parcel delivery trips accept honge',
              icon: Icons.inventory_2_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
          ];
        } else if (vehicleId == 'cab_mini') {
          return [
            SubFilterOption(
              title: 'Uber Go / Go Sedan',
              subtitle: 'UberGo aur Go Sedan rides accept honge',
              icon: Icons.local_taxi_rounded,
              badgeBg: const Color(0xFFECEFF1),
              iconColor: const Color(0xFF111827),
            ),
            SubFilterOption(
              title: 'Uber Premier',
              subtitle: 'Uber Premier comfort trips accept honge',
              icon: Icons.directions_car_filled_rounded,
              badgeBg: const Color(0xFFE3F2FD),
              iconColor: const Color(0xFF1565C0),
            ),
          ];
        } else {
          return [
            SubFilterOption(
              title: 'Uber XL (6-Seater)',
              subtitle: 'SUV aur 6-seater UberXL trips accept honge',
              icon: Icons.airport_shuttle_rounded,
              badgeBg: const Color(0xFFECEFF1),
              iconColor: const Color(0xFF111827),
            ),
            SubFilterOption(
              title: 'Intercity / Rentals',
              subtitle: 'Outstation Intercity aur Hourly Rental trips',
              icon: Icons.map_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
          ];
        }

      default:
        return [];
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
    final appsRaw = prefs.getString('selected_apps') ?? 'porter,rapido,ola,uber';
    final loadedApps = appsRaw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    final loadedVehicle = prefs.getString('selected_vehicle') ?? '2w';

    setState(() {
      _selectedAppKeys = loadedApps.isEmpty ? {'porter', 'rapido', 'ola', 'uber'} : loadedApps;
      _selectedVehicleId = loadedVehicle;

      for (final p in _allPlatforms) {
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

        p.subFilters = _buildSubFiltersFor(p.keyName, _selectedVehicleId);
        for (int i = 0; i < p.subFilters.length; i++) {
          p.subFilters[i].enabled = prefs.getBool('${p.keyName}_sub_$i') ?? true;
        }

        if (p.keyName == 'porter' && p.dropLocEnabled && p.minFareEnabled) {
          p.minFareEnabled = false;
          prefs.setBool('${p.keyName}_min_fare_enabled', false);
        }

        _fareControllers[p.keyName]?.text = p.minFare;
        _locControllers[p.keyName]?.text = p.dropLocations;
        _pkgControllers[p.keyName]?.text = p.packageName;
      }

      if (_selectedPlatformIdx >= _visiblePlatforms.length) {
        _selectedPlatformIdx = 0;
      }
    });

    await _syncSubCounts(prefs);
    await _refreshLiveStats();
  }

  Future<void> _syncSubCounts(SharedPreferences prefs) async {
    for (final p in _allPlatforms) {
      await prefs.setString('${p.keyName}_sub_count', p.subFilters.length.toString());
      for (int i = 0; i < p.subFilters.length; i++) {
        await prefs.setBool('${p.keyName}_sub_$i', p.subFilters[i].enabled);
      }
    }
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
    await prefs.setString('${p.keyName}_sub_count', p.subFilters.length.toString());

    for (int i = 0; i < p.subFilters.length; i++) {
      await prefs.setBool('${p.keyName}_sub_$i', p.subFilters[i].enabled);
    }
  }

  Future<void> _applyOnboardingSelection(Set<String> chosenApps, String chosenVehicle) async {
    final prefs = await SharedPreferences.getInstance();
    final finalApps = chosenApps.isEmpty ? {'porter'} : chosenApps;

    await prefs.setBool('onboarding_done', true);
    await prefs.setString('selected_apps', finalApps.join(','));
    await prefs.setString('selected_vehicle', chosenVehicle);

    setState(() {
      _selectedAppKeys = finalApps;
      _selectedVehicleId = chosenVehicle;
      _selectedPlatformIdx = 0;

      for (final p in _allPlatforms) {
        p.subFilters = _buildSubFiltersFor(p.keyName, chosenVehicle);
      }
    });

    await _syncSubCounts(prefs);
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

  void _showOnboardingSetupPopup({bool isFirstTime = false}) {
    final tempApps = Set<String>.from(_selectedAppKeys);
    String tempVehicle = _selectedVehicleId;

    showDialog(
      context: context,
      barrierDismissible: !isFirstTime,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Dialog(
              backgroundColor: Colors.white,
              insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: navyDark,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.tune_rounded, color: orangeAccent, size: 24),
                        ),
                        const SizedBox(width: 11),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Apna Setup Select Karein',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  color: navyDark,
                                ),
                              ),
                              Text(
                                'Apps tick karein aur apna vehicle chunein',
                                style: TextStyle(fontSize: 11.5, color: Color(0xFF5E6D82)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Step 1 Label
                    const Text(
                      '1. Kaun se Apps chalane hain? (Multi-Tick)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: navyDark,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // 4 Multi-Tick App Cards
                    ..._allPlatforms.map((p) {
                      final isChecked = tempApps.contains(p.keyName);
                      return GestureDetector(
                        onTap: () {
                          setDialogState(() {
                            if (isChecked && tempApps.length > 1) {
                              tempApps.remove(p.keyName);
                            } else {
                              tempApps.add(p.keyName);
                            }
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: isChecked ? navyDark.withOpacity(0.06) : bgCream,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: isChecked ? orangeAccent : const Color(0xFFE2DFD7),
                              width: isChecked ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              _buildPlatformGlyph(p, isSelected: false, size: 22),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.title,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: navyDark,
                                      ),
                                    ),
                                    Text(
                                      p.availableVehiclesSummary,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: Color(0xFF5E6D82),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: isChecked ? orangeAccent : Colors.white,
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(
                                    color: isChecked ? orangeAccent : Colors.grey.shade400,
                                    width: 1.5,
                                  ),
                                ),
                                child: isChecked
                                    ? const Icon(Icons.check_rounded, color: Colors.white, size: 17)
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),

                    const SizedBox(height: 12),

                    // Step 2 Label: Vehicle Type Dropdown
                    const Text(
                      '2. Apna Vehicle Type Select Karein',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: navyDark,
                      ),
                    ),
                    const SizedBox(height: 8),

                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                      decoration: BoxDecoration(
                        color: bgCream,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: navyDark, width: 1.3),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: tempVehicle,
                          isExpanded: true,
                          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: orangeAccent, size: 26),
                          dropdownColor: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          items: allVehicleCategories.map((v) {
                            return DropdownMenuItem<String>(
                              value: v.id,
                              child: Row(
                                children: [
                                  Icon(v.icon, color: navyDark, size: 20),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          v.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: navyDark,
                                          ),
                                        ),
                                        Text(
                                          v.platformsNote,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: Color(0xFF6B7280),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() => tempVehicle = val);
                            }
                          },
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: orangeAccent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          elevation: 2,
                        ),
                        onPressed: () async {
                          await _applyOnboardingSelection(tempApps, tempVehicle);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        },
                        icon: const Icon(Icons.check_circle_rounded, size: 20),
                        label: const Text(
                          'Save & Dashboard Open Karein',
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openQuickMasterSheet() {
    final visible = _visiblePlatforms;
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
                  Row(
                    children: [
                      const Icon(Icons.bolt_rounded, color: orangeAccent, size: 24),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Quick Control (${_currentVehicleInfo.shortLabel})',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: navyDark,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showOnboardingSetupPopup(isFirstTime: false);
                        },
                        icon: const Icon(Icons.edit_rounded, size: 16, color: orangeAccent),
                        label: const Text(
                          'Change',
                          style: TextStyle(color: orangeAccent, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...visible.map((p) {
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
    final selectedNames = _visiblePlatforms.map((e) => e.title).join(' • ');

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
            child: Icon(
              _currentVehicleInfo.icon,
              color: const Color(0xFFFFC107),
              size: 21,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Auto Order Accept',
                  style: TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                    color: navyDark,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  '$selectedNames (${_currentVehicleInfo.shortLabel})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF5E6D82),
                  ),
                ),
              ],
            ),
          ),
          _HeaderIconButton(
            icon: Icons.tune_rounded,
            onTap: () => _showOnboardingSetupPopup(isFirstTime: false),
          ),
          const SizedBox(width: 7),
          _HeaderIconButton(
            icon: Icons.notifications_rounded,
            showBadgeDot: true,
            onTap: () => setState(() => _bottomNavIdx = 2),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeTab() {
    final visible = _visiblePlatforms;
    final safeIdx = _selectedPlatformIdx.clamp(0, visible.length - 1);
    final activePlatform = visible[safeIdx];

    return ListView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 20),
      children: [
        _buildHeroBannerCard(),
        const SizedBox(height: 8),
        _buildAccessibilityNavyCard(),
        const SizedBox(height: 8),
        _buildPlatformTabsRow(visible, safeIdx),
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
                  _buildBannerBullet('Vehicle: ${_currentVehicleInfo.shortLabel}'),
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

  Widget _buildPlatformTabsRow(List<PlatformConfig> visible, int safeIdx) {
    return Row(
      children: List.generate(visible.length, (index) {
        final p = visible[index];
        final isSelected = safeIdx == index;

        return Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _selectedPlatformIdx = index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: EdgeInsets.only(right: index < visible.length - 1 ? 7 : 0),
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
    final isVehicleSupported = _currentVehicleInfo.supportedApps.contains(p.keyName);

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
                          : Icon(_currentVehicleInfo.icon, color: navyDark, size: 22),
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
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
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
                            GestureDetector(
                              onTap: () => _showOnboardingSetupPopup(isFirstTime: false),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: orangeAccent,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  '${_currentVehicleInfo.shortLabel} ▾',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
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

            if (!isVehicleSupported)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                color: const Color(0xFFFFF3E0),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, color: Color(0xFFE65100), size: 17),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${_currentVehicleInfo.shortLabel} ${p.title} par nahi chalta. Vehicle change karne ke liye tap karein.',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFE65100)),
                      ),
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
                              (p.keyName == 'porter' && p.dropLocEnabled)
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
                            if (val && p.keyName == 'porter' && p.dropLocEnabled) {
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

            // 4. Vehicle-Specific Sub-Toggles (Bike/Direct, Parcel, Delivery, Auto, Cab, etc.)
            for (int i = 0; i < p.subFilters.length; i++) ...[
              const Divider(height: 1, color: Color(0xFFECEAE4)),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
                child: Row(
                  children: [
                    _FilterSquareBadge(
                      bgColor: p.subFilters[i].badgeBg,
                      child: Icon(
                        p.subFilters[i].icon,
                        color: p.subFilters[i].iconColor,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.subFilters[i].title,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: navyDark,
                            ),
                          ),
                          Text(
                            p.subFilters[i].subtitle,
                            style: const TextStyle(
                              fontSize: 10.6,
                              color: Color(0xFF4B5563),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _CustomPillSwitch(
                      value: p.subFilters[i].enabled,
                      onChanged: (val) {
                        setState(() => p.subFilters[i].enabled = val);
                        _savePlatform(p);
                      },
                    ),
                  ],
                ),
              ),
            ],

            // 5. Porter Drop Location Area Filter
            if (p.keyName == 'porter') ...[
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
                'Selected Apps & Vehicle Profile',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: navyDark,
                ),
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFFFDECD8),
                  child: Icon(_currentVehicleInfo.icon, color: orangeAccent),
                ),
                title: Text(_currentVehicleInfo.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('Apps: ${_visiblePlatforms.map((e) => e.title).join(", ")}'),
                trailing: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: orangeAccent, foregroundColor: Colors.white),
                  onPressed: () => _showOnboardingSetupPopup(isFirstTime: false),
                  child: const Text('Change'),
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
              ..._allPlatforms.map((p) => Padding(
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
