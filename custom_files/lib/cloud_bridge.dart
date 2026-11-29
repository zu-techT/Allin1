import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}
}

class RidovexaCloudService {
  RidovexaCloudService._();
  static final RidovexaCloudService instance = RidovexaCloudService._();

  static const _channel = MethodChannel('com.autoaccept.ride_auto_accept/accessibility');
  static const String compileTimeServerUrl =
      String.fromEnvironment('RIDOVEXA_SERVER_URL', defaultValue: '');

  bool firebaseReady = false;
  String? fcmToken;
  String backendUrl = '';
  String? backendJwt;
  int appVersionCode = 1;
  Map<String, dynamic>? remoteUser;
  Map<String, dynamic>? remoteConfig;
  Map<String, dynamic>? accessStatus;
  List<dynamic> platformRules = [];

  VoidCallback? onStateChanged;
  void Function(String title, String body)? onForegroundPush;

  bool get hasLiveWebApp {
    final overrideUrl = (remoteConfig?['live_web_url'] ?? '').toString().trim();
    if (overrideUrl.startsWith('http://') || overrideUrl.startsWith('https://')) {
      return true;
    }
    return backendUrl.startsWith('http://') || backendUrl.startsWith('https://');
  }

  String get liveWebAppUrl {
    final overrideUrl = (remoteConfig?['live_web_url'] ?? '').toString().trim();
    if (overrideUrl.startsWith('http://') || overrideUrl.startsWith('https://')) {
      return overrideUrl;
    }
    return '$backendUrl/app';
  }

  static String normalizeUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = normalizeUrl(prefs.getString('backend_url') ?? '');
    backendUrl = savedUrl.isNotEmpty ? savedUrl : normalizeUrl(compileTimeServerUrl);
    backendJwt = prefs.getString('backend_jwt');

    try {
      final rawUser = prefs.getString('remote_user_json');
      if (rawUser != null && rawUser.isNotEmpty) {
        remoteUser = Map<String, dynamic>.from(jsonDecode(rawUser));
      }
      final rawCfg = prefs.getString('remote_config_json');
      if (rawCfg != null && rawCfg.isNotEmpty) {
        remoteConfig = Map<String, dynamic>.from(jsonDecode(rawCfg));
      }
    } catch (_) {}

    try {
      final code = await _channel.invokeMethod<dynamic>('getAppVersionCode');
      if (code is int) appVersionCode = code;
    } catch (_) {}

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      firebaseReady = true;
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      await messaging.subscribeToTopic('all_drivers').catchError((_) {});
      fcmToken = await messaging.getToken().catchError((_) => null);

      messaging.onTokenRefresh.listen((newToken) {
        fcmToken = newToken;
        _pushFcmTokenToServer();
      });

      FirebaseMessaging.onMessage.listen((msg) {
        final title = msg.notification?.title ?? msg.data['title']?.toString() ?? 'RIDOVEXA';
        final body = msg.notification?.body ?? msg.data['body']?.toString() ?? '';
        if (body.isNotEmpty) {
          onForegroundPush?.call(title, body);
        }
      });
    } catch (_) {
      firebaseReady = false;
    }

    if (backendUrl.isNotEmpty) {
      await refreshBootstrap();
      await _pushFcmTokenToServer();
    }
  }

  Future<void> setBackendUrl(String url) async {
    final normalized = normalizeUrl(url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('backend_url', normalized);
    backendUrl = normalized;
    if (normalized.isNotEmpty) {
      await refreshBootstrap();
      await _pushFcmTokenToServer();
    } else {
      remoteConfig = null;
      platformRules = [];
      await prefs.remove('remote_config_json');
      await prefs.remove('remote_rules_json');
      await prefs.setBool('remote_maintenance_mode', false);
      await prefs.setBool('remote_subscription_blocked', false);
    }
    onStateChanged?.call();
  }

  Future<bool> refreshBootstrap() async {
    if (backendUrl.isEmpty) return false;
    try {
      final headers = <String, String>{'Accept': 'application/json'};
      if (backendJwt != null && backendJwt!.isNotEmpty) {
        headers['Authorization'] = 'Bearer $backendJwt';
      }
      final resp = await http
          .get(Uri.parse('$backendUrl/api/bootstrap'), headers: headers)
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) return false;

      final data = Map<String, dynamic>.from(jsonDecode(resp.body));
      await applyRemoteBundle(data);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> applyRemoteBundle(Map<String, dynamic> bundle) async {
    final prefs = await SharedPreferences.getInstance();

    if (bundle['remoteConfig'] is Map) {
      remoteConfig = Map<String, dynamic>.from(bundle['remoteConfig']);
      await prefs.setString('remote_config_json', jsonEncode(remoteConfig));
      await prefs.setBool('remote_maintenance_mode', remoteConfig?['maintenance_mode'] == true);
    }

    if (bundle['user'] is Map) {
      remoteUser = Map<String, dynamic>.from(bundle['user']);
      await prefs.setString('remote_user_json', jsonEncode(remoteUser));
      if (remoteUser?['status'] == 'blocked') {
        await prefs.setBool('remote_subscription_blocked', true);
      }
    }

    if (bundle['access'] is Map) {
      accessStatus = Map<String, dynamic>.from(bundle['access']);
      final blocked = accessStatus?['hasAccess'] == false;
      await prefs.setBool('remote_subscription_blocked', blocked);
    } else if (bundle['subscriptionBlocked'] is bool) {
      await prefs.setBool('remote_subscription_blocked', bundle['subscriptionBlocked'] == true);
    }

    if (bundle['platformRules'] is List) {
      platformRules = List<dynamic>.from(bundle['platformRules']);
      final rulesMap = <String, dynamic>{};
      for (final item in platformRules) {
        if (item is Map && item['key_name'] != null) {
          rulesMap[item['key_name'].toString()] = item;
        }
      }
      await prefs.setString('remote_rules_json', jsonEncode(rulesMap));
    }

    onStateChanged?.call();
  }

  Future<Map<String, dynamic>> signInWithGoogle() async {
    if (!firebaseReady) {
      return {
        'ok': false,
        'error': 'Firebase config (google-services.json) is not added to this APK yet.',
      };
    }

    try {
      final googleSignIn = GoogleSignIn(scopes: ['email', 'profile']);
      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) {
        return {'ok': false, 'error': 'Google sign-in cancelled'};
      }

      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      final userCred = await FirebaseAuth.instance.signInWithCredential(credential);
      final idToken = await userCred.user?.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        return {'ok': false, 'error': 'Could not obtain Firebase ID token'};
      }

      final prefs = await SharedPreferences.getInstance();
      if (backendUrl.isNotEmpty) {
        final resp = await http
            .post(
              Uri.parse('$backendUrl/api/auth/google'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'idToken': idToken,
                'vehicleId': prefs.getString('selected_vehicle') ?? '2w',
                'selectedApps': prefs.getString('selected_apps') ?? 'porter,rapido,ola,uber',
                'lang': prefs.getString('selected_lang') ?? 'en',
                'appVersion': appVersionCode.toString(),
                'fcmToken': fcmToken ?? '',
              }),
            )
            .timeout(const Duration(seconds: 10));

        final data = Map<String, dynamic>.from(jsonDecode(resp.body));
        if (resp.statusCode != 200) {
          return {'ok': false, 'error': data['message'] ?? data['error'] ?? 'Backend auth failed'};
        }

        backendJwt = data['token']?.toString();
        if (backendJwt != null) {
          await prefs.setString('backend_jwt', backendJwt!);
        }
        await applyRemoteBundle(data);
      } else {
        remoteUser = {
          'email': userCred.user?.email ?? '',
          'display_name': userCred.user?.displayName ?? '',
          'photo_url': userCred.user?.photoURL ?? '',
          'plan': 'free',
          'status': 'active',
        };
        await prefs.setString('remote_user_json', jsonEncode(remoteUser));
      }

      onStateChanged?.call();
      return {'ok': true, 'idToken': idToken, 'user': remoteUser};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  Future<void> signOut() async {
    try {
      if (firebaseReady) {
        await GoogleSignIn().signOut();
        await FirebaseAuth.instance.signOut();
      }
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('backend_jwt');
    await prefs.remove('remote_user_json');
    await prefs.setBool('remote_subscription_blocked', false);
    backendJwt = null;
    remoteUser = null;
    accessStatus = null;
    onStateChanged?.call();
  }

  Future<void> _pushFcmTokenToServer() async {
    if (backendUrl.isEmpty || backendJwt == null || (fcmToken ?? '').isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await http
          .post(
            Uri.parse('$backendUrl/api/driver/fcm-token'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $backendJwt',
            },
            body: jsonEncode({
              'fcmToken': fcmToken,
              'appVersion': appVersionCode.toString(),
              'lang': prefs.getString('selected_lang') ?? 'en',
              'vehicleId': prefs.getString('selected_vehicle') ?? '2w',
              'selectedApps': prefs.getString('selected_apps') ?? 'porter,rapido,ola,uber',
            }),
          )
          .timeout(const Duration(seconds: 7));
    } catch (_) {}
  }

  Future<void> syncStatsToBackend() async {
    if (backendUrl.isEmpty || backendJwt == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final totalAccepted = int.tryParse(prefs.getString('total_accepted') ?? '0') ?? 0;
      final rawLogs = prefs.getString('activity_logs') ?? '[]';
      final logs = List<String>.from(jsonDecode(rawLogs));
      final orderEvents = logs.where((l) => l.contains('ACCEPTED')).take(15).map((l) {
        final lower = l.toLowerCase();
        final plat = ['porter', 'rapido', 'ola', 'uber'].firstWhere(
          (k) => lower.contains(k),
          orElse: () => 'unknown',
        );
        final fareMatch = RegExp(r'₹(\d+(?:\.\d+)?)').firstMatch(l);
        final pickMatch = RegExp(r'Pick:\s*(\d+(?:\.\d+)?)km', caseSensitive: false).firstMatch(l);
        return {
          'platform': plat,
          'action': 'ACCEPTED',
          'fare': fareMatch != null ? double.tryParse(fareMatch.group(1)!) : null,
          'pickupKm': pickMatch != null ? double.tryParse(pickMatch.group(1)!) : null,
          'logText': l,
        };
      }).toList();

      final resp = await http
          .post(
            Uri.parse('$backendUrl/api/driver/sync'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $backendJwt',
            },
            body: jsonEncode({
              'vehicleId': prefs.getString('selected_vehicle') ?? '2w',
              'selectedApps': prefs.getString('selected_apps') ?? 'porter,rapido,ola,uber',
              'lang': prefs.getString('selected_lang') ?? 'en',
              'appVersion': appVersionCode.toString(),
              'totalAccepted': totalAccepted,
              'orderEvents': orderEvents,
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final data = Map<String, dynamic>.from(jsonDecode(resp.body));
        await applyRemoteBundle(data);
      }
    } catch (_) {}
  }
}

class RidovexaWebShellScreen extends StatefulWidget {
  final String webUrl;
  final VoidCallback onFallbackToNative;

  const RidovexaWebShellScreen({
    super.key,
    required this.webUrl,
    required this.onFallbackToNative,
  });

  @override
  State<RidovexaWebShellScreen> createState() => _RidovexaWebShellScreenState();
}

class _RidovexaWebShellScreenState extends State<RidovexaWebShellScreen> with WidgetsBindingObserver {
  static const _channel = MethodChannel('com.autoaccept.ride_auto_accept/accessibility');
  late final WebViewController _controller;
  double _progress = 0.0;
  bool _hasLoadError = false;
  Timer? _syncTimer;

  static const _defaultPkgs = {
    'porter': 'com.theporter.android.driverapp',
    'rapido': 'com.rapido.rider',
    'ola': 'com.olacabs.oladriver',
    'uber': 'com.ubercab.driver',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFF6F5F0))
      ..addJavaScriptChannel(
        'RidovexaBridge',
        onMessageReceived: (JavaScriptMessage msg) {
          _handleJsMessage(msg.message);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p / 100.0);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _progress = 1.0);
            _pushSnapshotToWeb();
          },
          onWebResourceError: (err) {
            if ((err.isForMainFrame ?? true) && mounted) {
              setState(() => _hasLoadError = true);
              widget.onFallbackToNative();
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.webUrl));

    _syncTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _pushSnapshotToWeb();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _syncTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _pushSnapshotToWeb();
      RidovexaCloudService.instance.refreshBootstrap();
    }
  }

  Future<Map<String, dynamic>> _buildDeviceSnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    bool acc = false;
    bool bat = true;
    Map<String, bool> installed = {};

    try {
      acc = await _channel.invokeMethod<bool>('isAccessibilityEnabled') ?? false;
      bat = await _channel.invokeMethod<bool>('isBatteryOptimizationIgnored') ?? true;
      final pkgs = <String, String>{};
      for (final entry in _defaultPkgs.entries) {
        pkgs[entry.key] = prefs.getString('${entry.key}_pkg') ?? entry.value;
      }
      final res = await _channel.invokeMapMethod<String, bool>('getInstalledApps', {'packages': pkgs});
      if (res != null) installed = res;
    } catch (_) {}

    List<String> logs = [];
    try {
      logs = List<String>.from(jsonDecode(prefs.getString('activity_logs') ?? '[]'));
    } catch (_) {}

    final platforms = <String, dynamic>{};
    for (final key in _defaultPkgs.keys) {
      final subCount = int.tryParse(prefs.getString('${key}_sub_count') ?? '2') ?? 2;
      final subs = List<bool>.generate(subCount, (i) => prefs.getBool('${key}_sub_$i') ?? true);
      platforms[key] = {
        'enabled': prefs.getBool('${key}_enabled') ?? false,
        'minFareEnabled': prefs.getBool('${key}_min_fare_enabled') ?? true,
        'minFare': prefs.getString('${key}_min_fare') ?? '50',
        'pickupEnabled': prefs.getBool('${key}_pickup_enabled') ?? false,
        'maxPickupKm': double.tryParse(prefs.getString('${key}_max_pickup') ?? '3.0') ?? 3.0,
        'dropRangeEnabled': prefs.getBool('${key}_drop_range_enabled') ?? false,
        'maxDropKm': double.tryParse(prefs.getString('${key}_max_drop') ?? '15.0') ?? 15.0,
        'dropLocEnabled': prefs.getBool('${key}_drop_loc_enabled') ?? false,
        'dropLocations': prefs.getString('${key}_drop_locations') ?? '',
        'subs': subs,
      };
    }

    return {
      'accessibilityEnabled': acc,
      'batteryIgnored': bat,
      'totalAccepted': int.tryParse(prefs.getString('total_accepted') ?? '0') ?? 0,
      'logs': logs,
      'installedApps': installed,
      'lang': prefs.getString('selected_lang') ?? 'en',
      'vehicleId': prefs.getString('selected_vehicle') ?? '2w',
      'selectedApps': (prefs.getString('selected_apps') ?? 'porter,rapido,ola,uber')
          .split(',')
          .where((e) => e.trim().isNotEmpty)
          .toList(),
      'appVersionCode': RidovexaCloudService.instance.appVersionCode,
      'fcmToken': RidovexaCloudService.instance.fcmToken ?? '',
      'platforms': platforms,
    };
  }

  Future<void> _pushSnapshotToWeb() async {
    if (_hasLoadError) return;
    try {
      final snap = await _buildDeviceSnapshot();
      await _controller.runJavaScript('window.__ridovexaNativeState && window.__ridovexaNativeState(${jsonEncode(snap)});');
    } catch (_) {}
  }

  Future<void> _replyToJs(String reqId, dynamic data) async {
    if (reqId.isEmpty) return;
    try {
      await _controller.runJavaScript(
        'window.__ridovexaNativeCallback && window.__ridovexaNativeCallback(${jsonEncode(reqId)}, ${jsonEncode(data)});',
      );
    } catch (_) {}
  }

  Future<void> _handleJsMessage(String raw) async {
    String reqId = '';
    try {
      final msg = Map<String, dynamic>.from(jsonDecode(raw));
      reqId = (msg['reqId'] ?? '').toString();
      final action = (msg['action'] ?? '').toString();
      final payload = msg['payload'] is Map ? Map<String, dynamic>.from(msg['payload']) : <String, dynamic>{};
      final prefs = await SharedPreferences.getInstance();

      switch (action) {
        case 'getDeviceState':
          await _replyToJs(reqId, await _buildDeviceSnapshot());
          return;
        case 'savePlatform':
          final key = (payload['keyName'] ?? '').toString();
          final cfg = payload['config'] is Map ? Map<String, dynamic>.from(payload['config']) : <String, dynamic>{};
          if (key.isNotEmpty) {
            await prefs.setBool('${key}_enabled', cfg['enabled'] == true);
            await prefs.setBool('${key}_min_fare_enabled', cfg['minFareEnabled'] != false);
            await prefs.setString('${key}_min_fare', (cfg['minFare'] ?? '50').toString());
            await prefs.setBool('${key}_pickup_enabled', cfg['pickupEnabled'] == true);
            await prefs.setString('${key}_max_pickup', (cfg['maxPickupKm'] ?? '3.0').toString());
            await prefs.setBool('${key}_drop_range_enabled', cfg['dropRangeEnabled'] == true);
            await prefs.setString('${key}_max_drop', (cfg['maxDropKm'] ?? '15.0').toString());
            await prefs.setBool('${key}_drop_loc_enabled', cfg['dropLocEnabled'] == true);
            await prefs.setString('${key}_drop_locations', (cfg['dropLocations'] ?? '').toString());
            if (cfg['subs'] is List) {
              final subs = List<dynamic>.from(cfg['subs']);
              await prefs.setString('${key}_sub_count', subs.length.toString());
              for (int i = 0; i < subs.length; i++) {
                await prefs.setBool('${key}_sub_$i', subs[i] == true);
              }
            }
          }
          await _replyToJs(reqId, {'ok': true});
          return;
        case 'saveSetup':
          final apps = payload['selectedApps'] is List
              ? List<String>.from(payload['selectedApps'].map((e) => e.toString()))
              : ['porter', 'rapido', 'ola', 'uber'];
          await prefs.setBool('onboarding_done', true);
          await prefs.setString('selected_apps', apps.join(','));
          await prefs.setString('selected_vehicle', (payload['vehicleId'] ?? '2w').toString());
          await _replyToJs(reqId, {'ok': true});
          return;
        case 'setLanguage':
          await prefs.setString('selected_lang', (payload['lang'] ?? 'en').toString());
          await _replyToJs(reqId, {'ok': true});
          return;
        case 'clearLogs':
          await prefs.setString('activity_logs', '[]');
          await _replyToJs(reqId, {'ok': true});
          return;
        case 'resetOrderCount':
          await prefs.setString('total_accepted', '0');
          await _replyToJs(reqId, {'ok': true});
          return;
        case 'openAccessibilitySettings':
          await _channel.invokeMethod('openAccessibilitySettings');
          await _replyToJs(reqId, {'ok': true});
          return;
        case 'requestIgnoreBatteryOptimization':
          await _channel.invokeMethod('requestIgnoreBatteryOptimization');
          await _replyToJs(reqId, {'ok': true});
          return;
        case 'playStartupSound':
          await _channel.invokeMethod('playStartupSound');
          await _replyToJs(reqId, {'ok': true});
          return;
        case 'launchApp':
          final key = (payload['keyName'] ?? '').toString();
          final pkg = (payload['packageName'] ?? _defaultPkgs[key] ?? '').toString();
          final launched = await _channel.invokeMethod<bool>('launchApp', {'packageName': pkg}) ?? false;
          await _replyToJs(reqId, {'launched': launched});
          return;
        case 'openPlayStore':
          final pkg = (payload['packageName'] ?? '').toString();
          await _channel.invokeMethod('openPlayStore', {'packageName': pkg});
          await _replyToJs(reqId, {'ok': true});
          return;
        case 'openExternalUrl':
          final url = (payload['url'] ?? '').toString();
          await _channel.invokeMethod('openExternalUrl', {'url': url});
          await _replyToJs(reqId, {'ok': true});
          return;
        case 'applyRemoteBundle':
          await RidovexaCloudService.instance.applyRemoteBundle(payload);
          await _replyToJs(reqId, {'ok': true});
          return;
        case 'signInWithGoogle':
          final res = await RidovexaCloudService.instance.signInWithGoogle();
          await _replyToJs(reqId, res);
          return;
        case 'signOut':
          await RidovexaCloudService.instance.signOut();
          await _replyToJs(reqId, {'ok': true});
          return;
        default:
          await _replyToJs(reqId, {'ok': false, 'error': 'Unknown action'});
      }
    } catch (e) {
      await _replyToJs(reqId, {'ok': false, 'error': e.toString()});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F5F0),
      body: SafeArea(
        child: Column(
          children: [
            if (_progress > 0 && _progress < 1.0)
              LinearProgressIndicator(
                value: _progress,
                minHeight: 2.5,
                color: const Color(0xFFF47B1E),
                backgroundColor: const Color(0xFFE2DFD7),
              ),
            Expanded(
              child: WebViewWidget(controller: _controller),
            ),
          ],
        ),
      ),
    );
  }
}
