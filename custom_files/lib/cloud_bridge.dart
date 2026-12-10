import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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

  static const _channel = MethodChannel(
    'com.autoaccept.ride_auto_accept/accessibility',
  );

  // Injected cleanly via GitHub Actions (--dart-define=RIDOVEXA_SERVER_URL=...)
  static const String compileTimeServerUrl = String.fromEnvironment(
    'RIDOVEXA_SERVER_URL',
  );
  static const String defaultServerUrl =
      'https://allin1-production-66cf2f2e.up.railway.app';

  String backendUrl = '';
  String? backendJwt;
  Map<String, dynamic>? remoteUser;
  Map<String, dynamic>? remoteConfig;
  Map<String, dynamic>? accessInfo;
  Map<String, dynamic> platformRules = {};
  List<Map<String, dynamic>> subscriptionPlans = [];
  List<Map<String, dynamic>> notifications = [];
  List<Map<String, dynamic>> driverOrders = [];
  static const List<String> defaultCities = [
    'Bengaluru',
    'Mumbai',
    'Delhi NCR',
    'Hyderabad',
    'Chennai',
    'Pune',
    'Kolkata',
    'Ahmedabad',
    'Jaipur',
    'Surat',
    'Lucknow',
    'Chandigarh',
  ];
  List<String> cities = List<String>.from(defaultCities);
  String selectedCity = '';
  int appVersionCode = 1;
  String appVersionName = '1.0.0';
  bool firebaseReady = false;
  String? fcmToken;
  bool initialized = false;
  DateTime? lastSyncAt;
  bool lastBootstrapOk = false;
  int lastSeenNotifId = 0;
  Map<String, dynamic>? pendingLaunchNotifAction;
  String deviceId = '';
  String deviceName = '';
  String deviceBrand = '';
  String deviceModel = '';
  String androidVersion = '';
  Map<String, dynamic> lastHealthInfo = {};
  String? sessionReplacedNotice;
  String _lastDiagSnapshot = '';
  DateTime? _lastDiagSnapshotAt;

  VoidCallback? onStateChanged;
  void Function(
    String title,
    String body,
    String actionType,
    Map<String, dynamic> payload,
  )?
  onForegroundPush;
  void Function(String actionType, Map<String, dynamic> payload)?
  onNotificationAction;

  bool get isSignedIn => remoteUser != null && (backendJwt ?? '').isNotEmpty;

  int get unreadNotifCount {
    if (notifications.isEmpty) return 0;
    return notifications.where((n) {
      final nid = int.tryParse((n['id'] ?? '0').toString()) ?? 0;
      return nid > lastSeenNotifId;
    }).length;
  }

  Future<void> markNotificationsRead() async {
    int maxId = lastSeenNotifId;
    for (final n in notifications) {
      final nid = int.tryParse((n['id'] ?? '0').toString()) ?? 0;
      if (nid > maxId) maxId = nid;
    }
    if (maxId > lastSeenNotifId) {
      lastSeenNotifId = maxId;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('last_seen_notif_id', maxId);
      onStateChanged?.call();
    }
  }

  String get driverCity {
    final remote = (remoteUser?['city'] ?? '').toString().trim();
    return remote.isNotEmpty ? remote : selectedCity.trim();
  }

  String get userPlan =>
      (remoteUser?['plan'] ?? 'free').toString().trim().toLowerCase();

  DateTime? get planStartedAt {
    final raw = remoteUser?['plan_started_at']?.toString() ?? '';
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  DateTime? get planExpiresAt {
    final raw = remoteUser?['plan_expires_at']?.toString() ?? '';
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  String get planSource => (remoteUser?['plan_source'] ?? '').toString().trim();

  String get activeKeyCode =>
      (remoteUser?['active_key_code'] ?? '').toString().trim();

  String get planDisplayOrigin {
    if (activeKeyCode.isNotEmpty) return 'Key: $activeKeyCode';
    if (planSource.isNotEmpty) return planSource;
    if (userPlan == 'vip') return 'VIP Membership';
    if (userPlan == 'trial') return 'Trial Plan';
    return 'Free Account';
  }

  Duration? get planRemainingDuration {
    final exp = planExpiresAt;
    if (exp == null) return null;
    final diff = exp.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  int get planRemainingDays {
    final rem = planRemainingDuration;
    if (rem == null || rem.inSeconds <= 0) return 0;
    return (rem.inHours / 24).ceil().clamp(1, 9999);
  }

  bool get isNearExpiry {
    final rem = planRemainingDuration;
    if (rem == null || !canUseAutoAccept || userPlan == 'free') return false;
    return rem.inSeconds > 0 && rem.inHours < 24;
  }

  String get formattedRemainingClock {
    if (!canUseAutoAccept || userPlan == 'free' || isPlanExpiredLocally) {
      return '00h : 00m : 00s';
    }
    final rem = planRemainingDuration;
    if (rem == null) return 'UNLIMITED';
    if (rem.inSeconds <= 0) return 'EXPIRED';
    final d = rem.inDays;
    final h = (rem.inHours % 24).toString().padLeft(2, '0');
    final m = (rem.inMinutes % 60).toString().padLeft(2, '0');
    final s = (rem.inSeconds % 60).toString().padLeft(2, '0');
    return d > 0 ? '${d}d ${h}h ${m}m ${s}s' : '${h}h ${m}m ${s}s';
  }

  String get formattedExpiryDateTime {
    final exp = planExpiresAt;
    if (exp == null) return 'Lifetime / No Expiry';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour12 = exp.hour % 12 == 0 ? 12 : exp.hour % 12;
    final amPm = exp.hour >= 12 ? 'PM' : 'AM';
    final mm = exp.minute.toString().padLeft(2, '0');
    return '${exp.day.toString().padLeft(2, '0')} ${months[exp.month - 1]} ${exp.year}, $hour12:$mm $amPm';
  }

  double get planProgressFraction {
    if (!canUseAutoAccept || userPlan == 'free' || isPlanExpiredLocally)
      return 0.0;
    final exp = planExpiresAt;
    if (exp == null) return 1.0;
    final start = planStartedAt ?? exp.subtract(const Duration(days: 30));
    final totalSec = exp.difference(start).inSeconds;
    if (totalSec <= 0) return 0.0;
    final remSec = exp.difference(DateTime.now()).inSeconds;
    if (remSec <= 0) return 0.0;
    return (remSec / totalSec).clamp(0.03, 1.0);
  }

  bool get requireSubscription => remoteConfig == null
      ? true
      : remoteConfig?['require_subscription'] != false;

  int get newUserTrialDays =>
      int.tryParse((remoteConfig?['new_user_trial_days'] ?? '0').toString()) ??
      0;

  int get todayAcceptedCount =>
      int.tryParse((accessInfo?['todayCount'] ?? '0').toString()) ?? 0;

  bool get isMaintenanceMode => remoteConfig?['maintenance_mode'] == true;

  String get maintenanceMessage =>
      (remoteConfig?['maintenance_message'] ??
              'RIDOVEXA is currently undergoing scheduled maintenance. Please check back shortly.')
          .toString();

  bool get isUserBlocked =>
      (remoteUser?['status'] ?? '') == 'blocked' ||
      (accessInfo?['reason'] ?? '') == 'blocked';

  String get blockedReason =>
      'Your RIDOVEXA account has been suspended by admin.';

  bool get needsOnboarding =>
      isSignedIn && remoteUser?['onboarding_completed'] != true;

  bool get isPhotoRejected =>
      isSignedIn && (remoteUser?['photo_status'] ?? '') == 'rejected';

  bool get faceLivenessEnabled => remoteConfig?['face_liveness_enabled'] != false;

  bool get faceLivenessBlinkRequired =>
      remoteConfig?['face_liveness_blink_required'] != false;

  Future<Map<String, dynamic>> captureLivenessSelfie() async {
    try {
      final res = await _channel.invokeMethod<dynamic>(
        'captureLivenessSelfie',
        {'blinkRequired': faceLivenessBlinkRequired},
      );
      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
      return {'ok': false, 'error': 'Invalid live camera response'};
    } on PlatformException catch (e) {
      return {'ok': false, 'error': e.message ?? e.code};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  String get photoRejectReason =>
      (remoteUser?['photo_reject_reason'] ??
              'Please capture and upload a real human selfie photo to use RIDOVEXA.')
          .toString();

  String get referralCode => (remoteUser?['referral_code'] ?? '').toString();

  int get referralCount =>
      int.tryParse((remoteUser?['referral_count'] ?? '0').toString()) ?? 0;

  bool get _rawServerAccessBlocked =>
      accessInfo != null && accessInfo?['hasAccess'] == false;

  bool get isPlanExpiredLocally {
    final exp = planExpiresAt;
    return exp != null && !exp.isAfter(DateTime.now());
  }

  bool get canUseAutoAccept {
    if (isUserBlocked || isPhotoRejected || needsOnboarding) return false;
    if (requireSubscription) {
      if (!isSignedIn) return false;
      if (userPlan == 'free' || isPlanExpiredLocally) return false;
      return !_rawServerAccessBlocked;
    }
    return !_rawServerAccessBlocked;
  }

  bool get isSubscriptionLocked => !canUseAutoAccept && !isUserBlocked;

  String get apkDownloadUrl =>
      (remoteConfig?['apk_download_url'] ?? '').toString().trim();

  int get latestVersionCode =>
      int.tryParse(
        (remoteConfig?['latest_app_version_code'] ?? '1').toString(),
      ) ??
      1;

  int get minVersionCode =>
      int.tryParse((remoteConfig?['min_app_version_code'] ?? '1').toString()) ??
      1;

  String get latestVersionName =>
      (remoteConfig?['latest_app_version_name'] ?? '1.0.0').toString();

  bool get isForceUpdate =>
      remoteConfig?['force_update'] == true || appVersionCode < minVersionCode;

  bool get hasUpdateAvailable =>
      latestVersionCode > appVersionCode && apkDownloadUrl.isNotEmpty;

  bool get ticketSupportEnabled =>
      remoteConfig?['ticket_support_enabled'] != false;
  bool get callSupportEnabled =>
      remoteConfig?['call_support_enabled'] == true && supportPhone.isNotEmpty;
  String get supportPhone =>
      (remoteConfig?['support_phone'] ?? '').toString().trim();
  bool get whatsappSupportEnabled =>
      remoteConfig?['whatsapp_support_enabled'] == true &&
      supportWhatsapp.isNotEmpty;
  String get supportWhatsapp =>
      (remoteConfig?['support_whatsapp'] ?? '').toString().trim();
  String get whatsappPrefill =>
      (remoteConfig?['whatsapp_prefill'] ??
              'Hello RIDOVEXA Support, I need help.')
          .toString()
          .trim();
  bool get floatingHudEnabled => remoteConfig?['floating_hud_enabled'] != false;
  bool get singleDeviceLockEnabled =>
      remoteConfig?['single_device_lock_enabled'] != false;
  bool get oemGuideEnabled => remoteConfig?['oem_guide_enabled'] != false;

  bool get smartLocationEnabled =>
      remoteConfig?['smart_location_enabled'] != false;
  double get locationDefaultRadiusKm =>
      (num.tryParse('${remoteConfig?['location_default_radius_km'] ?? 5}') ?? 5)
          .toDouble()
          .clamp(1.0, 25.0);
  bool get locationAllowDriverRadius =>
      remoteConfig?['location_allow_driver_radius'] != false;
  int get locationMaxAreas =>
      (int.tryParse('${remoteConfig?['location_max_areas'] ?? 20}') ?? 20)
          .clamp(5, 50);

  List<double> get locationRadiusPresets {
    final raw = (remoteConfig?['location_radius_presets'] ?? '2,5,6,10')
        .toString();
    final list = raw
        .split(',')
        .map((e) => double.tryParse(e.trim()))
        .whereType<double>()
        .where((n) => n >= 1 && n <= 25)
        .toSet()
        .toList();
    if (list.isEmpty) return [2, 5, 6, 10];
    list.sort();
    return list;
  }

  bool isSmartLocationEnabledForPlatform(String key) {
    if (!smartLocationEnabled) return false;
    final raw = remoteConfig?['smart_location_platforms'];
    if (raw is Map && raw.containsKey(key)) {
      return raw[key] != false;
    }
    return true;
  }

  bool get goHomeEnabled => remoteConfig?['go_home_enabled'] != false;
  bool get pincodeAliasEnabled =>
      remoteConfig?['pincode_alias_enabled'] != false;
  bool get hubPresetsEnabled =>
      smartLocationEnabled && remoteConfig?['hub_presets_enabled'] != false;
  bool get hotspotFinderEnabled =>
      remoteConfig?['hotspot_finder_enabled'] != false;
  bool get cityPacksEnabled =>
      smartLocationEnabled && remoteConfig?['city_packs_enabled'] != false;

  Map<String, dynamic>? get announcement {
    if (remoteConfig?['announcement_enabled'] != true) return null;
    final title = (remoteConfig?['announcement_title'] ?? '').toString().trim();
    final body = (remoteConfig?['announcement_body'] ?? '').toString().trim();
    if (title.isEmpty && body.isEmpty) return null;
    return {
      'title': title.isEmpty ? 'RIDOVEXA Update' : title,
      'body': body,
      'type': (remoteConfig?['announcement_type'] ?? 'info').toString(),
    };
  }

  bool isPlatformGloballyEnabled(String key) {
    final rule = platformRules[key];
    if (rule is Map && rule.containsKey('globally_enabled')) {
      return rule['globally_enabled'] != false;
    }
    return true;
  }

  static String normalizeUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  Future<void> initialize() async {
    if (initialized) return;
    initialized = true;

    try {
      final verCode = await _channel.invokeMethod<dynamic>('getAppVersionCode');
      if (verCode is int) {
        appVersionCode = verCode;
      } else if (verCode is num) {
        appVersionCode = verCode.toInt();
      }
    } catch (_) {}

    try {
      final verName = await _channel.invokeMethod<String>('getAppVersionName');
      if (verName != null && verName.trim().isNotEmpty) {
        appVersionName = verName.trim();
      }
    } catch (_) {}

    await fetchDeviceHealthInfo();

    final prefs = await SharedPreferences.getInstance();
    final savedUrl = normalizeUrl(prefs.getString('backend_url') ?? '');
    final compileUrl = normalizeUrl(compileTimeServerUrl);
    backendUrl = savedUrl.isNotEmpty
        ? savedUrl
        : (compileUrl.isNotEmpty ? compileUrl : defaultServerUrl);
    if (savedUrl.isEmpty && backendUrl.isNotEmpty) {
      await prefs.setString('backend_url', backendUrl);
    }
    backendJwt = prefs.getString('backend_jwt');
    selectedCity = (prefs.getString('selected_city') ?? '').trim();
    lastSeenNotifId = prefs.getInt('last_seen_notif_id') ?? 0;

    try {
      final rawDriverOrders = prefs.getString('driver_orders_json');
      if (rawDriverOrders != null && rawDriverOrders.isNotEmpty) {
        final decodedOrd = jsonDecode(rawDriverOrders);
        if (decodedOrd is List) {
          driverOrders = decodedOrd
              .whereType<Map>()
              .map((e) => _normalizeOrderMap(Map<String, dynamic>.from(e)))
              .where(isAcceptedOrderMap)
              .toList();
        }
      }
      final rawCities = prefs.getString('remote_cities_json');
      if (rawCities != null && rawCities.isNotEmpty) {
        final decoded = jsonDecode(rawCities);
        if (decoded is List) {
          final parsed = decoded
              .map(
                (e) => e is Map
                    ? (e['name'] ?? '').toString().trim()
                    : e.toString().trim(),
              )
              .where((e) => e.isNotEmpty)
              .toList();
          if (parsed.isNotEmpty) {
            cities = parsed;
          }
        }
      }
      final rawUser = prefs.getString('remote_user_json');
      if (rawUser != null && rawUser.isNotEmpty) {
        remoteUser = Map<String, dynamic>.from(jsonDecode(rawUser));
      }
      final rawCfg = prefs.getString('remote_config_json');
      if (rawCfg != null && rawCfg.isNotEmpty) {
        remoteConfig = Map<String, dynamic>.from(jsonDecode(rawCfg));
      }
      final rawAccess = prefs.getString('access_info_json');
      if (rawAccess != null && rawAccess.isNotEmpty) {
        accessInfo = Map<String, dynamic>.from(jsonDecode(rawAccess));
      }
      final rawNotifs = prefs.getString('notifications_json');
      if (rawNotifs != null && rawNotifs.isNotEmpty) {
        final decoded = jsonDecode(rawNotifs);
        if (decoded is List) {
          notifications = decoded
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
      final rawRules = prefs.getString('remote_rules_json');
      if (rawRules != null && rawRules.isNotEmpty) {
        final decoded = jsonDecode(rawRules);
        if (decoded is Map) {
          platformRules = Map<String, dynamic>.from(decoded);
        }
      }
      final rawPlans = prefs.getString('subscription_plans_json');
      if (rawPlans != null && rawPlans.isNotEmpty) {
        final decoded = jsonDecode(rawPlans);
        if (decoded is List) {
          subscriptionPlans = decoded
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    } catch (_) {}

    await _syncSubscriptionPrefs(prefs);
    await _initFirebase();
    await refreshBootstrap();
  }

  Future<void> _syncSubscriptionPrefs(SharedPreferences prefs) async {
    final allowed = canUseAutoAccept;
    await prefs.setBool('remote_subscription_blocked', !allowed);
    await prefs.setBool('remote_require_subscription', requireSubscription);
    await prefs.setBool('remote_floating_hud_enabled', floatingHudEnabled);
    await prefs.setBool('remote_go_home_enabled', goHomeEnabled);
    await prefs.setBool('remote_pincode_alias_enabled', pincodeAliasEnabled);
    for (final k in const ['porter', 'rapido', 'ola', 'uber']) {
      await prefs.setBool(
        'remote_smart_loc_$k',
        isSmartLocationEnabledForPlatform(k),
      );
    }
    await prefs.setString(
      'remote_user_plan',
      isPlanExpiredLocally ? 'free' : userPlan,
    );
    await prefs.setString(
      'remote_plan_expires_at_ms',
      (isPlanExpiredLocally ? 0 : (planExpiresAt?.millisecondsSinceEpoch ?? 0))
          .toString(),
    );
    for (final key in const ['porter', 'rapido', 'ola', 'uber']) {
      if ((!allowed || !isPlatformGloballyEnabled(key)) &&
          prefs.getBool('${key}_enabled') == true) {
        await prefs.setBool('${key}_enabled', false);
      }
    }
    refreshFloatingHud();
  }

  Map<String, String> _driverHeaders({bool jsonBody = false}) {
    final headers = <String, String>{'Accept': 'application/json'};
    if (jsonBody) {
      headers['Content-Type'] = 'application/json';
    }
    if ((backendJwt ?? '').isNotEmpty) {
      headers['Authorization'] = 'Bearer $backendJwt';
    }
    if (deviceId.isNotEmpty) {
      headers['X-Device-Id'] = deviceId;
    }
    return headers;
  }

  Future<bool> _handlePossibleDeviceKick(http.Response resp) async {
    if (resp.statusCode != 401) return false;
    try {
      final decoded = jsonDecode(resp.body);
      if (decoded is Map && decoded['error'] == 'DEVICE_SESSION_REPLACED') {
        final msg =
            (decoded['message'] ??
                    'Signed in on another device. Session closed on this phone.')
                .toString();
        sessionReplacedNotice = msg;
        await signOut(keepNotice: true);
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<Map<String, dynamic>> fetchDeviceHealthInfo() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('getDeviceHealthInfo');
      if (raw is Map) {
        final m = Map<String, dynamic>.from(raw);
        lastHealthInfo = m;
        deviceId = (m['deviceId'] ?? deviceId).toString().trim();
        deviceName = (m['deviceName'] ?? deviceName).toString().trim();
        deviceBrand = (m['brand'] ?? deviceBrand).toString().trim();
        deviceModel = (m['model'] ?? deviceModel).toString().trim();
        androidVersion = (m['androidVersion'] ?? androidVersion)
            .toString()
            .trim();
        return m;
      }
    } catch (_) {}
    return lastHealthInfo;
  }

  Future<bool> canDrawOverlays() async {
    try {
      return await _channel.invokeMethod<bool>('canDrawOverlays') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> requestOverlayPermission() async {
    try {
      await _channel.invokeMethod('requestOverlayPermission');
    } catch (_) {}
  }

  Future<bool> isFloatingHudRunning() async {
    try {
      return await _channel.invokeMethod<bool>('isFloatingHudRunning') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> startFloatingHud({String? targetPkg}) async {
    if (!floatingHudEnabled) return false;
    final prefs = await SharedPreferences.getInstance();
    if ((targetPkg ?? '').trim().isNotEmpty) {
      await prefs.setString('hud_target_pkg', targetPkg!.trim());
    }
    try {
      final ok = await _channel.invokeMethod<bool>('startFloatingHud') ?? false;
      onStateChanged?.call();
      return ok;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopFloatingHud() async {
    try {
      await _channel.invokeMethod('stopFloatingHud');
      onStateChanged?.call();
    } catch (_) {}
  }

  Future<void> refreshFloatingHud() async {
    try {
      await _channel.invokeMethod('refreshFloatingHud');
    } catch (_) {}
  }

  Future<bool> setDebugWindowEnabled(bool enabled) async {
    try {
      final ok =
          await _channel.invokeMethod<bool>('setDebugWindowEnabled', {
            'enabled': enabled,
          }) ??
          false;
      onStateChanged?.call();
      return ok;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isDebugWindowEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.getBool('debug_window_enabled') ?? false;
  }

  Future<bool> setHudPaused(bool paused) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('hud_paused', paused);
    await refreshFloatingHud();
    onStateChanged?.call();
    return paused;
  }

  Future<bool> isHudPaused() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.getBool('hud_paused') ?? false;
  }

  Future<bool> openOemAutostartSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openOemAutostartSettings') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openAppDetailsSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openAppDetailsSettings') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _initFirebase() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      firebaseReady = true;
      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      fcmToken = await messaging.getToken();

      messaging.onTokenRefresh.listen((newToken) {
        fcmToken = newToken;
        _uploadFcmToken();
      });

      FirebaseMessaging.onMessage.listen((msg) {
        final title =
            msg.notification?.title ??
            msg.data['title']?.toString() ??
            'RIDOVEXA';
        final body =
            msg.notification?.body ?? msg.data['body']?.toString() ?? '';
        final actionType =
            (msg.data['actionType'] ?? msg.data['type'] ?? 'none').toString();
        final payload = Map<String, dynamic>.from(msg.data);
        notifications.insert(0, {
          'id': DateTime.now().millisecondsSinceEpoch,
          'title': title,
          'body': body,
          'target_type': 'push',
          'action_type': actionType,
          'action_payload': payload,
          'created_at': DateTime.now().toIso8601String(),
        });
        if (notifications.length > 30) {
          notifications = notifications.sublist(0, 30);
        }
        onForegroundPush?.call(title, body, actionType, payload);
        refreshBootstrap();
      });

      void dispatchOpenedMsg(RemoteMessage msg) {
        final actionType =
            (msg.data['actionType'] ?? msg.data['type'] ?? 'none').toString();
        final payload = Map<String, dynamic>.from(msg.data);
        if (onNotificationAction != null) {
          onNotificationAction!.call(actionType, payload);
        } else {
          pendingLaunchNotifAction = {
            'actionType': actionType,
            'payload': payload,
          };
        }
      }

      FirebaseMessaging.onMessageOpenedApp.listen(dispatchOpenedMsg);
      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        dispatchOpenedMsg(initialMsg);
      }

      if (fcmToken != null && isSignedIn) {
        _uploadFcmToken();
      }
    } catch (_) {
      firebaseReady = false;
    }
  }

  Future<void> setBackendUrl(String rawUrl) async {
    final normalized = normalizeUrl(rawUrl);
    final prefs = await SharedPreferences.getInstance();
    if (normalized.isEmpty) {
      await prefs.remove('backend_url');
      final compileUrl = normalizeUrl(compileTimeServerUrl);
      backendUrl = compileUrl.isNotEmpty ? compileUrl : defaultServerUrl;
    } else {
      await prefs.setString('backend_url', normalized);
      backendUrl = normalized;
    }
    await refreshBootstrap();
    onStateChanged?.call();
  }

  Future<void> _syncGitHubLatestReleaseIntoConfig() async {
    try {
      final ghResp = await http
          .get(
            Uri.parse(
              'https://api.github.com/repos/zu-techT/Allin1/releases/tags/latest',
            ),
            headers: const {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 4));
      if (ghResp.statusCode == 200) {
        final data = jsonDecode(ghResp.body);
        if (data is Map) {
          final releaseTitle =
              '${data['name'] ?? ''} ${data['body'] ?? ''}'.trim();
          final match = RegExp(
            r'v?([0-9]+\.[0-9]+\.[0-9]+)\+(\d+)',
          ).firstMatch(releaseTitle);
          if (match != null) {
            final ghName = match.group(1) ?? '';
            final ghCode = int.tryParse(match.group(2) ?? '') ?? 0;
            final curCode = latestVersionCode;
            if (ghCode > curCode) {
              remoteConfig = Map<String, dynamic>.from(remoteConfig ?? {});
              remoteConfig!['latest_app_version_code'] = ghCode;
              remoteConfig!['latest_app_version_name'] = ghName;
              if ((remoteConfig!['apk_download_url'] ?? '')
                  .toString()
                  .trim()
                  .isEmpty) {
                remoteConfig!['apk_download_url'] =
                    'https://github.com/zu-techT/Allin1/releases/download/latest/RIDOVEXA-release.apk';
              }
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString(
                'remote_config_json',
                jsonEncode(remoteConfig),
              );
            }
          }
        }
      }
    } catch (_) {}
  }

  Future<bool> refreshBootstrap() async {
    if (backendUrl.isEmpty) return false;
    try {
      final resp = await http
          .get(
            Uri.parse('$backendUrl/api/bootstrap'),
            headers: _driverHeaders(),
          )
          .timeout(const Duration(seconds: 7));

      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final data = Map<String, dynamic>.from(jsonDecode(resp.body));
        if (data['deviceReplaced'] == true && (backendJwt ?? '').isNotEmpty) {
          final boundName = (data['boundDeviceName'] ?? 'another device')
              .toString();
          sessionReplacedNotice =
              'Your account was signed in on "$boundName". This phone has been signed out for security.';
          await applyRemoteBundle(data);
          await signOut(keepNotice: true);
          return true;
        }
        await applyRemoteBundle(data);
        await _syncGitHubLatestReleaseIntoConfig();
        lastBootstrapOk = true;
        lastSyncAt = DateTime.now();
        onStateChanged?.call();
        return true;
      }
    } catch (_) {}
    await _syncGitHubLatestReleaseIntoConfig();
    lastBootstrapOk = false;
    onStateChanged?.call();
    return false;
  }

  Future<List<Map<String, dynamic>>> fetchNotifications() async {
    if (backendUrl.isEmpty) return notifications;
    try {
      final resp = await http
          .get(
            Uri.parse('$backendUrl/api/driver/notifications'),
            headers: _driverHeaders(),
          )
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final data = Map<String, dynamic>.from(jsonDecode(resp.body));
        final list = data['notifications'];
        if (list is List) {
          notifications = list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            'notifications_json',
            jsonEncode(notifications),
          );
          onStateChanged?.call();
        }
      }
    } catch (_) {}
    return notifications;
  }

  Future<void> applyRemoteBundle(Map<String, dynamic> bundle) async {
    final prefs = await SharedPreferences.getInstance();

    if (bundle['remoteConfig'] is Map) {
      remoteConfig = Map<String, dynamic>.from(bundle['remoteConfig']);
      await prefs.setString('remote_config_json', jsonEncode(remoteConfig));
      await prefs.setBool(
        'remote_maintenance_mode',
        remoteConfig?['maintenance_mode'] == true,
      );
    }

    if (bundle['user'] is Map) {
      remoteUser = Map<String, dynamic>.from(bundle['user']);
      await prefs.setString('remote_user_json', jsonEncode(remoteUser));
      final rCity = (remoteUser?['city'] ?? '').toString().trim();
      if (rCity.isNotEmpty) {
        selectedCity = rCity;
        await prefs.setString('selected_city', rCity);
      }
      if (remoteUser?['status'] == 'blocked') {
        await prefs.setBool('remote_subscription_blocked', true);
      }
    }

    if (bundle['cities'] is List) {
      final parsed = <String>[];
      for (final item in (bundle['cities'] as List)) {
        if (item is Map) {
          if (item['is_active'] == false) continue;
          final name = (item['name'] ?? '').toString().trim();
          if (name.isNotEmpty && !parsed.contains(name)) parsed.add(name);
        } else {
          final name = item.toString().trim();
          if (name.isNotEmpty && !parsed.contains(name)) parsed.add(name);
        }
      }
      if (parsed.isNotEmpty) {
        cities = parsed;
        await prefs.setString('remote_cities_json', jsonEncode(cities));
      }
    }

    if (bundle['access'] is Map) {
      accessInfo = Map<String, dynamic>.from(bundle['access']);
      await prefs.setString('access_info_json', jsonEncode(accessInfo));
    }

    if (bundle['platformRules'] is List) {
      final rulesMap = <String, dynamic>{};
      for (final item in (bundle['platformRules'] as List)) {
        if (item is Map && item['key_name'] != null) {
          rulesMap[item['key_name'].toString()] = Map<String, dynamic>.from(
            item,
          );
        }
      }
      platformRules = rulesMap;
      await prefs.setString('remote_rules_json', jsonEncode(rulesMap));
    }

    if (bundle['notifications'] is List) {
      notifications = (bundle['notifications'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      await prefs.setString('notifications_json', jsonEncode(notifications));
    }

    if (bundle['subscriptionPlans'] is List) {
      subscriptionPlans = (bundle['subscriptionPlans'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      await prefs.setString(
        'subscription_plans_json',
        jsonEncode(subscriptionPlans),
      );
    }

    if (bundle['myOrders'] is List) {
      driverOrders = (bundle['myOrders'] as List)
          .whereType<Map>()
          .map((e) => _normalizeOrderMap(Map<String, dynamic>.from(e)))
          .where(isAcceptedOrderMap)
          .toList();
      await prefs.setString('driver_orders_json', jsonEncode(driverOrders));

      try {
        final rawLocal = prefs.getString('accepted_orders') ?? '[]';
        final dec = jsonDecode(rawLocal);
        if (dec is List) {
          final kept = dec
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .where(isAcceptedOrderMap)
              .toList();
          if (kept.length != dec.length) {
            await prefs.setString('accepted_orders', jsonEncode(kept));
            final remoteTotal = int.tryParse(
              '${remoteUser?['total_accepted'] ?? ''}',
            );
            final localTotal =
                int.tryParse(prefs.getString('total_accepted') ?? '0') ?? 0;
            if (localTotal > 0 && remoteTotal != null) {
              final adjusted =
                  remoteTotal < localTotal ? remoteTotal : localTotal;
              await prefs.setString('total_accepted', adjusted.toString());
            }
          }
        }
      } catch (_) {}
    }

    await _syncSubscriptionPrefs(prefs);
  }

  Future<Map<String, dynamic>> signInWithGoogle() async {
    if (!firebaseReady) {
      return {
        'ok': false,
        'error': 'Firebase config (google-services.json) is not added to this APK yet.',
      };
    }
    try {
      final googleUser = await GoogleSignIn().signIn();
      if (googleUser == null) {
        return {'ok': false, 'error': 'Cancelled'};
      }
      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      final userCred = await FirebaseAuth.instance.signInWithCredential(
        credential,
      );
      final idToken = await userCred.user?.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        return {'ok': false, 'error': 'Could not obtain Firebase ID token'};
      }

      if (backendUrl.isNotEmpty) {
        if (deviceId.isEmpty) {
          await fetchDeviceHealthInfo();
        }
        final prefs = await SharedPreferences.getInstance();
        final resp = await http
            .post(
              Uri.parse('$backendUrl/api/auth/google'),
              headers: {
                'Content-Type': 'application/json',
                if (deviceId.isNotEmpty) 'X-Device-Id': deviceId,
              },
              body: jsonEncode({
                'idToken': idToken,
                'vehicleId': prefs.getString('selected_vehicle') ?? '2w',
                'selectedApps':
                    prefs.getString('selected_apps') ??
                    'porter,rapido,ola,uber',
                'lang': prefs.getString('selected_lang') ?? 'en',
                'appVersion': appVersionCode.toString(),
                'fcmToken': fcmToken ?? '',
                'city': selectedCity.isNotEmpty
                    ? selectedCity
                    : (prefs.getString('selected_city') ?? ''),
                if (deviceId.isNotEmpty) 'deviceId': deviceId,
                if (deviceName.isNotEmpty) 'deviceName': deviceName,
                if (deviceBrand.isNotEmpty) 'deviceBrand': deviceBrand,
                if (deviceModel.isNotEmpty) 'deviceModel': deviceModel,
                if (androidVersion.isNotEmpty) 'androidVersion': androidVersion,
              }),
            )
            .timeout(const Duration(seconds: 10));

        final data = Map<String, dynamic>.from(jsonDecode(resp.body));
        if (resp.statusCode >= 400) {
          if (data['error'] == 'DEVICE_LOCKED') {
            sessionReplacedNotice =
                (data['message'] ?? 'Account locked to another device.')
                    .toString();
          }
          return {
            'ok': false,
            'error': data['message'] ?? data['error'] ?? 'Backend auth failed',
            'code': data['error'],
          };
        }

        sessionReplacedNotice = null;
        if (data['token'] != null) {
          backendJwt = data['token'].toString();
          await prefs.setString('backend_jwt', backendJwt!);
        }
        await applyRemoteBundle(data);
        await fetchNotifications();
      } else {
        remoteUser = {
          'email': userCred.user?.email ?? '',
          'display_name': userCred.user?.displayName ?? 'Driver',
          'photo_url': userCred.user?.photoURL ?? '',
          'plan': 'free',
        };
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('remote_user_json', jsonEncode(remoteUser));
      }

      onStateChanged?.call();
      return {'ok': true, 'user': remoteUser, 'token': backendJwt};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  Future<void> enforceSubscriptionPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await _syncSubscriptionPrefs(prefs);
  }

  Future<void> signOut({bool keepNotice = false}) async {
    try {
      await GoogleSignIn().signOut();
      if (firebaseReady) {
        await FirebaseAuth.instance.signOut();
      }
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('backend_jwt');
    await prefs.remove('remote_user_json');
    await prefs.remove('access_info_json');
    backendJwt = null;
    remoteUser = null;
    accessInfo = null;
    if (!keepNotice) {
      sessionReplacedNotice = null;
    }
    await stopFloatingHud();
    await _syncSubscriptionPrefs(prefs);
    onStateChanged?.call();
  }

  Future<void> _uploadFcmToken() async {
    if (backendUrl.isEmpty ||
        (backendJwt ?? '').isEmpty ||
        (fcmToken ?? '').isEmpty) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await http
          .post(
            Uri.parse('$backendUrl/api/driver/fcm-token'),
            headers: _driverHeaders(jsonBody: true),
            body: jsonEncode({
              'fcmToken': fcmToken,
              'appVersion': appVersionCode.toString(),
              'lang': prefs.getString('selected_lang') ?? 'en',
              'vehicleId': prefs.getString('selected_vehicle') ?? '2w',
              'selectedApps':
                  prefs.getString('selected_apps') ?? 'porter,rapido,ola,uber',
              'city': selectedCity.isNotEmpty
                  ? selectedCity
                  : (prefs.getString('selected_city') ?? ''),
            }),
          )
          .timeout(const Duration(seconds: 6));
    } catch (_) {}
  }

  static final RegExp _dashNoiseAddrRegex = RegExp(
    r"\b(?:available orders|accept and earn|accept & earn|today'?s earning|todays earning|ledger balance|low balance recharge now|noticeboard|view profile|go offline|go online)\b",
    caseSensitive: false,
  );

  static String sanitizeOrderAddress(String raw) {
    if (raw.trim().isEmpty) return '';
    return raw
        .replaceAll(_dashNoiseAddrRegex, '')
        .split(',')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .join(', ');
  }

  static Map<String, dynamic> _normalizeOrderMap(Map<String, dynamic> m) {
    if (m.containsKey('pickupAddress')) {
      m['pickupAddress'] = sanitizeOrderAddress(
        (m['pickupAddress'] ?? '').toString(),
      );
    }
    if (m.containsKey('pickup_address')) {
      m['pickup_address'] = sanitizeOrderAddress(
        (m['pickup_address'] ?? '').toString(),
      );
    }
    if (m.containsKey('dropAddress')) {
      m['dropAddress'] = sanitizeOrderAddress(
        (m['dropAddress'] ?? '').toString(),
      );
    }
    if (m.containsKey('drop_address')) {
      m['drop_address'] = sanitizeOrderAddress(
        (m['drop_address'] ?? '').toString(),
      );
    }
    return m;
  }

  static bool isAcceptedOrderMap(Map<String, dynamic> o) {
    final action = (o['action'] ?? 'ACCEPTED').toString().trim().toUpperCase();
    if (action != 'ACCEPTED') return false;
    final logText = (o['logText'] ?? o['log_text'] ?? '')
        .toString()
        .toUpperCase();
    if (logText.contains('WAIT:') ||
        logText.contains('SKIP:') ||
        logText.contains('RETRY:') ||
        logText.contains('BLOCKED:') ||
        logText.contains('DIAG:')) {
      return false;
    }
    final platform = (o['platform'] ?? '').toString().trim().toLowerCase();
    final subType = (o['subType'] ?? o['sub_type'] ?? '')
        .toString()
        .trim()
        .toUpperCase();
    final pick = (o['pickupAddress'] ?? o['pickup_address'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (platform == 'uber' &&
        (subType.startsWith('OCR') ||
            logText.contains('[OCR |') ||
            pick == 'close')) {
      return false;
    }
    return true;
  }

  Future<List<Map<String, dynamic>>> fetchMyOrders() async {
    if (backendUrl.isEmpty || (backendJwt ?? '').isEmpty) return driverOrders;
    try {
      final resp = await http
          .get(
            Uri.parse('$backendUrl/api/driver/orders'),
            headers: _driverHeaders(),
          )
          .timeout(const Duration(seconds: 10));
      if (await _handlePossibleDeviceKick(resp)) return driverOrders;
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final data = Map<String, dynamic>.from(jsonDecode(resp.body));
        final list = data['orders'];
        if (list is List) {
          driverOrders = list
              .whereType<Map>()
              .map((e) => _normalizeOrderMap(Map<String, dynamic>.from(e)))
              .where(isAcceptedOrderMap)
              .toList();
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('driver_orders_json', jsonEncode(driverOrders));
          onStateChanged?.call();
        }
      }
    } catch (_) {}
    return driverOrders;
  }

  Future<void> syncStatsToBackend() async {
    if (backendUrl.isEmpty || (backendJwt ?? '').isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final totalAccepted =
          int.tryParse(prefs.getString('total_accepted') ?? '0') ?? 0;
      final rawOrders = prefs.getString('accepted_orders') ?? '[]';
      final orderEvents = <Map<String, dynamic>>[];
      final seenKeys = <String>{};

      try {
        final parsedOrders = jsonDecode(rawOrders);
        if (parsedOrders is List) {
          for (final item in parsedOrders.take(30)) {
            if (item is Map) {
              final m = _normalizeOrderMap(Map<String, dynamic>.from(item));
              if (!isAcceptedOrderMap(m)) continue;
              final cid = (m['clientEventId'] ?? '').toString().trim();
              final lt = (m['logText'] ?? '').toString().trim();
              final dedupKey = cid.isNotEmpty ? cid : lt;
              if (dedupKey.isNotEmpty && !seenKeys.add(dedupKey)) continue;
              orderEvents.add(m);
            }
          }
        }
      } catch (_) {}

      final health = await fetchDeviceHealthInfo();
      final resp = await http
          .post(
            Uri.parse('$backendUrl/api/driver/sync'),
            headers: _driverHeaders(jsonBody: true),
            body: jsonEncode({
              'vehicleId': prefs.getString('selected_vehicle') ?? '2w',
              'selectedApps':
                  prefs.getString('selected_apps') ?? 'porter,rapido,ola,uber',
              'lang': prefs.getString('selected_lang') ?? 'en',
              'appVersion': appVersionCode.toString(),
              'totalAccepted': totalAccepted,
              'orderEvents': orderEvents,
              'city': selectedCity.isNotEmpty
                  ? selectedCity
                  : (prefs.getString('selected_city') ?? ''),
              if (deviceBrand.isNotEmpty) 'deviceBrand': deviceBrand,
              if (deviceModel.isNotEmpty) 'deviceModel': deviceModel,
              if (androidVersion.isNotEmpty) 'androidVersion': androidVersion,
              if (health.containsKey('batteryOk'))
                'batteryOk': health['batteryOk'] == true,
              if (health.containsKey('overlayOk'))
                'overlayOk': health['overlayOk'] == true,
            }),
          )
          .timeout(const Duration(seconds: 7));

      if (await _handlePossibleDeviceKick(resp)) return;
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final data = Map<String, dynamic>.from(jsonDecode(resp.body));
        await applyRemoteBundle(data);
        lastSyncAt = DateTime.now();
        onStateChanged?.call();
      }
      await _reportHealthSnapshotIfNeeded(prefs, health);
    } catch (_) {}
  }

  Future<void> _reportHealthSnapshotIfNeeded(
    SharedPreferences prefs,
    Map<String, dynamic> health,
  ) async {
    try {
      final accSet = health['accessibilitySettingEnabled'] == true;
      final accLive = health['accessibilityConnected'] == true;
      final hudPaused = prefs.getBool('hud_paused') ?? false;
      final uOn = prefs.getBool('uber_enabled') ?? false;
      final uMoto = prefs.getBool('uber_sub_0') ?? true;
      final uParcel = prefs.getBool('uber_sub_1') ?? true;
      final uMinFare = prefs.getBool('uber_min_fare_enabled') ?? true;
      final snap =
          'accSet=$accSet accLive=$accLive hudPaused=$hudPaused uber=$uOn moto=$uMoto parcel=$uParcel minFare=$uMinFare';
      final now = DateTime.now();
      final changed = snap != _lastDiagSnapshot;
      final periodicStale =
          _lastDiagSnapshotAt == null ||
          now.difference(_lastDiagSnapshotAt!).inSeconds >= 90;
      if (!changed && (!periodicStale || accLive)) return;
      _lastDiagSnapshot = snap;
      _lastDiagSnapshotAt = now;
      await http
          .post(
            Uri.parse('$backendUrl/api/driver/diagnostic'),
            headers: _driverHeaders(jsonBody: true),
            body: jsonEncode({'entry': 'APP STATE [$snap]'}),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Future<String> downloadAndInstallApk(
    void Function(int progress) onProgress,
  ) async {
    final url = apkDownloadUrl;
    if (url.isEmpty) {
      return 'error:Update APK URL is not configured yet.';
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onApkDownloadProgress') {
        final pct = call.arguments is int
            ? call.arguments as int
            : int.tryParse('${call.arguments}') ?? -1;
        onProgress(pct);
      }
      return null;
    });
    try {
      final res = await _channel.invokeMethod<String>('downloadAndInstallApk', {
        'url': url,
      });
      return res ?? 'error:Unknown installer response';
    } on PlatformException catch (e) {
      return 'error:${e.message ?? e.code}';
    } catch (e) {
      return 'error:$e';
    } finally {
      _channel.setMethodCallHandler(null);
    }
  }

  Future<bool> openExternalUrl(String url) async {
    try {
      final res = await _channel.invokeMethod<dynamic>('openExternalUrl', {
        'url': url,
      });
      return res == true;
    } catch (_) {
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchSubscriptionPlans() async {
    if (backendUrl.isEmpty) return subscriptionPlans;
    try {
      final resp = await http
          .get(
            Uri.parse('$backendUrl/api/payment/plans'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final data = Map<String, dynamic>.from(jsonDecode(resp.body));
        final list = data['plans'];
        if (list is List) {
          subscriptionPlans = list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            'subscription_plans_json',
            jsonEncode(subscriptionPlans),
          );
          onStateChanged?.call();
        }
      }
    } catch (_) {}
    return subscriptionPlans;
  }

  Future<Map<String, dynamic>> validateCoupon({
    required String code,
    required String planCode,
  }) async {
    if (backendUrl.isEmpty || (backendJwt ?? '').isEmpty) {
      return {'ok': false, 'error': 'Please sign in with Google first.'};
    }
    try {
      final resp = await http
          .post(
            Uri.parse('$backendUrl/api/driver/coupons/validate'),
            headers: _driverHeaders(jsonBody: true),
            body: jsonEncode({
              'code': code.trim().toUpperCase(),
              'planCode': planCode.trim().toLowerCase(),
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (await _handlePossibleDeviceKick(resp)) {
        return {
          'ok': false,
          'error': sessionReplacedNotice ?? 'Session replaced',
        };
      }
      final decoded = jsonDecode(resp.body);
      final data = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
      if (resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          data['ok'] == true) {
        return data;
      }
      return {
        'ok': false,
        'error': (data['message'] ?? data['error'] ?? 'Invalid coupon')
            .toString(),
      };
    } catch (e) {
      return {'ok': false, 'error': 'Coupon check failed: $e'};
    }
  }

  Future<Map<String, dynamic>> createPaymentOrder({
    required String planCode,
    String? customerMobile,
    String? couponCode,
  }) async {
    if (backendUrl.isEmpty) {
      return {'ok': false, 'error': 'Backend URL not configured.'};
    }
    if ((backendJwt ?? '').isEmpty) {
      return {'ok': false, 'error': 'Please sign in with Google first.'};
    }
    try {
      final resp = await http
          .post(
            Uri.parse('$backendUrl/api/payment/create'),
            headers: _driverHeaders(jsonBody: true),
            body: jsonEncode({
              'planCode': planCode,
              if ((customerMobile ?? '').trim().isNotEmpty)
                'customerMobile': customerMobile!.trim(),
              if ((couponCode ?? '').trim().isNotEmpty)
                'couponCode': couponCode!.trim().toUpperCase(),
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (await _handlePossibleDeviceKick(resp)) {
        return {
          'ok': false,
          'error': sessionReplacedNotice ?? 'Session replaced',
        };
      }
      final decoded = jsonDecode(resp.body);
      final data = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
      if (resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          data['ok'] == true) {
        return data;
      }
      return {
        'ok': false,
        'error':
            data['message'] ??
            data['error'] ??
            'Could not create payment order.',
      };
    } catch (e) {
      return {'ok': false, 'error': 'Payment request failed: $e'};
    }
  }

  Future<Map<String, dynamic>> checkPaymentStatus(String clientTxnId) async {
    if (backendUrl.isEmpty || (backendJwt ?? '').isEmpty) {
      return {'ok': false, 'error': 'Not signed in'};
    }
    try {
      final resp = await http
          .get(
            Uri.parse('$backendUrl/api/payment/status/$clientTxnId'),
            headers: _driverHeaders(),
          )
          .timeout(const Duration(seconds: 12));
      if (await _handlePossibleDeviceKick(resp)) {
        return {
          'ok': false,
          'error': sessionReplacedNotice ?? 'Session replaced',
        };
      }
      final decoded = jsonDecode(resp.body);
      final data = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        if (data['user'] is Map || data['access'] is Map) {
          await applyRemoteBundle(data);
          onStateChanged?.call();
        }
        return data;
      }
      return {'ok': false, 'error': data['message'] ?? 'Status check failed'};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  Future<List<Map<String, dynamic>>> fetchMyPayments() async {
    if (backendUrl.isEmpty || (backendJwt ?? '').isEmpty) return [];
    try {
      final resp = await http
          .get(
            Uri.parse('$backendUrl/api/payment/my-payments'),
            headers: _driverHeaders(),
          )
          .timeout(const Duration(seconds: 8));
      if (await _handlePossibleDeviceKick(resp)) return [];
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final data = Map<String, dynamic>.from(jsonDecode(resp.body));
        final list = data['payments'];
        if (list is List) {
          return list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }

  Future<void> setSelectedCity(String city) async {
    final clean = city.trim();
    selectedCity = clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('selected_city', clean);
    if (remoteUser != null) {
      remoteUser = {...remoteUser!, 'city': clean};
      await prefs.setString('remote_user_json', jsonEncode(remoteUser));
    }
    onStateChanged?.call();
    await syncStatsToBackend();
  }

  Future<Map<String, dynamic>> submitOnboarding({
    required String displayName,
    required String mobile,
    required String photoBase64,
    String? referralCode,
    String? city,
    bool livenessVerified = false,
    String livenessMethod = '',
  }) async {
    if (backendUrl.isEmpty || (backendJwt ?? '').isEmpty) {
      return {'ok': false, 'error': 'Please sign in first.'};
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final effectiveCity = (city ?? '').trim().isNotEmpty
          ? city!.trim()
          : (selectedCity.isNotEmpty
                ? selectedCity
                : (prefs.getString('selected_city') ?? ''));
      if (effectiveCity.isNotEmpty) {
        selectedCity = effectiveCity;
        await prefs.setString('selected_city', effectiveCity);
      }
      final resp = await http
          .post(
            Uri.parse('$backendUrl/api/driver/onboarding'),
            headers: _driverHeaders(jsonBody: true),
            body: jsonEncode({
              'displayName': displayName.trim(),
              'mobile': mobile.trim(),
              'photoBase64': photoBase64,
              'livenessVerified': livenessVerified,
              if (livenessMethod.isNotEmpty) 'livenessMethod': livenessMethod,
              if ((referralCode ?? '').trim().isNotEmpty)
                'referralCode': referralCode!.trim(),
              if (effectiveCity.isNotEmpty) 'city': effectiveCity,
            }),
          )
          .timeout(const Duration(seconds: 25));
      final data = Map<String, dynamic>.from(jsonDecode(resp.body));
      if (resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          data['ok'] == true) {
        await applyRemoteBundle(data);
        await refreshBootstrap();
        onStateChanged?.call();
        return {'ok': true};
      }
      return {
        'ok': false,
        'error': (data['message'] ?? data['error'] ?? 'Save failed').toString(),
      };
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> reuploadSelfiePhoto(
    String photoBase64, {
    bool livenessVerified = false,
    String livenessMethod = '',
  }) async {
    if (backendUrl.isEmpty || (backendJwt ?? '').isEmpty) {
      return {'ok': false, 'error': 'Not signed in'};
    }
    try {
      final resp = await http
          .post(
            Uri.parse('$backendUrl/api/driver/reupload-photo'),
            headers: _driverHeaders(jsonBody: true),
            body: jsonEncode({
              'photoBase64': photoBase64,
              'livenessVerified': livenessVerified,
              if (livenessMethod.isNotEmpty) 'livenessMethod': livenessMethod,
            }),
          )
          .timeout(const Duration(seconds: 25));
      final data = Map<String, dynamic>.from(jsonDecode(resp.body));
      if (resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          data['ok'] == true) {
        await applyRemoteBundle(data);
        await refreshBootstrap();
        onStateChanged?.call();
        return {'ok': true};
      }
      return {
        'ok': false,
        'error': (data['message'] ?? 'Upload failed').toString(),
      };
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> redeemActivationKey(String code) async {
    if (backendUrl.isEmpty || (backendJwt ?? '').isEmpty) {
      return {'ok': false, 'error': 'Please sign in with Google first.'};
    }
    try {
      final resp = await http
          .post(
            Uri.parse('$backendUrl/api/driver/redeem-key'),
            headers: _driverHeaders(jsonBody: true),
            body: jsonEncode({'code': code.trim().toUpperCase()}),
          )
          .timeout(const Duration(seconds: 12));
      final data = Map<String, dynamic>.from(jsonDecode(resp.body));
      if (resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          data['ok'] == true) {
        await applyRemoteBundle(data);
        await refreshBootstrap();
        onStateChanged?.call();
        return data;
      }
      return {
        'ok': false,
        'error': (data['message'] ?? data['error'] ?? 'Invalid key').toString(),
      };
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> fetchReferralInfo() async {
    if (backendUrl.isEmpty || (backendJwt ?? '').isEmpty) return {};
    try {
      final resp = await http
          .get(
            Uri.parse('$backendUrl/api/driver/referral'),
            headers: _driverHeaders(),
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        return Map<String, dynamic>.from(jsonDecode(resp.body));
      }
    } catch (_) {}
    return {};
  }

  Future<List<Map<String, dynamic>>> fetchMyTickets() async {
    if (backendUrl.isEmpty || (backendJwt ?? '').isEmpty) return [];
    try {
      final resp = await http
          .get(
            Uri.parse('$backendUrl/api/driver/tickets'),
            headers: _driverHeaders(),
          )
          .timeout(const Duration(seconds: 10));
      if (await _handlePossibleDeviceKick(resp)) return [];
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final data = Map<String, dynamic>.from(jsonDecode(resp.body));
        final list = data['tickets'];
        if (list is List) {
          return list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }

  Future<Map<String, dynamic>> createSupportTicket({
    required String category,
    required String subject,
    required String message,
  }) async {
    if (backendUrl.isEmpty || (backendJwt ?? '').isEmpty) {
      return {'ok': false, 'error': 'Please sign in with Google first.'};
    }
    try {
      final resp = await http
          .post(
            Uri.parse('$backendUrl/api/driver/tickets'),
            headers: _driverHeaders(jsonBody: true),
            body: jsonEncode({
              'category': category,
              'subject': subject,
              'message': message,
            }),
          )
          .timeout(const Duration(seconds: 15));
      Map<String, dynamic> data = {};
      try {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map) data = Map<String, dynamic>.from(decoded);
      } catch (_) {}
      if (resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          data['ok'] == true) {
        return data;
      }
      return {
        'ok': false,
        'error':
            (data['message'] ??
                    data['error'] ??
                    'Server error (${resp.statusCode})')
                .toString(),
      };
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> replySupportTicket(
    int ticketId,
    String message,
  ) async {
    if (backendUrl.isEmpty || (backendJwt ?? '').isEmpty) {
      return {'ok': false, 'error': 'Please sign in first.'};
    }
    try {
      final resp = await http
          .post(
            Uri.parse('$backendUrl/api/driver/tickets/$ticketId/reply'),
            headers: _driverHeaders(jsonBody: true),
            body: jsonEncode({'message': message}),
          )
          .timeout(const Duration(seconds: 12));
      Map<String, dynamic> data = {};
      try {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map) data = Map<String, dynamic>.from(decoded);
      } catch (_) {}
      if (resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          data['ok'] == true) {
        return data;
      }
      return {
        'ok': false,
        'error':
            (data['message'] ??
                    data['error'] ??
                    'Reply failed (${resp.statusCode})')
                .toString(),
      };
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  Future<List<Map<String, dynamic>>> suggestLocations(
    String query, {
    String platform = '',
  }) async {
    if (backendUrl.isEmpty || query.trim().length < 2) return [];
    try {
      final uri = Uri.parse('$backendUrl/api/locations/suggest').replace(
        queryParameters: {
          'q': query.trim(),
          if (driverCity.isNotEmpty) 'city': driverCity,
          if (platform.isNotEmpty) 'platform': platform,
        },
      );
      final resp = await http
          .get(uri, headers: _driverHeaders())
          .timeout(const Duration(seconds: 9));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final data = Map<String, dynamic>.from(jsonDecode(resp.body));
        final list = data['suggestions'];
        if (list is List) {
          return list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }

  Future<Map<String, dynamic>> expandNearbyLocations({
    required double lat,
    required double lng,
    required double radiusKm,
    String name = '',
    String platform = '',
  }) async {
    if (backendUrl.isEmpty) {
      return {'ok': false, 'error': 'Backend URL not configured'};
    }
    try {
      final uri = Uri.parse('$backendUrl/api/locations/nearby').replace(
        queryParameters: {
          'lat': lat.toString(),
          'lng': lng.toString(),
          'radiusKm': radiusKm.toString(),
          if (driverCity.isNotEmpty) 'city': driverCity,
          if (name.trim().isNotEmpty) 'name': name.trim(),
          if (platform.isNotEmpty) 'platform': platform,
        },
      );
      final resp = await http
          .get(uri, headers: _driverHeaders())
          .timeout(const Duration(seconds: 12));
      final data = Map<String, dynamic>.from(jsonDecode(resp.body));
      if (resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          data['ok'] == true) {
        return data;
      }
      return {
        'ok': false,
        'error':
            (data['message'] ?? data['error'] ?? 'Could not load nearby areas')
                .toString(),
      };
    } catch (e) {
      return {'ok': false, 'error': 'Location service busy: $e'};
    }
  }

  Future<Map<String, dynamic>> fetchOsmHubs({
    required String category,
    double? lat,
    double? lng,
    double radiusKm = 12,
    String platform = '',
  }) async {
    if (backendUrl.isEmpty) {
      return {'ok': false, 'error': 'Backend URL not configured'};
    }
    try {
      final uri = Uri.parse('$backendUrl/api/locations/hubs').replace(
        queryParameters: {
          'category': category,
          'radiusKm': radiusKm.toString(),
          if (driverCity.isNotEmpty) 'city': driverCity,
          if (lat != null) 'lat': lat.toString(),
          if (lng != null) 'lng': lng.toString(),
          if (platform.isNotEmpty) 'platform': platform,
        },
      );
      final resp = await http
          .get(uri, headers: _driverHeaders())
          .timeout(const Duration(seconds: 12));
      final data = Map<String, dynamic>.from(jsonDecode(resp.body));
      if (resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          data['ok'] == true) {
        return data;
      }
      return {
        'ok': false,
        'error': (data['message'] ?? data['error'] ?? 'Could not load hubs')
            .toString(),
      };
    } catch (e) {
      return {'ok': false, 'error': 'Hub lookup busy: $e'};
    }
  }

  Future<Map<String, dynamic>> getCurrentGpsLocation() async {
    try {
      final res = await _channel.invokeMethod<dynamic>('getCurrentGpsLocation');
      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
    return {'ok': false, 'error': 'unavailable'};
  }

  Future<bool> openLocationSettings() async {
    try {
      final res = await _channel.invokeMethod<dynamic>('openLocationSettings');
      return res == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> reverseGeocode(double lat, double lng) async {
    if (backendUrl.isEmpty) return null;
    try {
      final uri = Uri.parse('$backendUrl/api/locations/reverse').replace(
        queryParameters: {'lat': lat.toString(), 'lng': lng.toString()},
      );
      final resp = await http
          .get(uri, headers: _driverHeaders())
          .timeout(const Duration(seconds: 9));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final data = Map<String, dynamic>.from(jsonDecode(resp.body));
        if (data['ok'] == true && data['location'] is Map) {
          return Map<String, dynamic>.from(data['location']);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>> fetchDemandHotspots({
    double? lat,
    double? lng,
    String? label,
    double radiusKm = 8,
  }) async {
    if (backendUrl.isEmpty) {
      return {'ok': false, 'error': 'Backend URL not configured'};
    }
    try {
      final uri = Uri.parse('$backendUrl/api/locations/hotspots').replace(
        queryParameters: {
          'radiusKm': radiusKm.toString(),
          if (driverCity.isNotEmpty) 'city': driverCity,
          if (label != null && label.trim().isNotEmpty) 'label': label.trim(),
          if (lat != null) 'lat': lat.toString(),
          if (lng != null) 'lng': lng.toString(),
        },
      );
      final resp = await http
          .get(uri, headers: _driverHeaders())
          .timeout(const Duration(seconds: 12));
      final data = Map<String, dynamic>.from(jsonDecode(resp.body));
      if (resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          data['ok'] == true) {
        return data;
      }
      return {
        'ok': false,
        'error': (data['message'] ?? data['error'] ?? 'Could not load hotspots')
            .toString(),
      };
    } catch (e) {
      return {'ok': false, 'error': 'Hotspot lookup busy: $e'};
    }
  }

  Future<List<Map<String, dynamic>>> fetchCityPresetPacks({
    String platform = '',
  }) async {
    if (backendUrl.isEmpty) return [];
    try {
      final uri = Uri.parse('$backendUrl/api/locations/packs').replace(
        queryParameters: {
          if (driverCity.isNotEmpty) 'city': driverCity,
          if (platform.isNotEmpty) 'platform': platform,
        },
      );
      final resp = await http
          .get(uri, headers: _driverHeaders())
          .timeout(const Duration(seconds: 9));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final data = Map<String, dynamic>.from(jsonDecode(resp.body));
        final list = data['packs'];
        if (list is List) {
          return list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }
}
