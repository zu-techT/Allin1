import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'admin_api.dart';

const MethodChannel _adminAlertChannel = MethodChannel(
  'com.autoaccept.ridovexa_admin/alerts',
);
final ValueNotifier<int> _adminApkProgress = ValueNotifier<int>(-1);
bool _adminUpdateDialogOpen = false;

Future<void> _maybeCheckAdminAppUpdate(
  BuildContext context, {
  bool manual = false,
}) async {
  if (_adminUpdateDialogOpen || !context.mounted) return;
  try {
    final curCodeRaw = await _adminAlertChannel.invokeMethod<dynamic>(
      'getAppVersionCode',
    );
    final curCode = curCodeRaw is int
        ? curCodeRaw
        : int.tryParse('$curCodeRaw') ?? 1;
    final curName =
        (await _adminAlertChannel.invokeMethod<String>('getAppVersionName')) ??
        '1.0.0';
    final ver = await AdminApi.instance.getAdminVersion();
    if (!context.mounted) return;
    final latestCode =
        int.tryParse('${ver['latest_admin_version_code'] ?? 1}') ?? 1;
    final minCode = int.tryParse('${ver['min_admin_version_code'] ?? 1}') ?? 1;
    final latestName = (ver['latest_admin_version_name'] ?? '1.0.0').toString();
    final apkUrl = (ver['admin_apk_download_url'] ?? '').toString().trim();
    final forceUpdate = ver['admin_force_update'] == true || curCode < minCode;

    if (latestCode <= curCode || apkUrl.isEmpty) {
      if (manual && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'RIDOVEXA Admin v$curName ($curCode) is already up to date ✓',
            ),
          ),
        );
      }
      return;
    }

    _adminUpdateDialogOpen = true;
    bool downloading = false;
    String? errMsg;
    await showDialog<void>(
      context: context,
      barrierDismissible: !forceUpdate,
      builder: (dCtx) {
        return PopScope(
          canPop: !forceUpdate,
          child: StatefulBuilder(
            builder: (ctx, setDlg) {
              return AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                title: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: orangeAccent.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.system_update_rounded,
                        color: orangeAccent,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        forceUpdate
                            ? 'Mandatory Admin Update'
                            : 'Admin Update Available',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: navyDark,
                        ),
                      ),
                    ),
                  ],
                ),
                content: ValueListenableBuilder<int>(
                  valueListenable: _adminApkProgress,
                  builder: (_, pct, __) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'New RIDOVEXA Admin v$latestName (Build $latestCode) is live.\nCurrent version: v$curName (Build $curCode)',
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: navyDark,
                          ),
                        ),
                        if (downloading) ...[
                          const SizedBox(height: 14),
                          LinearProgressIndicator(
                            value: pct > 0
                                ? (pct / 100.0).clamp(0.0, 1.0)
                                : null,
                            color: orangeAccent,
                            backgroundColor: const Color(0xFFE5E7EB),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            pct >= 0
                                ? 'Downloading Admin APK... $pct%'
                                : 'Connecting to GitHub Release...',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF4B5563),
                            ),
                          ),
                        ],
                        if ((errMsg ?? '').isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            errMsg!,
                            style: const TextStyle(
                              color: Colors.red,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
                actions: [
                  if (!forceUpdate && !downloading)
                    TextButton(
                      onPressed: () => Navigator.pop(dCtx),
                      child: const Text('Later'),
                    ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: orangeAccent,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: downloading
                        ? null
                        : () async {
                            setDlg(() {
                              downloading = true;
                              errMsg = null;
                            });
                            _adminApkProgress.value = 0;
                            try {
                              final res = await _adminAlertChannel
                                  .invokeMethod<String>(
                                    'downloadAndInstallApk',
                                    {'url': apkUrl},
                                  );
                              if (!dCtx.mounted) return;
                              setDlg(() => downloading = false);
                              if (res == 'needs_permission') {
                                setDlg(
                                  () => errMsg = 'Allow "Install unknown apps" in Settings, then tap Update Now again.',
                                );
                              } else if (res != 'started') {
                                setDlg(
                                  () => errMsg = (res ?? 'Update failed')
                                      .replaceFirst('error:', ''),
                                );
                              } else if (!forceUpdate && dCtx.mounted) {
                                Navigator.pop(dCtx);
                              }
                            } catch (e) {
                              if (dCtx.mounted) {
                                setDlg(() {
                                  downloading = false;
                                  errMsg = e.toString();
                                });
                              }
                            }
                          },
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text(
                      downloading ? 'Installing...' : 'Update Now',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  } catch (_) {
  } finally {
    _adminUpdateDialogOpen = false;
  }
}

const Color navyDark = Color(0xFF162B49);
const Color orangeAccent = Color(0xFFF47B1E);
const Color bgCream = Color(0xFFF6F5F0);
const Color greenActive = Color(0xFF3FA438);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const RidovexaAdminApp());
}

class RidovexaAdminApp extends StatelessWidget {
  const RidovexaAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RIDOVEXA Admin',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: bgCream,
        colorScheme: ColorScheme.fromSeed(
          seedColor: navyDark,
          primary: navyDark,
          secondary: orangeAccent,
          surface: Colors.white,
        ),
      ),
      home: const _AdminGate(),
    );
  }
}

class _RidovexaLogoBadge extends StatelessWidget {
  final double size;
  const _RidovexaLogoBadge({this.size = 44});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: orangeAccent, width: 2),
        boxShadow: [
          BoxShadow(
            color: navyDark.withOpacity(0.18),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipOval(
        child: Image.asset('assets/ridovexa_admin_logo.jpg', fit: BoxFit.cover),
      ),
    );
  }
}

class _RidovexaWordmark extends StatelessWidget {
  final double fontSize;
  final bool onDark;
  const _RidovexaWordmark({this.fontSize = 18, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final baseColor = onDark ? Colors.white : navyDark;
    return RichText(
      text: TextSpan(
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.7,
        ),
        children: [
          TextSpan(
            text: 'RIDOVE',
            style: TextStyle(color: baseColor),
          ),
          const TextSpan(
            text: 'X',
            style: TextStyle(color: orangeAccent),
          ),
          TextSpan(
            text: 'A ',
            style: TextStyle(color: baseColor),
          ),
          TextSpan(
            text: 'ADMIN',
            style: TextStyle(
              color: orangeAccent,
              fontSize: fontSize * 0.72,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminGate extends StatefulWidget {
  const _AdminGate();

  @override
  State<_AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<_AdminGate> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    await AdminApi.instance.init();
    if (mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(
        backgroundColor: navyDark,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _RidovexaLogoBadge(size: 84),
              SizedBox(height: 16),
              _RidovexaWordmark(fontSize: 22, onDark: true),
              SizedBox(height: 20),
              CircularProgressIndicator(color: orangeAccent),
            ],
          ),
        ),
      );
    }

    if (!AdminApi.instance.isLoggedIn) {
      return _AdminLoginScreen(onLoggedIn: () => setState(() {}));
    }

    return _AdminShellScreen(onLoggedOut: () => setState(() {}));
  }
}

// ── Login Screen ─────────────────────────────────────────────────────────────

class _AdminLoginScreen extends StatefulWidget {
  final VoidCallback onLoggedIn;
  const _AdminLoginScreen({required this.onLoggedIn});

  @override
  State<_AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<_AdminLoginScreen> {
  final _emailCtrl = TextEditingController(text: 'admin@ridovexa.com');
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _adminAlertChannel.setMethodCallHandler((call) async {
      if (call.method == 'onApkDownloadProgress') {
        final pct = call.arguments is int
            ? call.arguments as int
            : int.tryParse('${call.arguments}') ?? -1;
        _adminApkProgress.value = pct;
      }
      return null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeCheckAdminAppUpdate(context);
    });
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AdminApi.instance.login(_emailCtrl.text, _passCtrl.text);
      if (mounted) widget.onLoggedIn();
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editServerUrl() async {
    final ctrl = TextEditingController(text: AdminApi.instance.baseUrl);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Server URL',
          style: TextStyle(fontWeight: FontWeight.w900, color: navyDark),
        ),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Railway Backend URL',
            hintText: 'https://allin1-production-66cf2f2e.up.railway.app',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: orangeAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              await AdminApi.instance.setBaseUrl(ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) setState(() {});
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: navyDark,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: orangeAccent.withOpacity(0.55),
                  width: 1.4,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.28),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      _RidovexaLogoBadge(size: 56),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _RidovexaWordmark(fontSize: 20),
                            SizedBox(height: 2),
                            Text(
                              'Live Control Center',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF5E6D82),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: 'Admin Email',
                      prefixIcon: const Icon(
                        Icons.email_outlined,
                        color: orangeAccent,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passCtrl,
                    obscureText: _obscure,
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(
                        Icons.lock_outline_rounded,
                        color: orangeAccent,
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscure
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: Color(0xFFB91C1C),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: orangeAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _loading ? null : _submit,
                    child: _loading
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Sign In to Admin App',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _editServerUrl,
                    icon: const Icon(
                      Icons.dns_rounded,
                      size: 16,
                      color: Color(0xFF6B7280),
                    ),
                    label: Text(
                      AdminApi.instance.baseUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Main Admin Shell ─────────────────────────────────────────────────────────

class _AdminShellScreen extends StatefulWidget {
  final VoidCallback onLoggedOut;
  const _AdminShellScreen({required this.onLoggedOut});

  @override
  State<_AdminShellScreen> createState() => _AdminShellScreenState();
}

class _AdminShellScreenState extends State<_AdminShellScreen> {
  int _navIdx = 0;
  int _plansPaySubTab = 0; // 0 = Plans, 1 = Payments
  int _controlSubTab = 0; // 0 = OTA, 1 = Rules, 2 = Push, 3 = Orders

  bool _loading = true;
  String? _loadError;

  Map<String, dynamic> _overview = {};
  List<Map<String, dynamic>> _users = [];
  Map<String, dynamic> _config = {};
  List<Map<String, dynamic>> _rules = [];
  List<Map<String, dynamic>> _notifications = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _plans = [];
  Map<String, dynamic> _planCounts = {};
  bool _ekqrConfigured = false;
  bool _eaglePayConfigured = false;
  String _activeGateway = 'eaglepay';
  List<Map<String, dynamic>> _payments = [];
  Map<String, dynamic> _paymentStats = {};
  List<Map<String, dynamic>> _keys = [];
  Map<String, dynamic> _referralsData = {};
  List<Map<String, dynamic>> _tickets = [];
  List<Map<String, dynamic>> _cities = [];
  List<Map<String, dynamic>> _adminAlerts = [];
  List<Map<String, dynamic>> _coupons = [];
  Map<String, dynamic> _reminderStatus = {};
  int _unreadAlertCount = 0;
  int _lastNotifiedAlertId = 0;

  // Filters
  String _driverSearch = '';
  String _driverFilter = 'all';
  String _paymentFilter = 'all';
  Timer? _clockTimer;
  Timer? _alertPollTimer;

  @override
  void initState() {
    super.initState();
    _initNativeAlertListener();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeCheckAdminAppUpdate(context);
    });
    _loadAll();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _navIdx == 1 && _users.isNotEmpty) {
        setState(() {});
      }
    });
    _alertPollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      _pollAdminAlerts();
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _alertPollTimer?.cancel();
    super.dispose();
  }

  void _initNativeAlertListener() {
    _adminAlertChannel.setMethodCallHandler((call) async {
      if (call.method == 'onApkDownloadProgress') {
        final pct = call.arguments is int
            ? call.arguments as int
            : int.tryParse('${call.arguments}') ?? -1;
        _adminApkProgress.value = pct;
      } else if (call.method == 'onAdminNotifTap' && call.arguments is String) {
        _handleNativeTapPayload(call.arguments as String);
      } else if (call.method == 'onAdminLiveAlert' &&
          call.arguments is String) {
        try {
          final decoded = jsonDecode(call.arguments as String);
          if (decoded is Map) {
            final alert = Map<String, dynamic>.from(decoded);
            final id = int.tryParse((alert['id'] ?? 0).toString()) ?? 0;
            if (id > _lastNotifiedAlertId) {
              _lastNotifiedAlertId = id;
              _toast(
                '🔔 ${alert['title'] ?? 'New Alert'}',
                actionLabel: 'OPEN',
                onAction: () => _handleAdminNotifAction(alert),
              );
              await _loadAll(silent: true);
            }
          }
        } catch (_) {}
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final raw = await _adminAlertChannel.invokeMethod<String>(
          'consumePendingNotifTap',
        );
        if (raw != null && raw.trim().isNotEmpty) {
          _handleNativeTapPayload(raw);
        }
      } catch (_) {}
    });
  }

  Future<void> _syncNativeAlertService() async {
    if (!AdminApi.instance.isLoggedIn) return;
    try {
      await _adminAlertChannel.invokeMethod('startAlertService', {
        'baseUrl': AdminApi.instance.baseUrl,
        'token': AdminApi.instance.token,
        'lastAlertId': _lastNotifiedAlertId,
      });
    } catch (_) {}
  }

  void _handleNativeTapPayload(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map) {
        _handleAdminNotifAction(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
  }

  Future<void> _pollAdminAlerts() async {
    if (!mounted || !AdminApi.instance.isLoggedIn) return;
    try {
      final res = await AdminApi.instance.getAdminNotifications();
      final list = _toMapList(res['notifications']);
      final unread = int.tryParse((res['unreadCount'] ?? 0).toString()) ?? 0;
      if (!mounted) return;

      final newest = list.isNotEmpty ? list.first : null;
      final newestId = newest != null
          ? (int.tryParse((newest['id'] ?? 0).toString()) ?? 0)
          : 0;

      if (_lastNotifiedAlertId > 0 &&
          newest != null &&
          newestId > _lastNotifiedAlertId &&
          newest['is_read'] != true) {
        final title = (newest['title'] ?? 'New Admin Alert').toString();
        final body = (newest['body'] ?? '').toString();
        try {
          await _adminAlertChannel.invokeMethod('showAdminNotification', {
            'id': newestId,
            'title': title,
            'body': body,
            'payload': jsonEncode(newest),
          });
        } catch (_) {}
        _toast(
          '🔔 $title',
          actionLabel: 'OPEN',
          onAction: () => _handleAdminNotifAction(newest),
        );
        await _loadAll(silent: true);
      }

      if (newestId > _lastNotifiedAlertId) {
        _lastNotifiedAlertId = newestId;
      }

      if (mounted) {
        setState(() {
          _adminAlerts = list;
          _unreadAlertCount = unread;
        });
      }
    } catch (_) {}
  }

  void _toast(
    String msg, {
    bool error = false,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: error ? const Color(0xFFC62828) : navyDark,
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: actionLabel != null ? 5 : 3),
          content: Text(
            msg,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          action: actionLabel != null && onAction != null
              ? SnackBarAction(
                  label: actionLabel,
                  textColor: orangeAccent,
                  onPressed: onAction,
                )
              : null,
        ),
      );
  }

  List<Map<String, dynamic>> _toMapList(dynamic raw) {
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _loadAll({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final api = AdminApi.instance;
      final results = await Future.wait([
        api.getOverview(),
        api.getUsers(),
        api.getConfig(),
        api.getRules(),
        api.getNotifications(),
        api.getOrders(limit: 100),
        api.getAdminPlans().catchError((_) => <String, dynamic>{}),
        api.getAdminPayments().catchError((_) => <String, dynamic>{}),
        api.getKeys().catchError((_) => <String, dynamic>{}),
        api.getReferrals().catchError((_) => <String, dynamic>{}),
        api.getTickets().catchError((_) => <String, dynamic>{}),
        api.getCities().catchError((_) => <String, dynamic>{}),
        api.getAdminNotifications().catchError((_) => <String, dynamic>{}),
        api.getCoupons().catchError((_) => <String, dynamic>{}),
        api.getReminderStatus().catchError((_) => <String, dynamic>{}),
      ]);

      if (!mounted) return;
      final loadedAlerts = _toMapList(results[12]['notifications']);
      final loadedUnread =
          int.tryParse((results[12]['unreadCount'] ?? 0).toString()) ?? 0;
      if (_lastNotifiedAlertId == 0 && loadedAlerts.isNotEmpty) {
        _lastNotifiedAlertId =
            int.tryParse((loadedAlerts.first['id'] ?? 0).toString()) ?? 0;
      }

      setState(() {
        _overview = results[0];
        _users = _toMapList(results[1]['users']);
        _config = results[2]['remoteConfig'] is Map
            ? Map<String, dynamic>.from(results[2]['remoteConfig'])
            : <String, dynamic>{};
        _rules = _toMapList(results[3]['platformRules']);
        _notifications = _toMapList(results[4]['notifications']);
        _orders = _toMapList(results[5]['orders']);
        _plans = _toMapList(results[6]['plans']);
        _planCounts = results[6]['subscriberCounts'] is Map
            ? Map<String, dynamic>.from(results[6]['subscriberCounts'])
            : <String, dynamic>{};
        _ekqrConfigured = results[6]['ekqrConfigured'] == true;
        _eaglePayConfigured = results[6]['eaglePayConfigured'] == true;
        _activeGateway =
            (results[6]['activeGateway'] ??
                    _config['payment_gateway'] ??
                    'eaglepay')
                .toString();
        _payments = _toMapList(results[7]['payments']);
        _paymentStats = results[7]['stats'] is Map
            ? Map<String, dynamic>.from(results[7]['stats'])
            : <String, dynamic>{};
        _keys = _toMapList(results[8]['keys']);
        _referralsData = results[9];
        _tickets = _toMapList(results[10]['tickets']);
        _cities = _toMapList(results[11]['cities']);
        _adminAlerts = loadedAlerts;
        _unreadAlertCount = loadedUnread;
        _coupons = results.length > 13
            ? _toMapList(results[13]['coupons'])
            : [];
        _reminderStatus = results.length > 14 ? results[14] : {};
        _loading = false;
      });
      final curVerCode =
          int.tryParse('${_config['latest_app_version_code'] ?? 1}') ?? 1;
      if (curVerCode < 39) {
        try {
          final updated = await api.updateConfig({
            'latest_app_version_code': 39,
            'latest_app_version_name': '1.4.26',
            'apk_download_url':
                (_config['apk_download_url'] ?? '').toString().trim().isNotEmpty
                ? _config['apk_download_url']
                : 'https://github.com/zu-techT/Allin1/releases/download/latest/RIDOVEXA-release.apk',
          });
          if (mounted && updated['remoteConfig'] is Map) {
            setState(() {
              _config = Map<String, dynamic>.from(updated['remoteConfig']);
            });
          }
        } catch (_) {}
      }
      _syncNativeAlertService();
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      if (!AdminApi.instance.isLoggedIn) {
        widget.onLoggedOut();
        return;
      }
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = msg;
        });
      }
    }
  }

  String _fmtDate(dynamic raw) {
    if (raw == null) return '—';
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return raw.toString();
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
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} $hh:$mm';
  }

  String _fmtLiveCountdown(dynamic rawExp) {
    if (rawExp == null) return '';
    final dt = DateTime.tryParse(rawExp.toString())?.toLocal();
    if (dt == null) return '';
    final diff = dt.difference(DateTime.now());
    if (diff.inSeconds <= 0) return 'EXPIRED';
    final d = diff.inDays;
    final h = (diff.inHours % 24).toString().padLeft(2, '0');
    final m = (diff.inMinutes % 60).toString().padLeft(2, '0');
    final s = (diff.inSeconds % 60).toString().padLeft(2, '0');
    return d > 0 ? '⏳ ${d}d ${h}h ${m}m ${s}s' : '⚠️ ${h}h ${m}m ${s}s';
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
              child: _loading && _overview.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(color: orangeAccent),
                    )
                  : _loadError != null && _overview.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.cloud_off_rounded,
                              color: orangeAccent,
                              size: 44,
                            ),
                            const SizedBox(height: 10),
                            Text(_loadError!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: navyDark,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: _loadAll,
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : IndexedStack(
                      index: _navIdx,
                      children: [
                        _buildOverviewTab(),
                        _buildDriversTab(),
                        _buildPlansPaymentsTab(),
                        _buildControlTab(),
                      ],
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildTopHeader() {
    final dbOk = _overview['dbReady'] == true;
    final fbOk = _overview['firebaseReady'] == true;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          const _RidovexaLogoBadge(size: 40),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _RidovexaWordmark(fontSize: 17),
                Row(
                  children: [
                    _statusDotPill('DB', dbOk),
                    const SizedBox(width: 5),
                    _statusDotPill('FCM', fbOk),
                    const SizedBox(width: 5),
                    _statusDotPill('Eagle', _eaglePayConfigured),
                    const SizedBox(width: 5),
                    _statusDotPill('EkQR', _ekqrConfigured),
                  ],
                ),
              ],
            ),
          ),
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                tooltip: 'Alerts & Ticket Inbox',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                onPressed: _openAdminAlertsSheet,
                icon: Icon(
                  Icons.notifications_active_rounded,
                  color: _unreadAlertCount > 0 ? orangeAccent : navyDark,
                ),
              ),
              if (_unreadAlertCount > 0)
                Positioned(
                  right: 2,
                  top: 2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _unreadAlertCount > 99 ? '99+' : '$_unreadAlertCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Refresh',
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            onPressed: () async {
              await _loadAll();
              _toast('Refreshed live data');
            },
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: orangeAccent,
                    ),
                  )
                : const Icon(Icons.refresh_rounded, color: navyDark),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Logout',
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            onPressed: () async {
              try {
                await _adminAlertChannel.invokeMethod('stopAlertService');
              } catch (_) {}
              await AdminApi.instance.logout();
              widget.onLoggedOut();
            },
            icon: const Icon(Icons.logout_rounded, color: Colors.red),
          ),
        ],
      ),
    );
  }

  Widget _statusDotPill(String label, bool ok) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: ok ? const Color(0xFFE8F5E9) : const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 7, color: ok ? greenActive : orangeAccent),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w900,
              color: ok ? greenActive : const Color(0xFFE65100),
            ),
          ),
        ],
      ),
    );
  }

  // ── TAB 0: OVERVIEW ────────────────────────────────────────────────────────

  Widget _buildOverviewTab() {
    final st = _overview['stats'] is Map
        ? Map<String, dynamic>.from(_overview['stats'])
        : <String, dynamic>{};
    final plats = _toMapList(_overview['platformBreakdown']);
    final plans = _toMapList(_overview['planBreakdown']);
    final revenue = _paymentStats['total_revenue'] ?? 0;

    return RefreshIndicator(
      onRefresh: () => _loadAll(silent: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
        children: [
          // Hero Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: navyDark,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: orangeAccent.withOpacity(0.55)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TOTAL REVENUE',
                        style: TextStyle(
                          color: orangeAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '₹${num.tryParse(revenue.toString())?.toInt() ?? 0}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        '${_paymentStats['total_success'] ?? 0} successful • ${_paymentStats['total_pending'] ?? 0} pending',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: orangeAccent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => _openGrantPlanModal(''),
                  icon: const Icon(Icons.card_giftcard_rounded, size: 18),
                  label: const Text(
                    'Grant Plan',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.9,
            children: [
              _kpiCard(
                'Google Drivers',
                '${st['totalUsers'] ?? 0}',
                Icons.people_alt_rounded,
                navyDark,
              ),
              _kpiCard(
                'Active (24h)',
                '${st['active24h'] ?? 0}',
                Icons.bolt_rounded,
                greenActive,
              ),
              _kpiCard(
                'Total Accepted',
                '${st['totalAccepted'] ?? 0}',
                Icons.check_circle_rounded,
                orangeAccent,
              ),
              _kpiCard(
                'FCM Devices',
                '${st['fcmReadyUsers'] ?? 0}',
                Icons.notifications_active_rounded,
                navyDark,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _whiteCard(
            title: 'Orders by Platform',
            icon: Icons.bar_chart_rounded,
            child: plats.isEmpty
                ? const Text(
                    'No order events synced yet.',
                    style: TextStyle(color: Color(0xFF6B7280), fontSize: 12),
                  )
                : Column(
                    children: plats
                        .map(
                          (p) => _kvRow(
                            (p['platform'] ?? '').toString().toUpperCase(),
                            '${p['count'] ?? 0} orders',
                          ),
                        )
                        .toList(),
                  ),
          ),
          const SizedBox(height: 10),
          _whiteCard(
            title: 'Drivers by Plan',
            icon: Icons.workspace_premium_rounded,
            child: plans.isEmpty
                ? const Text(
                    'No drivers yet.',
                    style: TextStyle(color: Color(0xFF6B7280), fontSize: 12),
                  )
                : Column(
                    children: plans
                        .map(
                          (p) => _kvRow(
                            (p['plan'] ?? '').toString().toUpperCase(),
                            '${p['count'] ?? 0} users',
                          ),
                        )
                        .toList(),
                  ),
          ),
          const SizedBox(height: 10),
          _whiteCard(
            title: 'Recent Synced Orders',
            icon: Icons.receipt_long_rounded,
            child: _orders.isEmpty
                ? const Text(
                    'No orders synced yet.',
                    style: TextStyle(color: Color(0xFF6B7280), fontSize: 12),
                  )
                : Column(
                    children: _orders.take(8).map((o) {
                      return Container(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: Color(0xFFF1F0EC)),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: navyDark,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                (o['platform'] ?? '').toString().toUpperCase(),
                                style: const TextStyle(
                                  color: orangeAccent,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (o['display_name'] ??
                                            o['email'] ??
                                            'Driver')
                                        .toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                      color: navyDark,
                                    ),
                                  ),
                                  Text(
                                    (o['log_text'] ?? '').toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: Color(0xFF6B7280),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              _fmtDate(o['created_at']),
                              style: const TextStyle(
                                fontSize: 10,
                                color: Color(0xFF6B7280),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }

  // ── TAB 1: DRIVERS & PLANS ─────────────────────────────────────────────────

  Widget _buildDriversTab() {
    final filtered = _users.where((u) {
      final q = _driverSearch.toLowerCase();
      final matchSearch =
          q.isEmpty ||
          (u['email'] ?? '').toString().toLowerCase().contains(q) ||
          (u['display_name'] ?? '').toString().toLowerCase().contains(q) ||
          (u['city'] ?? '').toString().toLowerCase().contains(q) ||
          (u['mobile'] ?? '').toString().toLowerCase().contains(q);
      if (!matchSearch) return false;
      if (_driverFilter == 'active') return u['status'] == 'active';
      if (_driverFilter == 'blocked') return u['status'] == 'blocked';
      if (_driverFilter == 'free' ||
          _driverFilter == 'trial' ||
          _driverFilter == 'vip') {
        return u['plan'] == _driverFilter;
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: () => _loadAll(silent: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
        children: [
          TextField(
            onChanged: (v) => setState(() => _driverSearch = v.trim()),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.search_rounded, color: orangeAccent),
              hintText: 'Search driver by email, name, city or mobile...',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
              ),
              contentPadding: const EdgeInsets.symmetric(
                vertical: 10,
                horizontal: 12,
              ),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in const [
                  ('all', 'All'),
                  ('vip', 'VIP'),
                  ('trial', 'Trial'),
                  ('free', 'Free'),
                  ('active', 'Active'),
                  ('blocked', 'Blocked'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(item.$2),
                      selected: _driverFilter == item.$1,
                      selectedColor: orangeAccent,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: _driverFilter == item.$1
                            ? Colors.white
                            : navyDark,
                      ),
                      onSelected: (_) =>
                          setState(() => _driverFilter = item.$1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(
                child: Text(
                  'No matching drivers found',
                  style: TextStyle(color: Color(0xFF6B7280)),
                ),
              ),
            )
          else
            ...filtered.map((u) {
              final id = int.tryParse((u['id'] ?? '').toString()) ?? 0;
              final plan = (u['plan'] ?? 'free').toString().toUpperCase();
              final status = (u['status'] ?? 'active').toString();
              final isBlocked = status == 'blocked';
              final hasFcm = u['has_fcm'] == true;
              final exp = u['plan_expires_at'];

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isBlocked
                        ? Colors.red.withOpacity(0.5)
                        : const Color(0xFFE7E5DF),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            final pUrl = (u['photo_url'] ?? '').toString();
                            if (pUrl.isNotEmpty) {
                              showDialog<void>(
                                context: context,
                                builder: (dCtx) => Dialog(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Image.network(pUrl, fit: BoxFit.contain),
                                      TextButton(
                                        onPressed: () => Navigator.pop(dCtx),
                                        child: const Text('Close'),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }
                          },
                          child: CircleAvatar(
                            radius: 22,
                            backgroundColor: const Color(0xFFE3F0FF),
                            backgroundImage:
                                (u['photo_url'] ?? '').toString().isNotEmpty
                                ? NetworkImage(u['photo_url'].toString())
                                : null,
                            child: (u['photo_url'] ?? '').toString().isEmpty
                                ? Text(
                                    ((u['display_name'] ?? 'D')
                                                .toString()
                                                .isNotEmpty
                                            ? (u['display_name'] ?? 'D')
                                                  .toString()[0]
                                            : 'D')
                                        .toUpperCase(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      color: navyDark,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (u['display_name'] ?? 'Driver').toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                  color: navyDark,
                                ),
                              ),
                              Text(
                                (u['email'] ?? '').toString(),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF5E6D82),
                                ),
                              ),
                              if ((u['mobile'] ?? '').toString().isNotEmpty)
                                Text(
                                  '📱 ${u['mobile']}  •  Ref: ${u['referral_code'] ?? ''} (${u['referral_count'] ?? 0})',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: navyDark,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        _badgePill(
                          plan,
                          plan == 'VIP'
                              ? orangeAccent
                              : plan == 'TRIAL'
                              ? const Color(0xFF2563EB)
                              : const Color(0xFF6B7280),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        _miniChip('ID: #$id'),
                        _miniChip(
                          '📍 ${(u['city'] ?? '').toString().trim().isNotEmpty ? u['city'] : 'No City'}',
                          color: (u['city'] ?? '').toString().trim().isNotEmpty
                              ? const Color(0xFF0F766E)
                              : const Color(0xFF6B7280),
                        ),
                        GestureDetector(
                          onTap: () => _openDriverOrdersModal(
                            id,
                            (u['display_name'] ?? u['email'] ?? 'Driver #$id')
                                .toString(),
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: orangeAccent.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: orangeAccent.withOpacity(0.55),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.receipt_long_rounded,
                                  size: 11.5,
                                  color: orangeAccent,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Orders: ${u['total_accepted'] ?? 0} ↗',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color: navyDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        _miniChip(
                          'Photo: ${(u['photo_status'] ?? 'none').toString().toUpperCase()}',
                          color: u['photo_status'] == 'approved'
                              ? greenActive
                              : u['photo_status'] == 'rejected'
                              ? Colors.red
                              : orangeAccent,
                        ),
                        if (u['photo_liveness_verified'] == true)
                          _miniChip(
                            (u['photo_liveness_method'] ?? '')
                                        .toString()
                                        .trim() ==
                                    'oval'
                                ? '🛡️ Live Oval'
                                : '🛡️ Live Blink',
                            color: const Color(0xFF0F766E),
                          ),
                        if (plan != 'FREE' &&
                            (u['active_key_code'] ?? '').toString().isNotEmpty)
                          _miniChip(
                            '🔑 ${u['active_key_code']}',
                            color: orangeAccent,
                          ),
                        if (plan != 'FREE' &&
                            (u['active_key_code'] ?? '').toString().isEmpty &&
                            (u['plan_source'] ?? '').toString().isNotEmpty)
                          _miniChip('📌 ${u['plan_source']}', color: navyDark),
                        if (plan != 'FREE' && exp != null)
                          _miniChip('Exp: ${_fmtDate(exp)}'),
                        if (plan != 'FREE' && exp != null)
                          _miniChip(_fmtLiveCountdown(exp), color: greenActive),
                        _miniChip(
                          isBlocked ? 'BLOCKED' : 'ACTIVE',
                          color: isBlocked ? Colors.red : greenActive,
                        ),
                        if ((u['bound_device_name'] ?? '')
                                .toString()
                                .trim()
                                .isNotEmpty ||
                            (u['device_brand'] ?? '')
                                .toString()
                                .trim()
                                .isNotEmpty)
                          _miniChip(
                            '📱 ${(u['bound_device_name'] ?? '${u['device_brand'] ?? ''} ${u['device_model'] ?? ''}').toString().trim()}${(int.tryParse('${u['device_switches_count'] ?? 0}') ?? 0) > 0 ? ' (${u['device_switches_count']} sw)' : ''}',
                            color: u['device_lock_exempt'] == true
                                ? const Color(0xFF0F766E)
                                : navyDark,
                          ),
                        if (u['battery_ok'] != null)
                          _miniChip(
                            u['battery_ok'] == true
                                ? '🔋 Battery OK'
                                : '🔋 Battery Restricted!',
                            color: u['battery_ok'] == true
                                ? greenActive
                                : orangeAccent,
                          ),
                      ],
                    ),
                    _buildDriverAppAccessRow(u),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          avatar: const Icon(
                            Icons.verified_user_rounded,
                            size: 15,
                            color: greenActive,
                          ),
                          label: const Text(
                            'Approve Photo',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          onPressed: () async {
                            await AdminApi.instance.updateUser(id, {
                              'photoStatus': 'approved',
                            });
                            _toast('Photo approved!');
                            await _loadAll(silent: true);
                          },
                        ),
                        ActionChip(
                          avatar: const Icon(
                            Icons.no_photography_rounded,
                            size: 15,
                            color: Colors.red,
                          ),
                          label: const Text(
                            'Require Real Photo',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.red,
                            ),
                          ),
                          onPressed: () => _openRejectPhotoDialog(id),
                        ),
                        ActionChip(
                          avatar: const Icon(
                            Icons.more_time_rounded,
                            size: 15,
                            color: navyDark,
                          ),
                          label: const Text(
                            '±Days',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          onPressed: () => _openDeltaDaysDialog(id),
                        ),
                        if ((u['bound_device_id'] ?? '').toString().isNotEmpty)
                          ActionChip(
                            avatar: const Icon(
                              Icons.phonelink_erase_rounded,
                              size: 15,
                              color: navyDark,
                            ),
                            label: const Text(
                              'Reset Device',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            onPressed: () async {
                              try {
                                await AdminApi.instance.resetUserDevice(id);
                                _toast('Device lock cleared for next sign-in!');
                                await _loadAll(silent: true);
                              } catch (e) {
                                _toast(
                                  e.toString().replaceFirst('Exception: ', ''),
                                  error: true,
                                );
                              }
                            },
                          ),
                        ActionChip(
                          avatar: Icon(
                            u['device_lock_exempt'] == true
                                ? Icons.lock_open_rounded
                                : Icons.lock_rounded,
                            size: 15,
                            color: u['device_lock_exempt'] == true
                                ? const Color(0xFF0F766E)
                                : orangeAccent,
                          ),
                          label: Text(
                            u['device_lock_exempt'] == true
                                ? 'Multi-Device OK'
                                : 'Allow Multi-Device',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          onPressed: () async {
                            final next = u['device_lock_exempt'] != true;
                            try {
                              await AdminApi.instance.setUserDeviceExempt(
                                id,
                                next,
                              );
                              _toast(
                                next
                                    ? 'Multi-device unlocked for this driver'
                                    : 'Single-device lock enforced',
                              );
                              await _loadAll(silent: true);
                            } catch (e) {
                              _toast(
                                e.toString().replaceFirst('Exception: ', ''),
                                error: true,
                              );
                            }
                          },
                        ),
                        if (plan != 'FREE')
                          ActionChip(
                            avatar: const Icon(
                              Icons.timer_off_rounded,
                              size: 15,
                              color: Colors.red,
                            ),
                            label: const Text(
                              'Expire Plan',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Colors.red,
                              ),
                            ),
                            onPressed: () async {
                              await AdminApi.instance.updateUser(id, {
                                'plan': 'free',
                              });
                              _toast('Plan expired! Services locked.');
                              await _loadAll(silent: true);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: orangeAccent,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () => _openGrantPlanModal(id.toString()),
                            icon: const Icon(
                              Icons.card_giftcard_rounded,
                              size: 16,
                            ),
                            label: const Text(
                              'Grant Plan',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isBlocked
                                ? greenActive
                                : Colors.red,
                            side: BorderSide(
                              color: isBlocked ? greenActive : Colors.red,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () async {
                            try {
                              final next = isBlocked ? 'active' : 'blocked';
                              await AdminApi.instance.updateUser(id, {
                                'status': next,
                              });
                              _toast('User $next');
                              await _loadAll(silent: true);
                            } catch (e) {
                              _toast(
                                e.toString().replaceFirst('Exception: ', ''),
                                error: true,
                              );
                            }
                          },
                          child: Text(
                            isBlocked ? 'Unblock' : 'Block',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: hasFcm
                              ? 'Notify Driver (Push + In-App)'
                              : 'Notify Driver (In-App Bell)',
                          style: IconButton.styleFrom(
                            backgroundColor: navyDark,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => _openQuickPushDialog(
                            id,
                            (u['display_name'] ?? u['email'] ?? 'Driver')
                                .toString(),
                          ),
                          icon: Icon(
                            Icons.notifications_active_rounded,
                            color: hasFcm ? orangeAccent : Colors.white70,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildDriverAppAccessRow(Map<String, dynamic> u) {
    final id = int.tryParse((u['id'] ?? '').toString()) ?? 0;
    final driverName = (u['display_name'] ?? u['email'] ?? 'Driver #$id')
        .toString();
    final disabledSet = (u['disabled_apps'] is List
            ? (u['disabled_apps'] as List)
            : const <dynamic>[])
        .map((e) => e.toString().trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toSet();
    final rulesList = _rules.isNotEmpty
        ? _rules
        : const [
            {'key_name': 'porter', 'display_name': 'Porter', 'globally_enabled': true},
            {'key_name': 'rapido', 'display_name': 'Rapido', 'globally_enabled': true},
            {'key_name': 'ola', 'display_name': 'Ola', 'globally_enabled': true},
            {'key_name': 'uber', 'display_name': 'Uber', 'globally_enabled': true},
          ];

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F6F2),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: const Color(0xFFE7E5DF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'App Access (This Driver)',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: Color(0xFF5E6D82),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: rulesList.map((r) {
              final key = (r['key_name'] ?? '').toString().trim().toLowerCase();
              final label = (r['display_name'] ?? key.toUpperCase()).toString();
              final globalOff = r['globally_enabled'] == false;
              final driverOn = !disabledSet.contains(key);
              final bgColor = !driverOn
                  ? const Color(0xFFFFEBEE)
                  : globalOff
                  ? const Color(0xFFEFF2F7)
                  : const Color(0xFFEAF7EE);
              final borderColor = !driverOn
                  ? Colors.red.withOpacity(0.45)
                  : globalOff
                  ? const Color(0xFFCBD5E1)
                  : greenActive.withOpacity(0.5);
              final textColor = !driverOn
                  ? const Color(0xFFC62828)
                  : globalOff
                  ? const Color(0xFF475569)
                  : const Color(0xFF166534);
              final statusTxt = !driverOn
                  ? 'OFF'
                  : globalOff
                  ? 'Global OFF'
                  : 'ON';

              return InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: id <= 0
                    ? null
                    : () async {
                        final nextOn = !driverOn;
                        try {
                          await AdminApi.instance.updateUser(id, {
                            'appAccess': {key: nextOn},
                          });
                          _toast(
                            '$label turned ${nextOn ? 'ON' : 'OFF'} for $driverName',
                          );
                          await _loadAll(silent: true);
                        } catch (e) {
                          _toast(
                            e.toString().replaceFirst('Exception: ', ''),
                            error: true,
                          );
                        }
                      },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        !driverOn
                            ? Icons.block_rounded
                            : globalOff
                            ? Icons.visibility_off_rounded
                            : Icons.check_circle_rounded,
                        size: 13,
                        color: textColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$label • $statusTxt',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ── TAB 2: PLANS & PAYMENTS ────────────────────────────────────────────────

  Widget _buildPlansPaymentsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
          child: Row(
            children: [
              Expanded(
                child: _subTabBtn(
                  '📦 Plans (${_plans.length})',
                  _plansPaySubTab == 0,
                  () => setState(() => _plansPaySubTab = 0),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _subTabBtn(
                  '🎟️ Coupons (${_coupons.length})',
                  _plansPaySubTab == 2,
                  () => setState(() => _plansPaySubTab = 2),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _subTabBtn(
                  '💳 Pay (${_payments.length})',
                  _plansPaySubTab == 1,
                  () => setState(() => _plansPaySubTab = 1),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _plansPaySubTab == 0
              ? _buildPlanManagementView()
              : _plansPaySubTab == 2
              ? _buildCouponsView()
              : _buildPaymentsView(),
        ),
      ],
    );
  }

  Widget _buildPlanManagementView() {
    final reqSub = _config['require_subscription'] == true;
    final trialDays = (_config['new_user_trial_days'] ?? 0).toString();
    final webhookUrl = '${AdminApi.instance.baseUrl}/api/payment/callback';

    return RefreshIndicator(
      onRefresh: () => _loadAll(silent: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
        children: [
          _whiteCard(
            title: 'Active Gateway, Unlimited Gate & Welcome Trial',
            icon: Icons.lock_open_rounded,
            child: _PlanGateEditor(
              initialGateway: _activeGateway,
              initialRequireSub: reqSub,
              initialTrialDays: trialDays,
              onSave: (nextGw, nextReq, nextTrialDays) async {
                try {
                  await AdminApi.instance.updateConfig({
                    'payment_gateway': nextGw,
                    'require_subscription': nextReq,
                    'new_user_trial_days': nextTrialDays,
                  });
                  _toast(
                    'Gateway (${nextGw.toUpperCase()}) & New User Trial (${nextTrialDays}d) saved!',
                  );
                  await _loadAll(silent: true);
                } catch (e) {
                  _toast(
                    e.toString().replaceFirst('Exception: ', ''),
                    error: true,
                  );
                }
              },
            ),
          ),
          const SizedBox(height: 10),
          _whiteCard(
            title: 'EkQR Webhook & Quick Actions',
            icon: Icons.qr_code_2_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  webhookUrl,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: navyDark,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: webhookUrl));
                        _toast('Webhook URL copied!');
                      },
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: const Text(
                        'Copy Webhook',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: orangeAccent,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => _openPlanEditorModal(null),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text(
                          'Create Plan',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _miniChip(
                'VIP Users: ${_planCounts['vip'] ?? 0}',
                color: orangeAccent,
              ),
              const SizedBox(width: 6),
              _miniChip(
                'Trial Users: ${_planCounts['trial'] ?? 0}',
                color: navyDark,
              ),
              const SizedBox(width: 6),
              _miniChip('Free Users: ${_planCounts['free'] ?? 0}'),
            ],
          ),
          const SizedBox(height: 10),
          ..._plans.map((pl) {
            final id = int.tryParse((pl['id'] ?? '').toString()) ?? 0;
            final isActive = pl['is_active'] != false;
            final price = num.tryParse((pl['price_inr'] ?? 0).toString()) ?? 0;
            final feats = _toStringList(pl['features']);

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isActive ? Colors.white : const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isActive
                      ? orangeAccent.withOpacity(0.55)
                      : const Color(0xFFD1D5DB),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (pl['name'] ?? '').toString(),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: isActive
                                    ? navyDark
                                    : const Color(0xFF6B7280),
                              ),
                            ),
                            Text(
                              'code: ${pl['code']} • tier: ${(pl['grant_plan'] ?? 'vip').toString().toUpperCase()}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF6B7280),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _badgePill(
                            isActive ? 'ACTIVE' : 'DEACTIVATED',
                            isActive ? greenActive : const Color(0xFF6B7280),
                          ),
                          Transform.scale(
                            scale: 0.82,
                            child: Switch(
                              value: isActive,
                              activeColor: greenActive,
                              onChanged: (nextVal) async {
                                try {
                                  await AdminApi.instance.updatePlan(id, {
                                    'is_active': nextVal,
                                  });
                                  _toast(
                                    nextVal
                                        ? 'Plan activated — visible to drivers'
                                        : 'Plan deactivated — details preserved safely',
                                  );
                                  await _loadAll(silent: true);
                                } catch (e) {
                                  _toast(
                                    e.toString().replaceFirst(
                                      'Exception: ',
                                      '',
                                    ),
                                    error: true,
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (!isActive) ...[
                    const SizedBox(height: 4),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        '⏸ Deactivated — Hidden from drivers (all details kept safe)',
                        style: TextStyle(
                          fontSize: 10.8,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF4B5563),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    '₹${price % 1 == 0 ? price.toInt() : price} / ${pl['duration_days']} days',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      color: isActive ? orangeAccent : const Color(0xFF9CA3AF),
                    ),
                  ),
                  if ((pl['description'] ?? '').toString().isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      pl['description'].toString(),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF4B5563),
                      ),
                    ),
                  ],
                  if (feats.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    ...feats.map(
                      (f) => Text(
                        '• $f',
                        style: const TextStyle(fontSize: 11.5, color: navyDark),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _openPlanEditorModal(pl),
                          icon: const Icon(Icons.edit_rounded, size: 15),
                          label: const Text(
                            'Edit Details',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isActive
                                ? const Color(0xFF475569)
                                : greenActive,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () async {
                            try {
                              await AdminApi.instance.updatePlan(id, {
                                'is_active': !isActive,
                              });
                              _toast(
                                !isActive ? 'Plan activated in app' : 'Plan deactivated (hidden from users, details kept)',
                              );
                              await _loadAll(silent: true);
                            } catch (e) {
                              _toast(
                                e.toString().replaceFirst('Exception: ', ''),
                                error: true,
                              );
                            }
                          },
                          icon: Icon(
                            isActive
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded,
                            size: 15,
                          ),
                          label: Text(
                            isActive ? 'Deactivate' : 'Activate',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Delete Permanently',
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFFFEE2E2),
                        ),
                        onPressed: () async {
                          final action = await showDialog<String>(
                            context: context,
                            builder: (dCtx) => AlertDialog(
                              title: Text(
                                'Delete "${pl['name']}"?',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                  color: navyDark,
                                ),
                              ),
                              content: const Text(
                                'If you want to keep details safe and only hide it from drivers, choose "Deactivate" instead.',
                                style: TextStyle(fontSize: 12.5),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(dCtx, 'cancel'),
                                  child: const Text('Cancel'),
                                ),
                                if (isActive)
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: navyDark,
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () =>
                                        Navigator.pop(dCtx, 'deactivate'),
                                    child: const Text('Deactivate Instead'),
                                  ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.red,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () =>
                                      Navigator.pop(dCtx, 'delete'),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (action == 'deactivate') {
                            await AdminApi.instance.updatePlan(id, {
                              'is_active': false,
                            });
                            _toast('Plan deactivated — details kept safe');
                            await _loadAll(silent: true);
                          } else if (action == 'delete') {
                            try {
                              await AdminApi.instance.deletePlan(id);
                              _toast('Plan deleted');
                              await _loadAll(silent: true);
                            } catch (e) {
                              _toast(
                                e.toString().replaceFirst('Exception: ', ''),
                                error: true,
                              );
                            }
                          }
                        },
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: Colors.red,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildPaymentsView() {
    final filtered = _paymentFilter == 'all'
        ? _payments
        : _payments.where((p) => p['status'] == _paymentFilter).toList();

    return RefreshIndicator(
      onRefresh: () => _loadAll(silent: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: _kpiCard(
                  'Revenue',
                  '₹${num.tryParse((_paymentStats['total_revenue'] ?? 0).toString())?.toInt() ?? 0}',
                  Icons.currency_rupee_rounded,
                  orangeAccent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _kpiCard(
                  'Success',
                  '${_paymentStats['total_success'] ?? 0}',
                  Icons.verified_rounded,
                  greenActive,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in const [
                  ('all', 'All'),
                  ('success', 'Success'),
                  ('pending', 'Pending'),
                  ('failed', 'Failed'),
                  ('admin_grant', 'Admin Grants'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(item.$2),
                      selected: _paymentFilter == item.$1,
                      selectedColor: orangeAccent,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: _paymentFilter == item.$1
                            ? Colors.white
                            : navyDark,
                      ),
                      onSelected: (_) =>
                          setState(() => _paymentFilter = item.$1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(
                child: Text(
                  'No payment records found',
                  style: TextStyle(color: Color(0xFF6B7280)),
                ),
              ),
            )
          else
            ...filtered.map((p) {
              final id = int.tryParse((p['id'] ?? '').toString()) ?? 0;
              final status = (p['status'] ?? 'pending').toString();
              final stColor = status == 'success'
                  ? greenActive
                  : status == 'pending'
                  ? orangeAccent
                  : status == 'admin_grant'
                  ? const Color(0xFF2563EB)
                  : Colors.red;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: const Color(0xFFE7E5DF)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            (p['user_name'] ??
                                    p['customer_name'] ??
                                    'User #${p['user_id']}')
                                .toString(),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                              color: navyDark,
                            ),
                          ),
                        ),
                        Text(
                          '₹${p['amount'] ?? 0}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            color: orangeAccent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _badgePill(status.toUpperCase(), stColor),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${p['user_email'] ?? p['customer_email'] ?? ''} • ${(p['plan_code'] ?? p['plan'] ?? '').toString().toUpperCase()} (${p['plan_days'] ?? 0}d)',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF5E6D82),
                      ),
                    ),
                    Text(
                      'Ref: ${p['client_txn_id']} • ${_fmtDate(p['created_at'])}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                    if ((p['ekqr_txn_id'] ?? '').toString().isNotEmpty)
                      Text(
                        'UTR/Ref: ${p['ekqr_txn_id']}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                    if ((p['note'] ?? '').toString().isNotEmpty)
                      Text(
                        'Note: ${p['note']}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (status == 'pending')
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: navyDark,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () async {
                                try {
                                  final r = await AdminApi.instance
                                      .verifyPayment(id);
                                  _toast(
                                    'Status: ${(r['payment']?['status'] ?? 'checked').toString().toUpperCase()}',
                                  );
                                  await _loadAll(silent: true);
                                } catch (e) {
                                  _toast(
                                    e.toString().replaceFirst(
                                      'Exception: ',
                                      '',
                                    ),
                                    error: true,
                                  );
                                }
                              },
                              icon: const Icon(Icons.refresh_rounded, size: 16),
                              label: const Text(
                                'Verify EkQR',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        if (status == 'pending') const SizedBox(width: 8),
                        IconButton(
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xFFFEE2E2),
                          ),
                          onPressed: () async {
                            try {
                              await AdminApi.instance.deletePayment(id);
                              _toast('Payment record deleted');
                              await _loadAll(silent: true);
                            } catch (e) {
                              _toast(
                                e.toString().replaceFirst('Exception: ', ''),
                                error: true,
                              );
                            }
                          },
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.red,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  // ── TAB 3: CONTROL (OTA, RULES, PUSH, ORDERS) ──────────────────────────────

  Widget _buildControlTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _subTabBtn(
                  '🚀 App & OTA',
                  _controlSubTab == 0,
                  () => setState(() => _controlSubTab = 0),
                ),
                const SizedBox(width: 6),
                _subTabBtn(
                  '🏙️ Cities (${_cities.length})',
                  _controlSubTab == 7,
                  () => setState(() => _controlSubTab = 7),
                ),
                const SizedBox(width: 6),
                _subTabBtn(
                  '⚙️ Rules',
                  _controlSubTab == 1,
                  () => setState(() => _controlSubTab = 1),
                ),
                const SizedBox(width: 6),
                _subTabBtn(
                  '🔑 Keys (${_keys.length})',
                  _controlSubTab == 4,
                  () => setState(() => _controlSubTab = 4),
                ),
                const SizedBox(width: 6),
                _subTabBtn(
                  '🤝 Referrals',
                  _controlSubTab == 5,
                  () => setState(() => _controlSubTab = 5),
                ),
                const SizedBox(width: 6),
                _subTabBtn(
                  '💬 Support (${_tickets.length})',
                  _controlSubTab == 6,
                  () => setState(() => _controlSubTab = 6),
                ),
                const SizedBox(width: 6),
                _subTabBtn(
                  '⏳ Expiry Cron',
                  _controlSubTab == 9,
                  () => setState(() => _controlSubTab = 9),
                ),
                const SizedBox(width: 6),
                _subTabBtn(
                  '📍 Map Radius',
                  _controlSubTab == 10,
                  () => setState(() => _controlSubTab = 10),
                ),
                const SizedBox(width: 6),
                _subTabBtn(
                  '🔔 Alert Rules',
                  _controlSubTab == 8,
                  () => setState(() => _controlSubTab = 8),
                ),
                const SizedBox(width: 6),
                _subTabBtn(
                  '📣 Push',
                  _controlSubTab == 2,
                  () => setState(() => _controlSubTab = 2),
                ),
                const SizedBox(width: 6),
                _subTabBtn(
                  '📋 Orders',
                  _controlSubTab == 3,
                  () => setState(() => _controlSubTab = 3),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _controlSubTab == 0
              ? _OtaConfigEditor(
                  config: _config,
                  onSave: (payload) async {
                    try {
                      await AdminApi.instance.updateConfig(payload);
                      _toast('Live app & OTA settings saved!');
                      await _loadAll(silent: true);
                    } catch (e) {
                      _toast(
                        e.toString().replaceFirst('Exception: ', ''),
                        error: true,
                      );
                    }
                  },
                )
              : _controlSubTab == 1
              ? _buildRulesView()
              : _controlSubTab == 2
              ? _buildPushView()
              : _controlSubTab == 3
              ? _buildOrdersFeedView()
              : _controlSubTab == 4
              ? _buildKeysView()
              : _controlSubTab == 5
              ? _buildReferralsView()
              : _controlSubTab == 7
              ? _buildCitiesView()
              : _controlSubTab == 8
              ? _buildAlertRulesView()
              : _controlSubTab == 9
              ? _buildExpiryRemindersView()
              : _controlSubTab == 10
              ? _buildSmartLocationControlView()
              : _buildSupportTicketsView(),
        ),
      ],
    );
  }

  Widget _buildRulesView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
      children: [
        _whiteCard(
          title: 'Show / Hide Apps in User App',
          icon: Icons.visibility_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Turn OFF any platform to hide it from Home, Quick Launch, and Setup in the User App.',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF5E6D82)),
              ),
              const SizedBox(height: 6),
              ..._rules.map((r) {
                final key = (r['key_name'] ?? '').toString();
                final name = (r['display_name'] ?? key).toString();
                final enabled = r['globally_enabled'] != false;
                return SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: navyDark,
                    ),
                  ),
                  subtitle: Text(
                    enabled ? 'Visible in User App' : 'Hidden from User App',
                    style: TextStyle(
                      fontSize: 11,
                      color: enabled ? greenActive : Colors.red,
                    ),
                  ),
                  value: enabled,
                  onChanged: (v) async {
                    try {
                      await AdminApi.instance.updateRule(key, {
                        'globally_enabled': v,
                      });
                      _toast(
                        '${name} is now ${v ? "VISIBLE" : "HIDDEN"} in User App',
                      );
                      await _loadAll(silent: true);
                    } catch (e) {
                      _toast(
                        e.toString().replaceFirst('Exception: ', ''),
                        error: true,
                      );
                    }
                  },
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ..._rules.map((r) {
          return _RuleCardEditor(
            rule: r,
            onSave: (key, payload) async {
              try {
                await AdminApi.instance.updateRule(key, payload);
                _toast('${key.toUpperCase()} cloud rule updated!');
                await _loadAll(silent: true);
              } catch (e) {
                _toast(
                  e.toString().replaceFirst('Exception: ', ''),
                  error: true,
                );
              }
            },
          );
        }),
      ],
    );
  }

  Widget _buildPushView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
      children: [
        _whiteCard(
          title: 'Send FCM Push Notification',
          icon: Icons.campaign_rounded,
          child: _PushComposer(
            onSend: (payload) async {
              try {
                final res = await AdminApi.instance.sendNotification(payload);
                final sent = res['pushResult']?['sentCount'] ?? 0;
                _toast('Push sent to $sent device(s)');
                await _loadAll(silent: true);
              } catch (e) {
                _toast(
                  e.toString().replaceFirst('Exception: ', ''),
                  error: true,
                );
              }
            },
          ),
        ),
        const SizedBox(height: 10),
        _whiteCard(
          title: 'Recent Broadcasts',
          icon: Icons.history_rounded,
          child: _notifications.isEmpty
              ? const Text(
                  'No broadcasts sent yet.',
                  style: TextStyle(color: Color(0xFF6B7280), fontSize: 12),
                )
              : Column(
                  children: _notifications.take(15).map((n) {
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0xFFF1F0EC)),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  (n['title'] ?? '').toString(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                    color: navyDark,
                                  ),
                                ),
                              ),
                              Text(
                                '${n['sent_count'] ?? 0} sent',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: greenActive,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            (n['body'] ?? '').toString(),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF4B5563),
                            ),
                          ),
                          Text(
                            'Target: ${n['target_type']} ${n['target_value'] ?? ''} • ${_fmtDate(n['created_at'])}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: Color(0xFF6B7280),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
        ),
      ],
    );
  }

  Widget _buildOrdersFeedView() {
    return RefreshIndicator(
      onRefresh: () => _loadAll(silent: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
        children: _orders.isEmpty
            ? [
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(
                    child: Text(
                      'No synced orders yet.',
                      style: TextStyle(color: Color(0xFF6B7280)),
                    ),
                  ),
                ),
              ]
            : _orders.map((o) {
                final pickAddr = (o['pickup_address'] ?? '').toString().trim();
                final dropAddr = (o['drop_address'] ?? '').toString().trim();
                final subType = (o['sub_type'] ?? '').toString().trim();
                final fareVal = o['fare'];
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE7E5DF)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _badgePill(
                            (o['platform'] ?? '').toString().toUpperCase(),
                            navyDark,
                          ),
                          if (subType.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              subType,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF4B5563),
                              ),
                            ),
                          ],
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              (o['display_name'] ?? o['email'] ?? 'Driver')
                                  .toString(),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                                color: navyDark,
                              ),
                            ),
                          ),
                          if (fareVal != null)
                            _badgePill(
                              '₹${num.tryParse(fareVal.toString())?.toInt() ?? fareVal}',
                              greenActive,
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '🕒 ${_fmtFullTime(o['accepted_at'] ?? o['created_at'])}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                      if (pickAddr.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          '📍 Pickup: $pickAddr${o['pickup_km'] != null ? ' (${o['pickup_km']} km)' : ''}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: navyDark,
                          ),
                        ),
                      ],
                      if (dropAddr.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          '🏁 Drop: $dropAddr${o['drop_km'] != null ? ' (${o['drop_km']} km)' : ''}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF374151),
                          ),
                        ),
                      ],
                      if ((o['log_text'] ?? '').toString().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          (o['log_text'] ?? '').toString(),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }).toList(),
      ),
    );
  }

  // ── Modals ─────────────────────────────────────────────────────────────────

  Future<void> _openRejectPhotoDialog(int userId) async {
    final ctrl = TextEditingController(
      text: 'Please upload a real human selfie photo to unlock your account.',
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Require Real Human Photo',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 16,
            color: navyDark,
          ),
        ),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Reason / Message to Driver',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              await AdminApi.instance.updateUser(userId, {
                'photoStatus': 'rejected',
                'photoRejectReason': ctrl.text.trim(),
              });
              if (ctx.mounted) Navigator.pop(ctx);
              _toast('Driver locked until real photo uploaded');
              await _loadAll(silent: true);
            },
            child: const Text('Reject & Lock'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  Future<void> _openDeltaDaysDialog(int userId) async {
    final ctrl = TextEditingController(text: '7');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Adjust Validity Days',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 16,
            color: navyDark,
          ),
        ),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(signed: true),
          decoration: const InputDecoration(
            labelText: 'Days (+7 to add, -5 to reduce)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: orangeAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final delta = int.tryParse(ctrl.text.trim()) ?? 0;
              if (delta == 0) return;
              await AdminApi.instance.updateUser(userId, {
                'planExpiresDeltaDays': delta,
              });
              if (ctx.mounted) Navigator.pop(ctx);
              _toast('Validity adjusted by ${delta > 0 ? '+' : ''}$delta days');
              await _loadAll(silent: true);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  Widget _buildKeysView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
      children: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: orangeAccent,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          onPressed: _openGenerateKeysDialog,
          icon: const Icon(Icons.vpn_key_rounded),
          label: const Text(
            'Generate Activation Keys',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(height: 10),
        if (_keys.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: Text(
                'No activation keys yet.',
                style: TextStyle(color: Color(0xFF6B7280)),
              ),
            ),
          )
        else
          ..._keys.map((k) {
            final id = int.tryParse((k['id'] ?? '').toString()) ?? 0;
            final isRevoked = k['status'] != 'active';
            final used = int.tryParse((k['used_count'] ?? '0').toString()) ?? 0;
            final maxUses =
                int.tryParse((k['max_uses'] ?? '1').toString()) ?? 1;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE7E5DF)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          (k['code'] ?? '').toString(),
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            color: orangeAccent,
                          ),
                        ),
                      ),
                      _badgePill(
                        isRevoked
                            ? 'REVOKED'
                            : (used >= maxUses ? 'USED' : 'ACTIVE'),
                        isRevoked ? Colors.red : greenActive,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${(k['plan'] ?? '').toString().toUpperCase()} • ${k['duration_days']}d • Uses: $used/$maxUses',
                    style: const TextStyle(
                      fontSize: 12,
                      color: navyDark,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if ((k['note'] ?? '').toString().isNotEmpty)
                    Text(
                      k['note'].toString(),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: (k['code'] ?? '').toString()),
                          );
                          _toast('Copied ${k['code']}');
                        },
                        icon: const Icon(Icons.copy_rounded, size: 14),
                        label: const Text(
                          'Copy',
                          style: TextStyle(fontSize: 11.5),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        onPressed: () async {
                          await AdminApi.instance.updateKeyStatus(
                            id,
                            isRevoked ? 'active' : 'revoked',
                          );
                          _toast(isRevoked ? 'Key activated' : 'Key revoked');
                          await _loadAll(silent: true);
                        },
                        child: Text(
                          isRevoked ? 'Activate' : 'Revoke',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () async {
                          await AdminApi.instance.deleteKey(id);
                          _toast('Key deleted');
                          await _loadAll(silent: true);
                        },
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: Colors.red,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Future<void> _openGenerateKeysDialog() async {
    final daysCtrl = TextEditingController(text: '30');
    final countCtrl = TextEditingController(text: '1');
    final usesCtrl = TextEditingController(text: '1');
    final noteCtrl = TextEditingController();
    String plan = 'vip';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text(
            'Generate Keys',
            style: TextStyle(fontWeight: FontWeight.w900, color: navyDark),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: plan,
                  decoration: const InputDecoration(labelText: 'Plan Tier'),
                  items: const [
                    DropdownMenuItem(value: 'vip', child: Text('VIP')),
                    DropdownMenuItem(value: 'trial', child: Text('Trial')),
                  ],
                  onChanged: (v) => setS(() => plan = v ?? 'vip'),
                ),
                TextField(
                  controller: daysCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Days'),
                ),
                TextField(
                  controller: countCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Count (1-50)'),
                ),
                TextField(
                  controller: usesCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Max Uses'),
                ),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: orangeAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                await AdminApi.instance.createKeys({
                  'plan': plan,
                  'duration_days': int.tryParse(daysCtrl.text.trim()) ?? 30,
                  'count': int.tryParse(countCtrl.text.trim()) ?? 1,
                  'max_uses': int.tryParse(usesCtrl.text.trim()) ?? 1,
                  'note': noteCtrl.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _toast('Keys generated!');
                await _loadAll(silent: true);
              },
              child: const Text('Generate'),
            ),
          ],
        ),
      ),
    );
    daysCtrl.dispose();
    countCtrl.dispose();
    usesCtrl.dispose();
    noteCtrl.dispose();
  }

  Widget _buildReferralsView() {
    final settings = _referralsData['settings'] is Map
        ? Map<String, dynamic>.from(_referralsData['settings'])
        : <String, dynamic>{};
    final top = _toMapList(_referralsData['topReferrers']);
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
      children: [
        _whiteCard(
          title: 'Referral Settings',
          icon: Icons.share_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _kvRow(
                'Enabled',
                settings['referral_enabled'] != false ? 'YES' : 'NO',
              ),
              _kvRow(
                'Referrer Bonus',
                '${settings['referral_referrer_days'] ?? 3} days',
              ),
              _kvRow(
                'New User Bonus',
                '${settings['referral_referee_days'] ?? 2} days',
              ),
              _kvRow(
                'Reward Trigger',
                (settings['referral_reward_on'] ?? 'onboarding').toString(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _whiteCard(
          title: 'Top Referrers',
          icon: Icons.emoji_events_rounded,
          child: top.isEmpty
              ? const Text(
                  'No referrals yet.',
                  style: TextStyle(color: Color(0xFF6B7280), fontSize: 12),
                )
              : Column(
                  children: top
                      .map(
                        (u) => _kvRow(
                          '${u['display_name'] ?? u['email']} (${u['referral_code']})',
                          '${u['referral_count']} joined',
                        ),
                      )
                      .toList(),
                ),
        ),
      ],
    );
  }

  Widget _buildAlertRulesView() {
    final raw = _config['admin_alert_settings'];
    final settings = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    bool isOn(String key, {bool def = true}) =>
        settings.containsKey(key) ? settings[key] == true : def;

    Future<void> toggleRule(String key, bool val) async {
      final next = <String, dynamic>{
        'new_user': isOn('new_user'),
        'new_plan_buy': isOn('new_plan_buy'),
        'support_ticket': isOn('support_ticket'),
        'photo_upload': isOn('photo_upload'),
        'order_accepted': isOn('order_accepted'),
        'payment_attempt': isOn('payment_attempt', def: false),
        'device_mismatch': isOn('device_mismatch'),
        key: val,
      };
      setState(() => _config['admin_alert_settings'] = next);
      try {
        await AdminApi.instance.updateConfig({'admin_alert_settings': next});
        _toast('Notification rule updated live!');
      } catch (e) {
        _toast(e.toString().replaceFirst('Exception: ', ''), error: true);
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
      children: [
        _whiteCard(
          title: 'Real-Time Push Alert Management',
          icon: Icons.notifications_active_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Control which driver actions send real-time push alerts to the Admin App (even in background) and Web Admin.',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF5E6D82)),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '👤 New User Joined',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: navyDark,
                  ),
                ),
                subtitle: const Text(
                  'Alert when a new driver signs in for the first time',
                  style: TextStyle(fontSize: 11),
                ),
                value: isOn('new_user'),
                activeColor: orangeAccent,
                onChanged: (v) => toggleRule('new_user', v),
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '💳 New Plan Buy / Key Redeem',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: navyDark,
                  ),
                ),
                subtitle: const Text(
                  'Alert when a driver buys a plan or redeems a key',
                  style: TextStyle(fontSize: 11),
                ),
                value: isOn('new_plan_buy'),
                activeColor: orangeAccent,
                onChanged: (v) => toggleRule('new_plan_buy', v),
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '💬 Support Tickets & Replies',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: navyDark,
                  ),
                ),
                subtitle: const Text(
                  'Alert immediately when a driver opens or replies to a ticket',
                  style: TextStyle(fontSize: 11),
                ),
                value: isOn('support_ticket'),
                activeColor: orangeAccent,
                onChanged: (v) => toggleRule('support_ticket', v),
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '📷 Selfie / Photo Upload',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: navyDark,
                  ),
                ),
                subtitle: const Text(
                  'Alert when a driver submits KYC selfie for approval',
                  style: TextStyle(fontSize: 11),
                ),
                value: isOn('photo_upload'),
                activeColor: orangeAccent,
                onChanged: (v) => toggleRule('photo_upload', v),
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '🚕 Real-Time Order Accepted',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: navyDark,
                  ),
                ),
                subtitle: const Text(
                  'Push fare, pickup & drop details whenever a driver accepts an order',
                  style: TextStyle(fontSize: 11),
                ),
                value: isOn('order_accepted'),
                activeColor: orangeAccent,
                onChanged: (v) => toggleRule('order_accepted', v),
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '⚠️ Payment Failed / Attempt',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: navyDark,
                  ),
                ),
                subtitle: const Text(
                  'Alert when a checkout fails on payment gateway',
                  style: TextStyle(fontSize: 11),
                ),
                value: isOn('payment_attempt', def: false),
                activeColor: orangeAccent,
                onChanged: (v) => toggleRule('payment_attempt', v),
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '📱 Single-Device Switch / Lock Alert',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: navyDark,
                  ),
                ),
                subtitle: const Text(
                  'Alert when a driver logs in on a different phone',
                  style: TextStyle(fontSize: 11),
                ),
                value: isOn('device_mismatch'),
                activeColor: orangeAccent,
                onChanged: (v) => toggleRule('device_mismatch', v),
              ),
            ],
          ),
        ),
        _whiteCard(
          title: '24×7 Background Alert Service',
          icon: Icons.battery_saver_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Keep background battery unrestricted so RIDOVEXA Admin receives instant push alerts even when closed.',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF5E6D82)),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: navyDark,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  await _syncNativeAlertService();
                  await _adminAlertChannel.invokeMethod(
                    'requestIgnoreBatteryOptimization',
                  );
                },
                icon: const Icon(Icons.bolt_rounded, color: orangeAccent),
                label: const Text(
                  'Enable 24×7 Background Push Service',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCouponsView() {
    final activeCount = _coupons.where((c) => c['is_active'] == true).length;
    return RefreshIndicator(
      onRefresh: () => _loadAll(silent: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
        children: [
          _whiteCard(
            title:
                'Promo / Coupon Codes ($activeCount Active / ${_coupons.length} Total)',
            icon: Icons.local_offer_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Create discount codes (₹ Flat or % off) and/or free bonus validity days. Drivers can apply them directly inside Plans before paying via UPI.',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF5E6D82)),
                ),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: orangeAccent,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => _openCouponEditorModal(null),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text(
                    'Create New Promo Coupon',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
          ),
          if (_coupons.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'No promo coupons created yet.',
                  style: TextStyle(
                    color: Color(0xFF6B7280),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            )
          else
            ..._coupons.map((c) {
              final cid = int.tryParse((c['id'] ?? '0').toString()) ?? 0;
              final code = (c['code'] ?? '').toString();
              final active = c['is_active'] == true;
              final dtype = (c['discount_type'] ?? 'flat').toString();
              final dval = (c['discount_value'] ?? 0).toString();
              final bonusDays =
                  int.tryParse((c['bonus_days'] ?? '0').toString()) ?? 0;
              final minAmt =
                  num.tryParse((c['min_plan_amount'] ?? '0').toString()) ?? 0;
              final used =
                  int.tryParse((c['used_count'] ?? '0').toString()) ?? 0;
              final maxUses =
                  int.tryParse((c['max_uses'] ?? '0').toString()) ?? 0;
              final perUser =
                  int.tryParse((c['per_user_limit'] ?? '1').toString()) ?? 1;
              final expRaw = (c['expires_at'] ?? '').toString();
              final rewardLabel = [
                if ((num.tryParse(dval) ?? 0) > 0)
                  (dtype == 'percent' ? '$dval% OFF' : '₹$dval OFF'),
                if (bonusDays > 0) '+${bonusDays}d Bonus',
              ].join(' & ');

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: active
                        ? orangeAccent.withOpacity(0.6)
                        : const Color(0xFFE7E5DF),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                code,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: navyDark,
                                ),
                              ),
                              Text(
                                rewardLabel.isNotEmpty
                                    ? rewardLabel
                                    : 'No discount',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: greenActive,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _miniChip(
                          active ? 'ACTIVE' : 'PAUSED',
                          color: active ? greenActive : Colors.red,
                        ),
                      ],
                    ),
                    if ((c['description'] ?? '')
                        .toString()
                        .trim()
                        .isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        (c['description'] ?? '').toString(),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF4B5563),
                        ),
                      ),
                    ],
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _miniChip(
                          'Used: $used / ${maxUses > 0 ? maxUses : '∞'}',
                        ),
                        _miniChip('Per User: ${perUser > 0 ? perUser : '∞'}'),
                        if (minAmt > 0) _miniChip('Min ₹$minAmt'),
                        if ((c['applicable_plans'] ?? '')
                            .toString()
                            .trim()
                            .isNotEmpty)
                          _miniChip('Plans: ${c['applicable_plans']}'),
                        if (expRaw.isNotEmpty)
                          _miniChip('Exp: ${_fmtDate(expRaw)}'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _openCouponEditorModal(c),
                          icon: const Icon(Icons.edit_rounded, size: 15),
                          label: const Text(
                            'Edit',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: active
                                  ? const Color(0xFFFFF3E0)
                                  : const Color(0xFFECFDF5),
                              foregroundColor: active
                                  ? const Color(0xFFB45309)
                                  : greenActive,
                              elevation: 0,
                            ),
                            onPressed: () async {
                              try {
                                await AdminApi.instance.updateCoupon(cid, {
                                  'is_active': !active,
                                });
                                _toast(
                                  active ? 'Coupon paused' : 'Coupon activated',
                                );
                                await _loadAll(silent: true);
                              } catch (e) {
                                _toast(
                                  e.toString().replaceFirst('Exception: ', ''),
                                  error: true,
                                );
                              }
                            },
                            icon: Icon(
                              active
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 16,
                            ),
                            label: Text(
                              active ? 'Pause' : 'Activate',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.red,
                            size: 20,
                          ),
                          onPressed: () async {
                            try {
                              await AdminApi.instance.deleteCoupon(cid);
                              _toast('Coupon deleted');
                              await _loadAll(silent: true);
                            } catch (e) {
                              _toast(
                                e.toString().replaceFirst('Exception: ', ''),
                                error: true,
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Future<void> _openCouponEditorModal(Map<String, dynamic>? existing) async {
    final isEdit = existing != null;
    final cid = int.tryParse((existing?['id'] ?? '0').toString()) ?? 0;
    final codeCtrl = TextEditingController(
      text: (existing?['code'] ?? '').toString(),
    );
    final descCtrl = TextEditingController(
      text: (existing?['description'] ?? '').toString(),
    );
    String dtype =
        (existing?['discount_type'] ?? 'flat').toString() == 'percent'
        ? 'percent'
        : 'flat';
    final valCtrl = TextEditingController(
      text: (existing?['discount_value'] ?? '50').toString(),
    );
    final bonusCtrl = TextEditingController(
      text: (existing?['bonus_days'] ?? '0').toString(),
    );
    final minAmtCtrl = TextEditingController(
      text: (existing?['min_plan_amount'] ?? '0').toString(),
    );
    final plansCtrl = TextEditingController(
      text: (existing?['applicable_plans'] ?? '').toString(),
    );
    final maxUsesCtrl = TextEditingController(
      text: (existing?['max_uses'] ?? '0').toString(),
    );
    final perUserCtrl = TextEditingController(
      text: (existing?['per_user_limit'] ?? '1').toString(),
    );
    bool isActive = existing == null ? true : existing['is_active'] == true;
    bool saving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sCtx) {
        return StatefulBuilder(
          builder: (ctx, setS) {
            final mq = MediaQuery.of(ctx);
            return Container(
              constraints: BoxConstraints(maxHeight: mq.size.height * 0.88),
              padding: EdgeInsets.fromLTRB(
                16,
                14,
                16,
                16 + math.max(mq.viewInsets.bottom, mq.padding.bottom),
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isEdit
                          ? 'Edit Coupon ${existing['code']}'
                          : 'Create Promo Coupon',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: navyDark,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: codeCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Coupon Code (e.g. SAVE50, MONSOON)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: descCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: dtype,
                            decoration: const InputDecoration(
                              labelText: 'Type',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'flat',
                                child: Text('Flat (₹ Off)'),
                              ),
                              DropdownMenuItem(
                                value: 'percent',
                                child: Text('Percent (% Off)'),
                              ),
                            ],
                            onChanged: (v) => setS(() => dtype = v ?? 'flat'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: valCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: dtype == 'percent'
                                  ? 'Percent % Off'
                                  : 'Amount ₹ Off',
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: bonusCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Extra Bonus Days (0+)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: minAmtCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Min Plan ₹ (0=any)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: maxUsesCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Max Total Uses (0=∞)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: perUserCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Per Driver Limit',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: plansCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Eligible Plan Codes (comma, empty = all)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Coupon Active',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      value: isActive,
                      onChanged: (v) => setS(() => isActive = v),
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: orangeAccent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: saving
                          ? null
                          : () async {
                              setS(() => saving = true);
                              try {
                                final payload = {
                                  'code': codeCtrl.text.trim().toUpperCase(),
                                  'description': descCtrl.text.trim(),
                                  'discount_type': dtype,
                                  'discount_value':
                                      num.tryParse(valCtrl.text.trim()) ?? 0,
                                  'bonus_days':
                                      int.tryParse(bonusCtrl.text.trim()) ?? 0,
                                  'min_plan_amount':
                                      num.tryParse(minAmtCtrl.text.trim()) ?? 0,
                                  'max_uses':
                                      int.tryParse(maxUsesCtrl.text.trim()) ??
                                      0,
                                  'per_user_limit':
                                      int.tryParse(perUserCtrl.text.trim()) ??
                                      1,
                                  'applicable_plans': plansCtrl.text.trim(),
                                  'is_active': isActive,
                                };
                                if (isEdit) {
                                  await AdminApi.instance.updateCoupon(
                                    cid,
                                    payload,
                                  );
                                } else {
                                  await AdminApi.instance.createCoupon(payload);
                                }
                                if (sCtx.mounted) Navigator.pop(sCtx);
                                _toast(
                                  isEdit
                                      ? 'Coupon updated!'
                                      : 'Coupon created!',
                                );
                                await _loadAll(silent: true);
                              } catch (e) {
                                if (sCtx.mounted) setS(() => saving = false);
                                _toast(
                                  e.toString().replaceFirst('Exception: ', ''),
                                  error: true,
                                );
                              }
                            },
                      child: Text(
                        saving
                            ? 'Saving...'
                            : (isEdit ? 'Save Coupon' : 'Create Coupon'),
                        style: const TextStyle(fontWeight: FontWeight.w900),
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
    codeCtrl.dispose();
    descCtrl.dispose();
    valCtrl.dispose();
    bonusCtrl.dispose();
    minAmtCtrl.dispose();
    plansCtrl.dispose();
    maxUsesCtrl.dispose();
    perUserCtrl.dispose();
  }

  Widget _buildExpiryRemindersView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
      children: [
        _ExpiryReminderEditor(
          config: _config,
          status: _reminderStatus,
          onSave: (payload) async {
            try {
              await AdminApi.instance.updateConfig(payload);
              _toast('Expiry reminder schedule saved!');
              await _loadAll(silent: true);
            } catch (e) {
              _toast(e.toString().replaceFirst('Exception: ', ''), error: true);
            }
          },
          onRunNow: () async {
            try {
              final res = await AdminApi.instance.runRemindersNow();
              final r = res['result'] is Map
                  ? Map<String, dynamic>.from(res['result'])
                  : <String, dynamic>{};
              _toast(
                'Reminders sent: ${r['sentCount'] ?? 0} (checked ${r['checkedUsers'] ?? 0} due drivers)',
              );
              await _loadAll(silent: true);
            } catch (e) {
              _toast(e.toString().replaceFirst('Exception: ', ''), error: true);
            }
          },
        ),
      ],
    );
  }

  Widget _buildSmartLocationControlView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
      children: [
        _SmartLocationEditor(
          config: _config,
          onSave: (payload) async {
            try {
              await AdminApi.instance.updateConfig(payload);
              _toast('Smart OSM Map & Feature rules updated live!');
              await _loadAll(silent: true);
            } catch (e) {
              _toast(e.toString().replaceFirst('Exception: ', ''), error: true);
            }
          },
        ),
        const SizedBox(height: 12),
        _LocationAnalyticsAndPacksCard(onToast: _toast),
      ],
    );
  }

  Widget _buildSupportTicketsView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
      children: [
        _SupportChannelsConfigCard(
          config: _config,
          onSave: (payload) async {
            try {
              await AdminApi.instance.updateConfig(payload);
              _toast('Support channels updated live in Driver App!');
              await _loadAll(silent: true);
            } catch (e) {
              _toast(e.toString().replaceFirst('Exception: ', ''), error: true);
            }
          },
        ),
        if (_tickets.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: Text(
                'No support tickets yet.',
                style: TextStyle(color: Color(0xFF6B7280)),
              ),
            ),
          )
        else
          ..._tickets.map((t) {
            final id = int.tryParse((t['id'] ?? '').toString()) ?? 0;
            final msgs = _toMapList(t['messages']);
            final status = (t['status'] ?? 'open').toString();
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: const Color(0xFFE7E5DF)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '#$id • ${t['subject']}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                            color: navyDark,
                          ),
                        ),
                      ),
                      if (t['user_status'] == 'blocked') ...[
                        _badgePill('BLOCKED', Colors.red),
                        const SizedBox(width: 6),
                      ],
                      _badgePill(
                        status.toUpperCase(),
                        status == 'open' ? orangeAccent : greenActive,
                      ),
                    ],
                  ),
                  Text(
                    '${t['display_name'] ?? 'Driver'} (${t['email'] ?? ''}) • ${t['mobile'] ?? ''}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...msgs.map(
                    (m) => Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 4),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: m['sender_role'] == 'admin'
                            ? const Color(0xFFFFF3E0)
                            : bgCream,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        '${m['sender_role'].toString().toUpperCase()}: ${m['message']}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: orangeAccent,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => _openTicketReplyDialog(
                            id,
                            (t['subject'] ?? '').toString(),
                          ),
                          icon: const Icon(Icons.reply_rounded, size: 16),
                          label: const Text(
                            'Reply',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                      if (t['user_status'] == 'blocked' &&
                          t['user_id'] != null) ...[
                        const SizedBox(width: 6),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: greenActive,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () async {
                            final uid =
                                int.tryParse((t['user_id'] ?? 0).toString()) ??
                                0;
                            if (uid <= 0) return;
                            await AdminApi.instance.updateUser(uid, {
                              'status': 'active',
                            });
                            _toast('Driver unblocked & notified!');
                            await _loadAll(silent: true);
                          },
                          child: const Text(
                            'Unblock',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      OutlinedButton(
                        onPressed: () async {
                          final next = status == 'closed' ? 'open' : 'closed';
                          await AdminApi.instance.updateTicketStatus(id, next);
                          _toast('Ticket $next');
                          await _loadAll(silent: true);
                        },
                        child: Text(
                          status == 'closed' ? 'Reopen' : 'Close',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildCitiesView() {
    return RefreshIndicator(
      onRefresh: () => _loadAll(silent: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
        children: [
          _whiteCard(
            title: 'City Management (${_cities.length})',
            icon: Icons.location_city_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Cities added & enabled here automatically appear in the Driver App first-open dropdown and profile.',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF5E6D82)),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: orangeAccent,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _openCityEditorModal(),
                    icon: const Icon(Icons.add_location_alt_rounded, size: 18),
                    label: const Text(
                      'Add New City',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_cities.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'No cities configured yet.',
                  style: TextStyle(color: Color(0xFF6B7280)),
                ),
              ),
            )
          else
            ..._cities.map((c) {
              final id = int.tryParse((c['id'] ?? '').toString()) ?? 0;
              final name = (c['name'] ?? '').toString();
              final isActive = c['is_active'] == true;
              final sortOrder =
                  int.tryParse((c['sort_order'] ?? 0).toString()) ?? 0;
              final driverCount =
                  int.tryParse((c['driver_count'] ?? 0).toString()) ?? 0;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: isActive
                        ? const Color(0xFFE7E5DF)
                        : Colors.red.withOpacity(0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '📍 $name',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                              color: navyDark,
                            ),
                          ),
                        ),
                        _badgePill(
                          isActive ? 'ACTIVE' : 'INACTIVE',
                          isActive ? greenActive : Colors.red,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        _miniChip('ID: #$id'),
                        _miniChip('Drivers: $driverCount', color: navyDark),
                        _miniChip('Sort: $sortOrder'),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _openCityEditorModal(city: c),
                            icon: const Icon(Icons.edit_rounded, size: 15),
                            label: const Text(
                              'Edit',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isActive
                                  ? const Color(0xFFB91C1C)
                                  : greenActive,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () async {
                              try {
                                await AdminApi.instance.updateCity(id, {
                                  'is_active': !isActive,
                                });
                                _toast(
                                  isActive
                                      ? '$name deactivated'
                                      : '$name activated',
                                );
                                await _loadAll(silent: true);
                              } catch (e) {
                                _toast(
                                  e.toString().replaceFirst('Exception: ', ''),
                                  error: true,
                                );
                              }
                            },
                            icon: Icon(
                              isActive
                                  ? Icons.pause_circle_outline_rounded
                                  : Icons.play_circle_outline_rounded,
                              size: 15,
                            ),
                            label: Text(
                              isActive ? 'Deactivate' : 'Activate',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xFFFEE2E2),
                          ),
                          onPressed: () async {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (dCtx) => AlertDialog(
                                title: Text(
                                  'Delete $name?',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    color: navyDark,
                                  ),
                                ),
                                content: Text(
                                  driverCount > 0
                                      ? '$driverCount driver(s) currently selected this city. Deleting removes it from the dropdown list.'
                                      : 'Remove "$name" from the operating cities list?',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(dCtx, false),
                                    child: const Text('Cancel'),
                                  ),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red,
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () => Navigator.pop(dCtx, true),
                                    child: const Text('Delete'),
                                  ),
                                ],
                              ),
                            );
                            if (confirm != true) return;
                            try {
                              await AdminApi.instance.deleteCity(id);
                              _toast('$name deleted');
                              await _loadAll(silent: true);
                            } catch (e) {
                              _toast(
                                e.toString().replaceFirst('Exception: ', ''),
                                error: true,
                              );
                            }
                          },
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.red,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Future<void> _openCityEditorModal({Map<String, dynamic>? city}) async {
    final isEdit = city != null;
    final nameCtrl = TextEditingController(
      text: (city?['name'] ?? '').toString(),
    );
    final sortCtrl = TextEditingController(
      text: (city?['sort_order'] ?? ((_cities.length + 1) * 10)).toString(),
    );
    bool isActive = city != null ? city['is_active'] == true : true;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(
            isEdit ? 'Edit City: ${city['name']}' : 'Add New City',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 16,
              color: navyDark,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'City Name (e.g. Ahmedabad)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: sortCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Sort Order (smaller = top)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Active (visible in driver app)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  value: isActive,
                  activeColor: orangeAccent,
                  onChanged: (v) => setS(() => isActive = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: orangeAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: saving
                  ? null
                  : () async {
                      final cleanName = nameCtrl.text.trim();
                      if (cleanName.isEmpty) {
                        _toast('Enter a city name', error: true);
                        return;
                      }
                      setS(() => saving = true);
                      final payload = {
                        'name': cleanName,
                        'sort_order': int.tryParse(sortCtrl.text.trim()) ?? 0,
                        'is_active': isActive,
                      };
                      try {
                        if (isEdit) {
                          final id =
                              int.tryParse((city['id'] ?? '').toString()) ?? 0;
                          await AdminApi.instance.updateCity(id, payload);
                          _toast('City updated ($cleanName)');
                        } else {
                          await AdminApi.instance.createCity(payload);
                          _toast('City added ($cleanName)');
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadAll(silent: true);
                      } catch (e) {
                        setS(() => saving = false);
                        _toast(
                          e.toString().replaceFirst('Exception: ', ''),
                          error: true,
                        );
                      }
                    },
              child: Text(
                saving ? 'Saving...' : (isEdit ? 'Save Changes' : 'Add City'),
              ),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    sortCtrl.dispose();
  }

  Future<void> _openTicketReplyDialog(int ticketId, String subject) async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Reply: $subject',
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 15,
            color: navyDark,
          ),
        ),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Reply message',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: orangeAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              await AdminApi.instance.replyTicket(ticketId, ctrl.text.trim());
              if (ctx.mounted) Navigator.pop(ctx);
              _toast('Reply sent & user notified!');
              await _loadAll(silent: true);
            },
            child: const Text('Send'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  String _fmtFullTime(dynamic raw) {
    if (raw == null) return '—';
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return raw.toString();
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
    final hr12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final ap = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}, $hr12:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')} $ap';
  }

  Future<void> _openDriverOrdersModal(int userId, String driverName) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        List<Map<String, dynamic>> orders = [];
        bool loaded = false;
        bool fetching = true;
        String? err;

        return StatefulBuilder(
          builder: (ctx, setS) {
            Future<void> loadOrders() async {
              setS(() {
                fetching = true;
                err = null;
              });
              try {
                final res = await AdminApi.instance.getUserOrders(userId);
                if (sheetCtx.mounted) {
                  setS(() {
                    orders = _toMapList(res['orders']);
                    fetching = false;
                  });
                }
              } catch (e) {
                if (sheetCtx.mounted) {
                  setS(() {
                    err = e.toString().replaceFirst('Exception: ', '');
                    fetching = false;
                  });
                }
              }
            }

            if (!loaded) {
              loaded = true;
              loadOrders();
            }

            return Container(
              height: MediaQuery.of(ctx).size.height * 0.84,
              padding: EdgeInsets.fromLTRB(
                14,
                14,
                14,
                14 + MediaQuery.of(ctx).padding.bottom,
              ),
              decoration: const BoxDecoration(
                color: bgCream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.receipt_long_rounded,
                        color: orangeAccent,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Orders — $driverName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w900,
                            color: navyDark,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.refresh_rounded,
                          color: navyDark,
                        ),
                        onPressed: fetching ? null : loadOrders,
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(sheetCtx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: fetching && orders.isEmpty
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: orangeAccent,
                            ),
                          )
                        : err != null
                        ? Center(
                            child: Text(
                              err!,
                              style: const TextStyle(color: Colors.red),
                            ),
                          )
                        : orders.isEmpty
                        ? const Center(
                            child: Text(
                              'No orders accepted yet for this driver.',
                              style: TextStyle(color: Color(0xFF6B7280)),
                            ),
                          )
                        : ListView.builder(
                            itemCount: orders.length,
                            itemBuilder: (_, idx) {
                              final o = orders[idx];
                              final plat = (o['platform'] ?? 'ORDER')
                                  .toString()
                                  .toUpperCase();
                              final sub = (o['sub_type'] ?? '')
                                  .toString()
                                  .trim();
                              final fare = o['fare'];
                              final fareStr = fare != null
                                  ? '₹${num.tryParse(fare.toString())?.toInt() ?? fare}'
                                  : 'Any';
                              final pickAddr = (o['pickup_address'] ?? '')
                                  .toString()
                                  .trim();
                              final dropAddr = (o['drop_address'] ?? '')
                                  .toString()
                                  .trim();
                              final pickKm = o['pickup_km']?.toString() ?? '';
                              final dropKm = o['drop_km']?.toString() ?? '';
                              final acceptedStr = _fmtFullTime(
                                o['accepted_at'] ?? o['created_at'],
                              );

                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(13),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: const Color(0xFFE7E5DF),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        _badgePill(plat, navyDark),
                                        if (sub.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              sub,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFF4B5563),
                                              ),
                                            ),
                                          ),
                                        ] else
                                          const Spacer(),
                                        _badgePill(fareStr, greenActive),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '🕒 $acceptedStr',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF6B7280),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '📍 Pickup: ${pickAddr.isNotEmpty ? pickAddr : "Not captured"}${pickKm.isNotEmpty ? " ($pickKm km)" : ""}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: navyDark,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '🏁 Drop: ${dropAddr.isNotEmpty ? dropAddr : "Not captured"}${dropKm.isNotEmpty ? " ($dropKm km)" : ""}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF374151),
                                      ),
                                    ),
                                    if ((o['log_text'] ?? '')
                                        .toString()
                                        .isNotEmpty) ...[
                                      const SizedBox(height: 5),
                                      Text(
                                        o['log_text'].toString(),
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: Color(0xFF6B7280),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _handleAdminNotifAction(Map<String, dynamic> alert) async {
    final aid = int.tryParse((alert['id'] ?? 0).toString()) ?? 0;
    if (aid > 0 && alert['is_read'] != true) {
      AdminApi.instance
          .markAdminNotificationRead(aid)
          .catchError((_) => <String, dynamic>{});
    }
    final actionType = (alert['action_type'] ?? 'none').toString();
    final rawPayload = alert['action_payload'];
    final payload = rawPayload is Map
        ? Map<String, dynamic>.from(rawPayload)
        : <String, dynamic>{};

    if (!mounted) return;
    switch (actionType) {
      case 'open_ticket':
        setState(() {
          _navIdx = 3;
          _controlSubTab = 6;
        });
        await _loadAll(silent: true);
        break;
      case 'open_driver':
        final email = (payload['userEmail'] ?? payload['driverName'] ?? '')
            .toString();
        setState(() {
          _navIdx = 1;
          if (email.isNotEmpty) _driverSearch = email;
        });
        await _loadAll(silent: true);
        break;
      case 'open_payment':
        setState(() {
          _navIdx = 2;
          _plansPaySubTab = 1;
        });
        await _loadAll(silent: true);
        break;
      case 'open_driver_orders':
        final oidUser = int.tryParse((payload['userId'] ?? 0).toString()) ?? 0;
        final dName =
            (payload['driverName'] ??
                    payload['userEmail'] ??
                    'Driver #$oidUser')
                .toString();
        if (oidUser > 0) {
          await _openDriverOrdersModal(oidUser, dName);
        }
        break;
      default:
        await _openAdminAlertsSheet();
    }
  }

  Future<void> _openAdminAlertsSheet() async {
    await _loadAll(silent: true);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setS) => Container(
          height: MediaQuery.of(ctx).size.height * 0.84,
          padding: EdgeInsets.fromLTRB(
            14,
            14,
            14,
            14 + MediaQuery.of(ctx).padding.bottom,
          ),
          decoration: const BoxDecoration(
            color: bgCream,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.notifications_active_rounded,
                    color: orangeAccent,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Admin Alerts (${_unreadAlertCount} unread)',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: navyDark,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _adminAlerts.isEmpty
                        ? null
                        : () async {
                            await AdminApi.instance
                                .markAllAdminNotificationsRead();
                            await _loadAll(silent: true);
                            if (sheetCtx.mounted) setS(() {});
                          },
                    child: const Text(
                      'Mark All Read',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Notification Rules',
                    icon: const Icon(
                      Icons.tune_rounded,
                      color: navyDark,
                      size: 20,
                    ),
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      setState(() {
                        _navIdx = 3;
                        _controlSubTab = 8;
                      });
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(sheetCtx),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: _adminAlerts.isEmpty
                    ? const Center(
                        child: Text(
                          'No alerts yet.',
                          style: TextStyle(color: Color(0xFF6B7280)),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _adminAlerts.length,
                        itemBuilder: (_, idx) {
                          final a = _adminAlerts[idx];
                          final aid =
                              int.tryParse((a['id'] ?? 0).toString()) ?? 0;
                          final unread = a['is_read'] != true;
                          final actionType = (a['action_type'] ?? 'none')
                              .toString();
                          final p = a['action_payload'] is Map
                              ? Map<String, dynamic>.from(a['action_payload'])
                              : <String, dynamic>{};
                          final ticketId =
                              int.tryParse((p['ticketId'] ?? 0).toString()) ??
                              0;
                          final userId =
                              int.tryParse((p['userId'] ?? 0).toString()) ?? 0;
                          final isBlockedUser =
                              (p['userStatus'] ?? '').toString() == 'blocked';

                          return GestureDetector(
                            onTap: () {
                              Navigator.pop(sheetCtx);
                              _handleAdminNotifAction(a);
                            },
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: unread
                                    ? const Color(0xFFFFF8F1)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: unread
                                      ? orangeAccent
                                      : const Color(0xFFE7E5DF),
                                  width: unread ? 1.4 : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${unread ? '🟠 ' : ''}${a['title'] ?? 'Alert'}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13.5,
                                            color: navyDark,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        _fmtDate(a['created_at']),
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: Color(0xFF6B7280),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if ((a['body'] ?? '')
                                      .toString()
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      a['body'].toString(),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF4B5563),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      if (actionType == 'open_ticket' &&
                                          ticketId > 0) ...[
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: orangeAccent,
                                            foregroundColor: Colors.white,
                                          ),
                                          onPressed: () async {
                                            if (aid > 0)
                                              await AdminApi.instance
                                                  .markAdminNotificationRead(
                                                    aid,
                                                  );
                                            if (sheetCtx.mounted)
                                              Navigator.pop(sheetCtx);
                                            await _openTicketReplyDialog(
                                              ticketId,
                                              (a['title'] ??
                                                      'Ticket #$ticketId')
                                                  .toString(),
                                            );
                                          },
                                          icon: const Icon(
                                            Icons.reply_rounded,
                                            size: 15,
                                          ),
                                          label: const Text(
                                            'Reply',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        OutlinedButton(
                                          onPressed: () {
                                            Navigator.pop(sheetCtx);
                                            _handleAdminNotifAction(a);
                                          },
                                          child: const Text(
                                            'Open Ticket',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        if (isBlockedUser && userId > 0)
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: greenActive,
                                              foregroundColor: Colors.white,
                                            ),
                                            onPressed: () async {
                                              await AdminApi.instance
                                                  .updateUser(userId, {
                                                    'status': 'active',
                                                  });
                                              if (aid > 0)
                                                await AdminApi.instance
                                                    .markAdminNotificationRead(
                                                      aid,
                                                    );
                                              _toast(
                                                'Driver unblocked & notified!',
                                              );
                                              await _loadAll(silent: true);
                                              if (sheetCtx.mounted) setS(() {});
                                            },
                                            child: const Text(
                                              'Unblock Driver',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                      ] else if (actionType == 'open_driver' &&
                                          userId > 0) ...[
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: greenActive,
                                            foregroundColor: Colors.white,
                                          ),
                                          onPressed: () async {
                                            await AdminApi.instance.updateUser(
                                              userId,
                                              {'photoStatus': 'approved'},
                                            );
                                            if (aid > 0)
                                              await AdminApi.instance
                                                  .markAdminNotificationRead(
                                                    aid,
                                                  );
                                            _toast('Selfie approved!');
                                            await _loadAll(silent: true);
                                            if (sheetCtx.mounted) setS(() {});
                                          },
                                          icon: const Icon(
                                            Icons.verified_rounded,
                                            size: 15,
                                          ),
                                          label: const Text(
                                            'Approve Photo',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        OutlinedButton(
                                          onPressed: () {
                                            Navigator.pop(sheetCtx);
                                            _handleAdminNotifAction(a);
                                          },
                                          child: const Text(
                                            'View Driver',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ] else if (actionType ==
                                              'open_driver_orders' &&
                                          userId > 0) ...[
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: orangeAccent,
                                            foregroundColor: Colors.white,
                                          ),
                                          onPressed: () {
                                            Navigator.pop(sheetCtx);
                                            _handleAdminNotifAction(a);
                                          },
                                          icon: const Icon(
                                            Icons.receipt_long_rounded,
                                            size: 15,
                                          ),
                                          label: const Text(
                                            'View Order Details',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ] else if (actionType ==
                                          'open_payment') ...[
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: orangeAccent,
                                            foregroundColor: Colors.white,
                                          ),
                                          onPressed: () {
                                            Navigator.pop(sheetCtx);
                                            _handleAdminNotifAction(a);
                                          },
                                          child: const Text(
                                            'View Payments',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                      if (unread && aid > 0)
                                        TextButton(
                                          onPressed: () async {
                                            await AdminApi.instance
                                                .markAdminNotificationRead(aid);
                                            await _loadAll(silent: true);
                                            if (sheetCtx.mounted) setS(() {});
                                          },
                                          child: const Text(
                                            'Mark Read',
                                            style: TextStyle(fontSize: 11.5),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openQuickPushDialog(int userId, String userName) async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    String actionType = 'none';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(
            'Notify $userName',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 16,
              color: navyDark,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: bodyCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Message'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: actionType,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Tap Action'),
                  items: const [
                    DropdownMenuItem(value: 'none', child: Text('Info Only')),
                    DropdownMenuItem(
                      value: 'open_plans',
                      child: Text('Open Plans Screen'),
                    ),
                    DropdownMenuItem(
                      value: 'open_ticket',
                      child: Text('Open Support Tickets'),
                    ),
                    DropdownMenuItem(
                      value: 'open_profile',
                      child: Text('Open Driver Profile'),
                    ),
                    DropdownMenuItem(
                      value: 'app_update',
                      child: Text('Open App Update'),
                    ),
                    DropdownMenuItem(
                      value: 'open_url',
                      child: Text('Open External URL'),
                    ),
                  ],
                  onChanged: (v) => setD(() => actionType = v ?? 'none'),
                ),
                if (actionType == 'open_url') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: urlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'External URL (https://...)',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: orangeAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty ||
                    bodyCtrl.text.trim().isEmpty)
                  return;
                try {
                  final res = await AdminApi.instance.sendNotification({
                    'title': titleCtrl.text.trim(),
                    'body': bodyCtrl.text.trim(),
                    'targetType': 'user',
                    'targetValue': userId.toString(),
                    'actionType': actionType,
                    if (actionType == 'open_url')
                      'actionUrl': urlCtrl.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  _toast(
                    'Notification sent (FCM: ${res['pushResult']?['sentCount'] ?? 0})',
                  );
                } catch (e) {
                  _toast(
                    e.toString().replaceFirst('Exception: ', ''),
                    error: true,
                  );
                }
              },
              child: const Text('Send'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    bodyCtrl.dispose();
    urlCtrl.dispose();
  }

  Future<void> _openGrantPlanModal(String prefillUser) async {
    final userCtrl = TextEditingController(text: prefillUser);
    final daysCtrl = TextEditingController(text: '30');
    final reasonCtrl = TextEditingController();
    String selectedPlan = 'vip';
    String mode = 'replace';
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          top: false,
          child: Container(
            padding: EdgeInsets.fromLTRB(
              16,
              14,
              16,
              16 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '🎁 Grant Plan to Driver',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: navyDark,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: userCtrl,
                    decoration: const InputDecoration(
                      labelText: 'User ID or Email',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: selectedPlan,
                    decoration: const InputDecoration(
                      labelText: 'Plan Tier',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'vip', child: Text('VIP')),
                      DropdownMenuItem(value: 'trial', child: Text('Trial')),
                      DropdownMenuItem(
                        value: 'free',
                        child: Text('Free (Revoke)'),
                      ),
                    ],
                    onChanged: (v) => setS(() => selectedPlan = v ?? 'vip'),
                  ),
                  if (selectedPlan != 'free') ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      children: [7, 30, 90, 365]
                          .map(
                            (d) => ActionChip(
                              label: Text('${d}d'),
                              onPressed: () =>
                                  setS(() => daysCtrl.text = d.toString()),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: daysCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Duration (Days)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: mode,
                      decoration: const InputDecoration(
                        labelText: 'Apply Mode',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'replace',
                          child: Text('Set expiry from today'),
                        ),
                        DropdownMenuItem(
                          value: 'extend',
                          child: Text('Extend existing expiry (+days)'),
                        ),
                      ],
                      onChanged: (v) => setS(() => mode = v ?? 'replace'),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Reason / Note (optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: orangeAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    onPressed: saving
                        ? null
                        : () async {
                            final u = userCtrl.text.trim();
                            final days =
                                int.tryParse(daysCtrl.text.trim()) ?? 0;
                            if (u.isEmpty ||
                                (selectedPlan != 'free' && days < 1)) {
                              _toast(
                                'Enter valid User ID/Email and days',
                                error: true,
                              );
                              return;
                            }
                            setS(() => saving = true);
                            try {
                              await AdminApi.instance.grantPlan({
                                'user_id': u,
                                'plan': selectedPlan,
                                'days': selectedPlan == 'free' ? 0 : days,
                                'mode': mode,
                                'reason': reasonCtrl.text.trim(),
                              });
                              if (ctx.mounted) Navigator.pop(ctx);
                              _toast('Plan updated for $u');
                              await _loadAll(silent: true);
                            } catch (e) {
                              setS(() => saving = false);
                              _toast(
                                e.toString().replaceFirst('Exception: ', ''),
                                error: true,
                              );
                            }
                          },
                    child: Text(
                      saving ? 'Saving...' : '✅ Apply Plan',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    userCtrl.dispose();
    daysCtrl.dispose();
    reasonCtrl.dispose();
  }

  Future<void> _openPlanEditorModal(Map<String, dynamic>? existing) async {
    final isEdit = existing != null;
    final codeCtrl = TextEditingController(
      text: isEdit ? (existing['code'] ?? '').toString() : '',
    );
    final nameCtrl = TextEditingController(
      text: isEdit ? (existing['name'] ?? '').toString() : '',
    );
    final priceCtrl = TextEditingController(
      text: isEdit ? (existing['price_inr'] ?? '99').toString() : '99',
    );
    final daysCtrl = TextEditingController(
      text: isEdit ? (existing['duration_days'] ?? '30').toString() : '30',
    );
    final badgeCtrl = TextEditingController(
      text: isEdit ? (existing['badge'] ?? '').toString() : '',
    );
    final sortCtrl = TextEditingController(
      text: isEdit
          ? (existing['sort_order'] ?? '1').toString()
          : '${_plans.length + 1}',
    );
    final descCtrl = TextEditingController(
      text: isEdit ? (existing['description'] ?? '').toString() : '',
    );
    final featCtrl = TextEditingController(
      text: isEdit ? _toStringList(existing['features']).join('\n') : '',
    );
    String grantPlan = isEdit
        ? (existing['grant_plan'] ?? 'vip').toString()
        : 'vip';
    bool isActive = isEdit ? existing['is_active'] != false : true;
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AnimatedPadding(
          duration: const Duration(milliseconds: 120),
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.84,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            isEdit
                                ? '✏️ Edit Plan: ${existing['name']}'
                                : '➕ Create New Plan',
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              color: navyDark,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: navyDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: codeCtrl,
                            decoration: const InputDecoration(
                              labelText:
                                  'Plan Code (e.g. trial_7d, vip_monthly)',
                              helperText:
                                  'Unique code for this plan (editable)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Display Name',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: priceCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Price (₹ INR)',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: daysCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Days',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  value: grantPlan,
                                  decoration: const InputDecoration(
                                    labelText: 'Tier',
                                    border: OutlineInputBorder(),
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'trial',
                                      child: Text('Trial'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'vip',
                                      child: Text('VIP'),
                                    ),
                                  ],
                                  onChanged: (v) =>
                                      setS(() => grantPlan = v ?? 'vip'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: badgeCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Badge (POPULAR)',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: sortCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Sort Order',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    isActive ? 'Active' : 'Deactivated',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: isActive
                                          ? greenActive
                                          : Colors.red,
                                    ),
                                  ),
                                  activeColor: greenActive,
                                  value: isActive,
                                  onChanged: (v) => setS(() => isActive = v),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: descCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Description',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: featCtrl,
                            maxLines: 4,
                            decoration: const InputDecoration(
                              labelText: 'Features (one per line)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: navyDark,
                              side: const BorderSide(color: Color(0xFFD1D5DB)),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: saving ? null : () => Navigator.pop(ctx),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: orangeAccent,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: saving
                                ? null
                                : () async {
                                    setS(() => saving = true);
                                    try {
                                      final payload = {
                                        'code': codeCtrl.text.trim(),
                                        'name': nameCtrl.text.trim(),
                                        'price_inr':
                                            num.tryParse(
                                              priceCtrl.text.trim(),
                                            ) ??
                                            0,
                                        'duration_days':
                                            int.tryParse(
                                              daysCtrl.text.trim(),
                                            ) ??
                                            30,
                                        'grant_plan': grantPlan,
                                        'badge': badgeCtrl.text.trim(),
                                        'sort_order':
                                            int.tryParse(
                                              sortCtrl.text.trim(),
                                            ) ??
                                            1,
                                        'is_active': isActive,
                                        'description': descCtrl.text.trim(),
                                        'features': featCtrl.text
                                            .split('\n')
                                            .map((e) => e.trim())
                                            .where((e) => e.isNotEmpty)
                                            .toList(),
                                      };
                                      if (isEdit) {
                                        final id =
                                            int.tryParse(
                                              (existing['id'] ?? '').toString(),
                                            ) ??
                                            0;
                                        await AdminApi.instance.updatePlan(
                                          id,
                                          payload,
                                        );
                                        _toast('Plan updated!');
                                      } else {
                                        await AdminApi.instance.createPlan(
                                          payload,
                                        );
                                        _toast('Plan created!');
                                      }
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      await _loadAll(silent: true);
                                    } catch (e) {
                                      setS(() => saving = false);
                                      _toast(
                                        e.toString().replaceFirst(
                                          'Exception: ',
                                          '',
                                        ),
                                        error: true,
                                      );
                                    }
                                  },
                            child: Text(
                              saving ? 'Saving...' : '💾 Save Plan',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    codeCtrl.dispose();
    nameCtrl.dispose();
    priceCtrl.dispose();
    daysCtrl.dispose();
    badgeCtrl.dispose();
    sortCtrl.dispose();
    descCtrl.dispose();
    featCtrl.dispose();
  }

  // ── Shared UI Helpers ──────────────────────────────────────────────────────

  List<String> _toStringList(dynamic raw) {
    if (raw is List)
      return raw
          .map((e) => e.toString())
          .where((s) => s.trim().isNotEmpty)
          .toList();
    return [];
  }

  Widget _subTabBtn(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: active ? navyDark : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? orangeAccent : const Color(0xFFE5E7EB),
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
            color: active ? orangeAccent : navyDark,
          ),
        ),
      ),
    );
  }

  Widget _kpiCard(String label, String value, IconData icon, Color accent) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE7E5DF)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF6B7280),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: accent,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _whiteCard({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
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
              Icon(icon, color: orangeAccent, size: 19),
              const SizedBox(width: 7),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w900,
                  color: navyDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _kvRow(String k, String v) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFF1F0EC))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            k,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: navyDark,
            ),
          ),
          Text(
            v,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              color: Color(0xFF4B5563),
            ),
          ),
        ],
      ),
    );
  }

  Widget _badgePill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
    );
  }

  Widget _miniChip(String text, {Color? color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgCream,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color ?? navyDark,
        ),
      ),
    );
  }

  Widget _buildBottomNav() {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Container(
      height: 64 + bottomInset,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.07),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _navBtn(0, Icons.dashboard_rounded, 'Overview'),
          _navBtn(1, Icons.people_alt_rounded, 'Drivers'),
          _navBtn(2, Icons.workspace_premium_rounded, 'Plans & Pay'),
          _navBtn(3, Icons.tune_rounded, 'Control'),
        ],
      ),
    );
  }

  Widget _navBtn(int idx, IconData icon, String label) {
    final active = _navIdx == idx;
    return GestureDetector(
      onTap: () => setState(() => _navIdx = idx),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? navyDark : Colors.transparent,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: active ? orangeAccent : navyDark, size: 20),
            const SizedBox(height: 1.5),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                color: active ? orangeAccent : navyDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Sub-Editors ──────────────────────────────────────────────────────────────

class _PlanGateEditor extends StatefulWidget {
  final String initialGateway;
  final bool initialRequireSub;
  final String initialTrialDays;
  final Future<void> Function(String gateway, bool reqSub, int newUserTrialDays)
  onSave;

  const _PlanGateEditor({
    required this.initialGateway,
    required this.initialRequireSub,
    required this.initialTrialDays,
    required this.onSave,
  });

  @override
  State<_PlanGateEditor> createState() => _PlanGateEditorState();
}

class _PlanGateEditorState extends State<_PlanGateEditor> {
  late String _gateway;
  late bool _reqSub;
  late TextEditingController _trialDaysCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _gateway = widget.initialGateway == 'ekqr' ? 'ekqr' : 'eaglepay';
    _reqSub = widget.initialRequireSub;
    _trialDaysCtrl = TextEditingController(text: widget.initialTrialDays);
  }

  @override
  void didUpdateWidget(covariant _PlanGateEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialGateway != widget.initialGateway) {
      _gateway = widget.initialGateway == 'ekqr' ? 'ekqr' : 'eaglepay';
    }
    if (oldWidget.initialRequireSub != widget.initialRequireSub) {
      _reqSub = widget.initialRequireSub;
    }
    if (oldWidget.initialTrialDays != widget.initialTrialDays) {
      _trialDaysCtrl.text = widget.initialTrialDays;
    }
  }

  @override
  void dispose() {
    _trialDaysCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          value: _gateway,
          decoration: const InputDecoration(
            labelText: 'Active Payment Gateway (Shown in User App)',
            border: OutlineInputBorder(),
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          items: const [
            DropdownMenuItem(
              value: 'eaglepay',
              child: Text('🦅 Eagle Pay (Brand: RIDOVEXA)'),
            ),
            DropdownMenuItem(
              value: 'ekqr',
              child: Text('⚡ EkQR UPI (Direct Paytm QR)'),
            ),
          ],
          onChanged: (v) => setState(() => _gateway = v ?? 'eaglepay'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Require Active Plan (Unlimited Mode)',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
          ),
          subtitle: const Text(
            'Unlimited orders with active plan/key; locked if free/expired',
            style: TextStyle(fontSize: 11),
          ),
          value: _reqSub,
          onChanged: (v) => setState(() => _reqSub = v),
        ),
        TextField(
          controller: _trialDaysCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'New User Free Trial Days (0 = Off)',
            helperText: 'Auto-grants Trial plan when a new driver completes registration',
            border: OutlineInputBorder(),
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
        const SizedBox(height: 10),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: navyDark,
            foregroundColor: Colors.white,
          ),
          onPressed: _saving
              ? null
              : () async {
                  setState(() => _saving = true);
                  await widget.onSave(
                    _gateway,
                    _reqSub,
                    int.tryParse(_trialDaysCtrl.text.trim()) ?? 0,
                  );
                  if (mounted) setState(() => _saving = false);
                },
          child: Text(
            _saving ? 'Saving...' : 'Save Gateway & Gate Live',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class _ExpiryReminderEditor extends StatefulWidget {
  final Map<String, dynamic> config;
  final Map<String, dynamic> status;
  final Future<void> Function(Map<String, dynamic> payload) onSave;
  final Future<void> Function() onRunNow;

  const _ExpiryReminderEditor({
    required this.config,
    required this.status,
    required this.onSave,
    required this.onRunNow,
  });

  @override
  State<_ExpiryReminderEditor> createState() => _ExpiryReminderEditorState();
}

class _ExpiryReminderEditorState extends State<_ExpiryReminderEditor> {
  late bool _enabled;
  late TextEditingController _hoursCtrl;
  late TextEditingController _titleCtrl;
  late TextEditingController _bodyCtrl;
  bool _saving = false;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    final c = widget.config;
    _enabled = c['auto_expiry_reminder_enabled'] != false;
    _hoursCtrl = TextEditingController(
      text: (c['expiry_reminder_hours'] ?? '72,24').toString(),
    );
    _titleCtrl = TextEditingController(
      text:
          (c['expiry_reminder_title'] ??
                  '⏳ Your RIDOVEXA {plan} Plan Expires Soon!')
              .toString(),
    );
    _bodyCtrl = TextEditingController(
      text:
          (c['expiry_reminder_body'] ??
                  'Only {time_left} remaining. Renew now to keep unlimited auto-accept running.')
              .toString(),
    );
  }

  @override
  void dispose() {
    _hoursCtrl.dispose();
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dueCount = widget.status['dueCount'] ?? 0;
    final st = widget.status['status'] is Map
        ? Map<String, dynamic>.from(widget.status['status'])
        : <String, dynamic>{};
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE7E5DF)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '⏳ Auto Expiry Reminder Scheduler',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w900,
                  color: navyDark,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Automatically scans expiring plans every hour and sends FCM push + clickable notification to Renew Plans without duplicates.',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF5E6D82)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Hourly Auto-Reminder Cron ON',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                value: _enabled,
                activeColor: orangeAccent,
                onChanged: (v) => setState(() => _enabled = v),
              ),
              TextField(
                controller: _hoursCtrl,
                decoration: const InputDecoration(
                  labelText: 'Trigger Hours Before Expiry (comma separated, e.g. 72,24)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Push Title ({plan}, {time_left}, {name})',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _bodyCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Push Body ({plan}, {time_left}, {name})',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: orangeAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: _saving
                    ? null
                    : () async {
                        setState(() => _saving = true);
                        await widget.onSave({
                          'auto_expiry_reminder_enabled': _enabled,
                          'expiry_reminder_hours': _hoursCtrl.text.trim(),
                          'expiry_reminder_title': _titleCtrl.text.trim(),
                          'expiry_reminder_body': _bodyCtrl.text.trim(),
                        });
                        if (mounted) setState(() => _saving = false);
                      },
                child: Text(
                  _saving ? 'Saving...' : 'Save Reminder Settings',
                  style: const TextStyle(fontWeight: FontWeight.w900),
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Scheduler Live Status • $dueCount Drivers In Expiry Window',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: navyDark,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Last Run: ${st['lastRunAt'] ?? 'Not run yet'} • Checked: ${st['checkedUsers'] ?? 0} • Sent: ${st['sentCount'] ?? 0}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF4B5563),
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: navyDark,
                  foregroundColor: Colors.white,
                ),
                onPressed: _running
                    ? null
                    : () async {
                        setState(() => _running = true);
                        await widget.onRunNow();
                        if (mounted) setState(() => _running = false);
                      },
                icon: const Icon(
                  Icons.notifications_active_rounded,
                  color: orangeAccent,
                ),
                label: Text(
                  _running ? 'Sending...' : '🚀 Run Due Expiry Reminders Now',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SmartLocationEditor extends StatefulWidget {
  final Map<String, dynamic> config;
  final Future<void> Function(Map<String, dynamic> payload) onSave;

  const _SmartLocationEditor({required this.config, required this.onSave});

  @override
  State<_SmartLocationEditor> createState() => _SmartLocationEditorState();
}

class _SmartLocationEditorState extends State<_SmartLocationEditor> {
  late bool _enabled;
  late bool _allowDriverRadius;
  late bool _porterOn;
  late bool _rapidoOn;
  late bool _olaOn;
  late bool _uberOn;
  late bool _goHomeOn;
  late bool _pincodeAliasOn;
  late bool _hubPresetsOn;
  late bool _hotspotOn;
  late bool _cityPacksOn;
  late TextEditingController _defRadiusCtrl;
  late TextEditingController _presetsCtrl;
  late TextEditingController _maxAreasCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final c = widget.config;
    _enabled = c['smart_location_enabled'] != false;
    _allowDriverRadius = c['location_allow_driver_radius'] != false;
    final plats = c['smart_location_platforms'] is Map
        ? Map<String, dynamic>.from(c['smart_location_platforms'])
        : <String, dynamic>{};
    _porterOn = plats['porter'] != false;
    _rapidoOn = plats['rapido'] != false;
    _olaOn = plats['ola'] != false;
    _uberOn = plats['uber'] != false;
    _goHomeOn = c['go_home_enabled'] != false;
    _pincodeAliasOn = c['pincode_alias_enabled'] != false;
    _hubPresetsOn = c['hub_presets_enabled'] != false;
    _hotspotOn = c['hotspot_finder_enabled'] != false;
    _cityPacksOn = c['city_packs_enabled'] != false;
    _defRadiusCtrl = TextEditingController(
      text: (c['location_default_radius_km'] ?? 5).toString(),
    );
    _presetsCtrl = TextEditingController(
      text: (c['location_radius_presets'] ?? '2,5,6,10').toString(),
    );
    _maxAreasCtrl = TextEditingController(
      text: (c['location_max_areas'] ?? 20).toString(),
    );
  }

  @override
  void dispose() {
    _defRadiusCtrl.dispose();
    _presetsCtrl.dispose();
    _maxAreasCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE7E5DF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '📍 Smart OpenStreetMap Radius Control',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w900,
              color: navyDark,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Let drivers search any area (e.g. Indiranagar, Hoodi) and auto-select all nearby areas within X km on Pickup & Drop filters.',
            style: TextStyle(fontSize: 11.5, color: Color(0xFF5E6D82)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Smart Map Autocomplete + Nearby Radius ON',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
            ),
            value: _enabled,
            activeColor: orangeAccent,
            onChanged: (v) => setState(() => _enabled = v),
          ),
          const Divider(),
          const Text(
            'Per-App Activation (Which Apps Get This Feature)',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: navyDark,
            ),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '🚚 Porter',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            value: _porterOn,
            activeColor: orangeAccent,
            onChanged: (v) => setState(() => _porterOn = v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '⚡ Rapido',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            value: _rapidoOn,
            activeColor: orangeAccent,
            onChanged: (v) => setState(() => _rapidoOn = v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '🚖 Ola',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            value: _olaOn,
            activeColor: orangeAccent,
            onChanged: (v) => setState(() => _olaOn = v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '🚗 Uber',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            value: _uberOn,
            activeColor: orangeAccent,
            onChanged: (v) => setState(() => _uberOn = v),
          ),
          const Divider(),
          const Text(
            'Smart Mobility Features (Features 2, 3, 4, 5, 8)',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: navyDark,
            ),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '🏠 Go-Home Mode (Ghar Wapsi Drop Filter)',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
            value: _goHomeOn,
            activeColor: orangeAccent,
            onChanged: (v) => setState(() => _goHomeOn = v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '📮 Pincode + Spelling Alias Auto-Sync',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
            value: _pincodeAliasOn,
            activeColor: orangeAccent,
            onChanged: (v) => setState(() => _pincodeAliasOn = v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '🏢 1-Tap Hubs (Tech Parks, Metro, Malls)',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
            value: _hubPresetsOn,
            activeColor: orangeAccent,
            onChanged: (v) => setState(() => _hubPresetsOn = v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '📍 Demand Hotspots Finder + Maps Go',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
            value: _hotspotOn,
            activeColor: orangeAccent,
            onChanged: (v) => setState(() => _hotspotOn = v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '⭐ City Preset Packs for Drivers',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
            value: _cityPacksOn,
            activeColor: orangeAccent,
            onChanged: (v) => setState(() => _cityPacksOn = v),
          ),
          const Divider(),
          TextField(
            controller: _defRadiusCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Default / Fixed Radius (km, e.g. 5)',
              border: OutlineInputBorder(),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Allow Driver to Choose Radius',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
            ),
            subtitle: const Text(
              'OFF = strictly locked to Admin Default Radius above',
              style: TextStyle(fontSize: 11),
            ),
            value: _allowDriverRadius,
            activeColor: orangeAccent,
            onChanged: (v) => setState(() => _allowDriverRadius = v),
          ),
          TextField(
            controller: _presetsCtrl,
            decoration: const InputDecoration(
              labelText: 'Driver Radius Presets (km, comma separated)',
              hintText: '2,5,6,10',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _maxAreasCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Max Nearby Areas Auto-Selected (5 - 50)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: orangeAccent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            onPressed: _saving
                ? null
                : () async {
                    setState(() => _saving = true);
                    await widget.onSave({
                      'smart_location_enabled': _enabled,
                      'go_home_enabled': _goHomeOn,
                      'pincode_alias_enabled': _pincodeAliasOn,
                      'hub_presets_enabled': _hubPresetsOn,
                      'hotspot_finder_enabled': _hotspotOn,
                      'city_packs_enabled': _cityPacksOn,
                      'location_default_radius_km':
                          num.tryParse(_defRadiusCtrl.text.trim()) ?? 5,
                      'location_allow_driver_radius': _allowDriverRadius,
                      'location_radius_presets': _presetsCtrl.text.trim(),
                      'location_max_areas':
                          int.tryParse(_maxAreasCtrl.text.trim()) ?? 20,
                      'smart_location_platforms': {
                        'porter': _porterOn,
                        'rapido': _rapidoOn,
                        'ola': _olaOn,
                        'uber': _uberOn,
                      },
                    });
                    if (mounted) setState(() => _saving = false);
                  },
            child: Text(
              _saving ? 'Saving...' : 'Save Smart Location Rules Live',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }
}

class _LocationAnalyticsAndPacksCard extends StatefulWidget {
  final void Function(String msg, {bool error}) onToast;
  const _LocationAnalyticsAndPacksCard({required this.onToast});

  @override
  State<_LocationAnalyticsAndPacksCard> createState() =>
      _LocationAnalyticsAndPacksCardState();
}

class _LocationAnalyticsAndPacksCardState
    extends State<_LocationAnalyticsAndPacksCard> {
  bool _loading = true;
  List<Map<String, dynamic>> _packs = [];
  Map<String, dynamic> _analytics = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        AdminApi.instance.getLocationPacks(),
        AdminApi.instance.getLocationAnalytics(),
      ]);
      if (!mounted) return;
      final pList = (results[0]['packs'] is List)
          ? (results[0]['packs'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _packs = pList;
        _analytics = results[1];
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showCreatePackDialog() async {
    final cityCtrl = TextEditingController(text: 'Bengaluru');
    final nameCtrl = TextEditingController();
    final centerCtrl = TextEditingController();
    final radiusCtrl = TextEditingController(text: '6');
    final badgeCtrl = TextEditingController(text: '⭐ Admin Pack');
    final areasCtrl = TextEditingController();
    bool autoExpand = true;
    String scope = 'all';
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text(
            '⭐ Create City Preset Pack',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 15.5,
              color: navyDark,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: cityCtrl,
                  decoration: const InputDecoration(
                    labelText: 'City (e.g. Bengaluru)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Pack Name (e.g. Airport Hub)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: badgeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Badge (e.g. 🔥 Hot)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: centerCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Center Area (for OSM auto-expand)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: radiusCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Radius (km)'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: scope,
                  decoration: const InputDecoration(labelText: 'App Scope'),
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All Apps')),
                    DropdownMenuItem(
                      value: 'porter',
                      child: Text('Porter Only'),
                    ),
                    DropdownMenuItem(
                      value: 'rapido',
                      child: Text('Rapido Only'),
                    ),
                    DropdownMenuItem(value: 'ola', child: Text('Ola Only')),
                    DropdownMenuItem(value: 'uber', child: Text('Uber Only')),
                  ],
                  onChanged: (v) => setD(() => scope = v ?? 'all'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: areasCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Manual Areas (optional comma-sep)',
                  ),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Auto-Expand from OSM Center',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  value: autoExpand,
                  activeColor: orangeAccent,
                  onChanged: (v) => setD(() => autoExpand = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: orangeAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: saving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty) return;
                      setD(() => saving = true);
                      try {
                        await AdminApi.instance.createLocationPack({
                          'city': cityCtrl.text.trim(),
                          'pack_name': nameCtrl.text.trim(),
                          'badge': badgeCtrl.text.trim(),
                          'center_name': centerCtrl.text.trim(),
                          'radius_km':
                              num.tryParse(radiusCtrl.text.trim()) ?? 6,
                          'platform_scope': scope,
                          'areas_text': areasCtrl.text.trim(),
                          'autoExpandFromOsm': autoExpand,
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        widget.onToast('City Preset Pack created live!');
                        _loadData();
                      } catch (e) {
                        setD(() => saving = false);
                        widget.onToast(
                          e.toString().replaceFirst('Exception: ', ''),
                          error: true,
                        );
                      }
                    },
              child: Text(saving ? 'Creating...' : 'Create Pack'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topAreas = (_analytics['topAreas'] is List)
        ? (_analytics['topAreas'] as List)
        : const [];
    final radii = (_analytics['radiusBreakdown'] is List)
        ? (_analytics['radiusBreakdown'] as List)
        : const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE7E5DF)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      '⭐ City Preset Packs',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: navyDark,
                      ),
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: navyDark,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    onPressed: _showCreatePackDialog,
                    icon: const Icon(
                      Icons.add_rounded,
                      size: 16,
                      color: orangeAccent,
                    ),
                    label: const Text(
                      'New Pack',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(
                    child: CircularProgressIndicator(color: orangeAccent),
                  ),
                )
              else if (_packs.isEmpty)
                const Text(
                  'No city packs yet.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                )
              else
                ..._packs.map((pk) {
                  final id = int.tryParse('${pk['id']}') ?? 0;
                  final isAct = pk['is_active'] != false;
                  final areasCnt = pk['areas'] is List
                      ? (pk['areas'] as List).length
                      : 0;
                  final pinsCnt = pk['pincodes'] is List
                      ? (pk['pincodes'] as List).length
                      : 0;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${pk['badge'] ?? '⭐'} ${pk['pack_name'] ?? ''}',
                                style: const TextStyle(
                                  fontSize: 12.8,
                                  fontWeight: FontWeight.w800,
                                  color: navyDark,
                                ),
                              ),
                              Text(
                                '${pk['city']} • ${pk['platform_scope'] ?? 'all'} • $areasCnt areas + $pinsCnt pins',
                                style: const TextStyle(
                                  fontSize: 10.8,
                                  color: Color(0xFF4B5563),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: isAct,
                          activeColor: orangeAccent,
                          onChanged: (v) async {
                            await AdminApi.instance.updateLocationPack(id, {
                              'is_active': v,
                            });
                            _loadData();
                          },
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.red,
                            size: 19,
                          ),
                          onPressed: () async {
                            await AdminApi.instance.deleteLocationPack(id);
                            widget.onToast('Pack deleted');
                            _loadData();
                          },
                        ),
                      ],
                    ),
                  );
                }),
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '📊 Location Search Analytics (${_analytics['totalSearches'] ?? 0})',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w900,
                      color: navyDark,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    onPressed: _loadData,
                  ),
                ],
              ),
              const Text(
                'Top Searched Areas:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: navyDark,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: topAreas.isEmpty
                    ? [
                        const Text(
                          'Waiting for driver searches...',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                      ]
                    : topAreas.map<Widget>((a) {
                        return Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            '${a['name']} (${a['count']} • ${a['avg_radius']}km)',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        );
                      }).toList(),
              ),
              if (radii.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Text(
                  'Popular Radius:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: navyDark,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: radii.map<Widget>((r) {
                    return Chip(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: const Color(0xFFFFF7ED),
                      label: Text(
                        '${r['radius_km']}km: ${r['count']}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _OtaConfigEditor extends StatefulWidget {
  final Map<String, dynamic> config;
  final Future<void> Function(Map<String, dynamic> payload) onSave;

  const _OtaConfigEditor({required this.config, required this.onSave});

  @override
  State<_OtaConfigEditor> createState() => _OtaConfigEditorState();
}

class _OtaConfigEditorState extends State<_OtaConfigEditor> {
  late bool _maint;
  late bool _force;
  late bool _annOn;
  late bool _hudOn;
  late bool _oemOn;
  late bool _faceLiveOn;
  late bool _faceBlinkReq;
  late bool _faceAutoApprove;
  late bool _devLockOn;
  late String _devLockMode;
  late bool _adminForce;
  late TextEditingController _adminMinVer;
  late TextEditingController _adminLatVer;
  late TextEditingController _adminLatName;
  late TextEditingController _adminApkUrl;
  late String _annType;
  late TextEditingController _maintMsg;
  late TextEditingController _webUrl;
  late TextEditingController _minVer;
  late TextEditingController _latVer;
  late TextEditingController _latName;
  late TextEditingController _apkUrl;
  late TextEditingController _annTitle;
  late TextEditingController _annBody;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _syncFromConfig();
  }

  void _syncFromConfig() {
    final c = widget.config;
    _maint = c['maintenance_mode'] == true;
    _force = c['force_update'] == true;
    _annOn = c['announcement_enabled'] == true;
    _hudOn = c['floating_hud_enabled'] != false;
    _oemOn = c['oem_guide_enabled'] != false;
    _faceLiveOn = c['face_liveness_enabled'] != false;
    _faceBlinkReq = c['face_liveness_blink_required'] != false;
    _faceAutoApprove = c['face_liveness_auto_approve'] != false;
    _devLockOn = c['single_device_lock_enabled'] != false;
    _devLockMode =
        (c['single_device_mode'] ?? 'kick_previous').toString() == 'strict'
        ? 'strict'
        : 'kick_previous';
    _adminForce = c['admin_force_update'] == true;
    _adminMinVer = TextEditingController(
      text: (c['min_admin_version_code'] ?? 1).toString(),
    );
    _adminLatVer = TextEditingController(
      text: (c['latest_admin_version_code'] ?? 1).toString(),
    );
    _adminLatName = TextEditingController(
      text: (c['latest_admin_version_name'] ?? '1.0.0').toString(),
    );
    _adminApkUrl = TextEditingController(
      text: (c['admin_apk_download_url'] ?? '').toString(),
    );
    _annType = (c['announcement_type'] ?? 'info').toString();
    if (!['info', 'warning', 'promo'].contains(_annType)) _annType = 'info';
    _maintMsg = TextEditingController(
      text: (c['maintenance_message'] ?? '').toString(),
    );
    _webUrl = TextEditingController(text: (c['live_web_url'] ?? '').toString());
    _minVer = TextEditingController(
      text: (c['min_app_version_code'] ?? 1).toString(),
    );
    _latVer = TextEditingController(
      text: (c['latest_app_version_code'] ?? 1).toString(),
    );
    _latName = TextEditingController(
      text: (c['latest_app_version_name'] ?? '1.0.0').toString(),
    );
    _apkUrl = TextEditingController(
      text: (c['apk_download_url'] ?? '').toString(),
    );
    _annTitle = TextEditingController(
      text: (c['announcement_title'] ?? '').toString(),
    );
    _annBody = TextEditingController(
      text: (c['announcement_body'] ?? '').toString(),
    );
  }

  @override
  void dispose() {
    _maintMsg.dispose();
    _webUrl.dispose();
    _minVer.dispose();
    _latVer.dispose();
    _latName.dispose();
    _apkUrl.dispose();
    _adminMinVer.dispose();
    _adminLatVer.dispose();
    _adminLatName.dispose();
    _adminApkUrl.dispose();
    _annTitle.dispose();
    _annBody.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE7E5DF)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Live Status & OTA Updater',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: navyDark,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Maintenance Mode',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                value: _maint,
                onChanged: (v) => setState(() => _maint = v),
              ),
              TextField(
                controller: _maintMsg,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Maintenance Message',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _minVer,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Min Ver Code',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _latVer,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Latest Ver Code',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _latName,
                decoration: const InputDecoration(
                  labelText: 'Latest Version Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _apkUrl,
                decoration: const InputDecoration(
                  labelText: 'Direct APK Download URL',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _webUrl,
                decoration: const InputDecoration(
                  labelText: 'Live Web URL (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Force Update Required',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                value: _force,
                onChanged: (v) => setState(() => _force = v),
              ),
              const Divider(),
              const Text(
                'Live Announcement Banner',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: navyDark,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Show Banner in App',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                value: _annOn,
                onChanged: (v) => setState(() => _annOn = v),
              ),
              DropdownButtonFormField<String>(
                value: _annType,
                decoration: const InputDecoration(
                  labelText: 'Banner Style',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'info', child: Text('Info (Blue)')),
                  DropdownMenuItem(
                    value: 'warning',
                    child: Text('Warning (Orange)'),
                  ),
                  DropdownMenuItem(
                    value: 'promo',
                    child: Text('Promo (Green)'),
                  ),
                ],
                onChanged: (v) => setState(() => _annType = v ?? 'info'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _annTitle,
                decoration: const InputDecoration(
                  labelText: 'Announcement Title',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _annBody,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Announcement Body',
                  border: OutlineInputBorder(),
                ),
              ),
              const Divider(),
              const Text(
                'Feature & Anti-Piracy Controls',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: navyDark,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Floating Control Bar HUD',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Allow drivers to pin floating pause/launch pill over apps',
                  style: TextStyle(fontSize: 11),
                ),
                value: _hudOn,
                onChanged: (v) => setState(() => _hudOn = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'OEM Battery & Autostart Guide',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Show device-specific phone health & 24×7 troubleshooter',
                  style: TextStyle(fontSize: 11),
                ),
                value: _oemOn,
                onChanged: (v) => setState(() => _oemOn = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Oval Live Face Verification (ML Kit)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Front-camera oval face frame blocks wall/object fake selfies',
                  style: TextStyle(fontSize: 11),
                ),
                value: _faceLiveOn,
                onChanged: (v) => setState(() => _faceLiveOn = v),
              ),
              if (_faceLiveOn) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Require Eye Blink Anti-Spoof',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  subtitle: const Text(
                    'Driver must blink inside oval to block photo-of-photo fraud',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: _faceBlinkReq,
                  onChanged: (v) => setState(() => _faceBlinkReq = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Auto-Approve Verified Live Face',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  subtitle: const Text(
                    'Approve selfie automatically when live face check passes',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: _faceAutoApprove,
                  onChanged: (v) => setState(() => _faceAutoApprove = v),
                ),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Single-Device Anti-Piracy Lock',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Bind 1 phone per driver account to stop password/account sharing',
                  style: TextStyle(fontSize: 11),
                ),
                value: _devLockOn,
                onChanged: (v) => setState(() => _devLockOn = v),
              ),
              if (_devLockOn)
                DropdownButtonFormField<String>(
                  value: _devLockMode,
                  decoration: const InputDecoration(
                    labelText: 'When Login Occurs On New Phone',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'kick_previous',
                      child: Text('Kick Previous Device Out (Recommended)'),
                    ),
                    DropdownMenuItem(
                      value: 'strict',
                      child: Text('Strict Block New Device Login'),
                    ),
                  ],
                  onChanged: (v) =>
                      setState(() => _devLockMode = v ?? 'kick_previous'),
                ),
              const Divider(),
              const Text(
                'Admin App OTA & Force Update',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: navyDark,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _adminMinVer,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Admin Min Code',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _adminLatVer,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Admin Latest Code',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _adminLatName,
                decoration: const InputDecoration(
                  labelText: 'Admin Latest Version Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _adminApkUrl,
                decoration: const InputDecoration(
                  labelText: 'Admin Direct APK URL',
                  border: OutlineInputBorder(),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Force Update Admin App',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                value: _adminForce,
                onChanged: (v) => setState(() => _adminForce = v),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: orangeAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                onPressed: _saving
                    ? null
                    : () async {
                        setState(() => _saving = true);
                        await widget.onSave({
                          'maintenance_mode': _maint,
                          'maintenance_message': _maintMsg.text,
                          'live_web_url': _webUrl.text.trim(),
                          'min_app_version_code':
                              int.tryParse(_minVer.text.trim()) ?? 1,
                          'latest_app_version_code':
                              int.tryParse(_latVer.text.trim()) ?? 1,
                          'latest_app_version_name': _latName.text.trim(),
                          'apk_download_url': _apkUrl.text.trim(),
                          'force_update': _force,
                          'announcement_enabled': _annOn,
                          'announcement_type': _annType,
                          'announcement_title': _annTitle.text,
                          'announcement_body': _annBody.text,
                          'floating_hud_enabled': _hudOn,
                          'oem_guide_enabled': _oemOn,
                          'face_liveness_enabled': _faceLiveOn,
                          'face_liveness_blink_required': _faceBlinkReq,
                          'face_liveness_auto_approve': _faceAutoApprove,
                          'single_device_lock_enabled': _devLockOn,
                          'single_device_mode': _devLockMode,
                          'min_admin_version_code':
                              int.tryParse(_adminMinVer.text.trim()) ?? 1,
                          'latest_admin_version_code':
                              int.tryParse(_adminLatVer.text.trim()) ?? 1,
                          'latest_admin_version_name': _adminLatName.text
                              .trim(),
                          'admin_apk_download_url': _adminApkUrl.text.trim(),
                          'admin_force_update': _adminForce,
                        });
                        if (mounted) setState(() => _saving = false);
                      },
                child: Text(
                  _saving ? 'Saving...' : 'Save & Push Live to All Apps',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RuleCardEditor extends StatefulWidget {
  final Map<String, dynamic> rule;
  final Future<void> Function(String key, Map<String, dynamic> payload) onSave;

  const _RuleCardEditor({required this.rule, required this.onSave});

  @override
  State<_RuleCardEditor> createState() => _RuleCardEditorState();
}

class _RuleCardEditorState extends State<_RuleCardEditor> {
  late bool _enabled;
  late String _mode;
  late TextEditingController _cooldownCtrl;
  late TextEditingController _pkgCtrl;
  late TextEditingController _altCtrl;
  late TextEditingController _acceptCtrl;
  late TextEditingController _rejectCtrl;
  bool _saving = false;

  String _joinArr(dynamic v) =>
      v is List ? v.map((e) => e.toString()).join(', ') : (v ?? '').toString();

  @override
  void initState() {
    super.initState();
    final r = widget.rule;
    _enabled = r['globally_enabled'] != false;
    _mode = (r['accept_mode'] ?? 'tap').toString() == 'swipe' ? 'swipe' : 'tap';
    _cooldownCtrl = TextEditingController(
      text: (r['cooldown_ms'] ?? 2500).toString(),
    );
    _pkgCtrl = TextEditingController(
      text: (r['default_package'] ?? '').toString(),
    );
    _altCtrl = TextEditingController(text: _joinArr(r['alt_packages']));
    _acceptCtrl = TextEditingController(text: _joinArr(r['accept_keywords']));
    _rejectCtrl = TextEditingController(text: _joinArr(r['reject_keywords']));
  }

  @override
  void dispose() {
    _cooldownCtrl.dispose();
    _pkgCtrl.dispose();
    _altCtrl.dispose();
    _acceptCtrl.dispose();
    _rejectCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final key = (widget.rule['key_name'] ?? '').toString();
    final title = (widget.rule['display_name'] ?? key).toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE7E5DF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$title ($key)',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                    color: navyDark,
                  ),
                ),
              ),
              Switch(
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _mode,
                  decoration: const InputDecoration(
                    labelText: 'Mode',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'tap', child: Text('Tap')),
                    DropdownMenuItem(value: 'swipe', child: Text('Swipe')),
                  ],
                  onChanged: (v) => setState(() => _mode = v ?? 'tap'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _cooldownCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Cooldown (ms)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _pkgCtrl,
            decoration: const InputDecoration(
              labelText: 'Default Package',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _altCtrl,
            decoration: const InputDecoration(
              labelText: 'Alt Packages (comma)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _acceptCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Accept Keywords (comma)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _rejectCtrl,
            decoration: const InputDecoration(
              labelText: 'Reject Keywords (comma)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: navyDark,
              foregroundColor: Colors.white,
            ),
            onPressed: _saving
                ? null
                : () async {
                    setState(() => _saving = true);
                    await widget.onSave(key, {
                      'globally_enabled': _enabled,
                      'accept_mode': _mode,
                      'cooldown_ms':
                          int.tryParse(_cooldownCtrl.text.trim()) ?? 2500,
                      'default_package': _pkgCtrl.text.trim(),
                      'alt_packages': _altCtrl.text,
                      'accept_keywords': _acceptCtrl.text,
                      'reject_keywords': _rejectCtrl.text,
                    });
                    if (mounted) setState(() => _saving = false);
                  },
            child: Text(
              _saving ? 'Saving...' : 'Save $title Rule',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _PushComposer extends StatefulWidget {
  final Future<void> Function(Map<String, dynamic> payload) onSend;
  const _PushComposer({required this.onSend});

  @override
  State<_PushComposer> createState() => _PushComposerState();
}

class _PushComposerState extends State<_PushComposer> {
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  final _targetValCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();
  String _targetType = 'all';
  String _actionType = 'none';
  bool _sending = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    _targetValCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _titleCtrl,
          decoration: const InputDecoration(
            labelText: 'Title',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _bodyCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Message Body',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _targetType,
          decoration: const InputDecoration(
            labelText: 'Target Audience',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 'all', child: Text('All Active Drivers')),
            DropdownMenuItem(
              value: 'plan',
              child: Text('By Plan (free / trial / vip)'),
            ),
            DropdownMenuItem(value: 'user', child: Text('Specific User ID')),
          ],
          onChanged: (v) => setState(() => _targetType = v ?? 'all'),
        ),
        if (_targetType != 'all') ...[
          const SizedBox(height: 8),
          TextField(
            controller: _targetValCtrl,
            decoration: InputDecoration(
              labelText: _targetType == 'plan'
                  ? 'Plan (free, trial, vip)'
                  : 'Driver User ID',
              border: const OutlineInputBorder(),
            ),
          ),
        ],
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _actionType,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Tap Action (What opens in User App)',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(
              value: 'none',
              child: Text('Info Only (No redirect)'),
            ),
            DropdownMenuItem(
              value: 'open_plans',
              child: Text('Open Plans & Buy Screen'),
            ),
            DropdownMenuItem(
              value: 'open_ticket',
              child: Text('Open Help & Support Tickets'),
            ),
            DropdownMenuItem(
              value: 'open_profile',
              child: Text('Open Driver Profile'),
            ),
            DropdownMenuItem(
              value: 'app_update',
              child: Text('Open App Update Check'),
            ),
            DropdownMenuItem(
              value: 'open_url',
              child: Text('Open External Link (URL)'),
            ),
          ],
          onChanged: (v) => setState(() => _actionType = v ?? 'none'),
        ),
        if (_actionType == 'open_url') ...[
          const SizedBox(height: 8),
          TextField(
            controller: _urlCtrl,
            decoration: const InputDecoration(
              labelText: 'External URL (https://...)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
        const SizedBox(height: 10),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: orangeAccent,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          onPressed: _sending
              ? null
              : () async {
                  if (_titleCtrl.text.trim().isEmpty ||
                      _bodyCtrl.text.trim().isEmpty)
                    return;
                  setState(() => _sending = true);
                  await widget.onSend({
                    'title': _titleCtrl.text.trim(),
                    'body': _bodyCtrl.text.trim(),
                    'targetType': _targetType,
                    'targetValue': _targetValCtrl.text.trim(),
                    'actionType': _actionType,
                    if (_actionType == 'open_url')
                      'actionUrl': _urlCtrl.text.trim(),
                  });
                  _titleCtrl.clear();
                  _bodyCtrl.clear();
                  _urlCtrl.clear();
                  if (mounted) setState(() => _sending = false);
                },
          icon: const Icon(Icons.send_rounded, size: 18),
          label: Text(
            _sending ? 'Sending...' : 'Send Actionable Notification Now',
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
      ],
    );
  }
}

class _SupportChannelsConfigCard extends StatefulWidget {
  final Map<String, dynamic> config;
  final Future<void> Function(Map<String, dynamic> payload) onSave;
  const _SupportChannelsConfigCard({
    required this.config,
    required this.onSave,
  });

  @override
  State<_SupportChannelsConfigCard> createState() =>
      _SupportChannelsConfigCardState();
}

class _SupportChannelsConfigCardState
    extends State<_SupportChannelsConfigCard> {
  late bool _ticketOn;
  late bool _callOn;
  late bool _waOn;
  late TextEditingController _phoneCtrl;
  late TextEditingController _waCtrl;
  late TextEditingController _prefillCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _syncFromConfig();
  }

  @override
  void didUpdateWidget(covariant _SupportChannelsConfigCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config != widget.config) {
      _ticketOn = widget.config['ticket_support_enabled'] != false;
      _callOn = widget.config['call_support_enabled'] == true;
      _waOn = widget.config['whatsapp_support_enabled'] == true;
    }
  }

  void _syncFromConfig() {
    _ticketOn = widget.config['ticket_support_enabled'] != false;
    _callOn = widget.config['call_support_enabled'] == true;
    _waOn = widget.config['whatsapp_support_enabled'] == true;
    _phoneCtrl = TextEditingController(
      text: (widget.config['support_phone'] ?? '').toString(),
    );
    _waCtrl = TextEditingController(
      text: (widget.config['support_whatsapp'] ?? '').toString(),
    );
    _prefillCtrl = TextEditingController(
      text:
          (widget.config['whatsapp_prefill'] ??
                  'Hello RIDOVEXA Support, I need help.')
              .toString(),
    );
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _waCtrl.dispose();
    _prefillCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE7E5DF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.headset_mic_rounded, color: orangeAccent, size: 19),
              SizedBox(width: 7),
              Text(
                'Support Channels (Call / WhatsApp / Ticket)',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  color: navyDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '🎫 Ticket Support ON / OFF',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            value: _ticketOn,
            activeColor: orangeAccent,
            onChanged: (v) => setState(() => _ticketOn = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '📞 Call Me Support ON / OFF',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            value: _callOn,
            activeColor: orangeAccent,
            onChanged: (v) => setState(() => _callOn = v),
          ),
          if (_callOn)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Support Call Number (+91...)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '💬 WhatsApp Support ON / OFF',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            value: _waOn,
            activeColor: greenActive,
            onChanged: (v) => setState(() => _waOn = v),
          ),
          if (_waOn) ...[
            TextField(
              controller: _waCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'WhatsApp Number (with country code, e.g. 9198...)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _prefillCtrl,
              decoration: const InputDecoration(
                labelText: 'WhatsApp Default Message',
                border: OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: 10),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: navyDark,
              foregroundColor: Colors.white,
            ),
            onPressed: _saving
                ? null
                : () async {
                    setState(() => _saving = true);
                    await widget.onSave({
                      'ticket_support_enabled': _ticketOn,
                      'call_support_enabled': _callOn,
                      'support_phone': _phoneCtrl.text.trim(),
                      'whatsapp_support_enabled': _waOn,
                      'support_whatsapp': _waCtrl.text.trim(),
                      'whatsapp_prefill': _prefillCtrl.text.trim(),
                    });
                    if (mounted) setState(() => _saving = false);
                  },
            icon: const Icon(Icons.save_rounded, color: orangeAccent, size: 17),
            label: Text(
              _saving ? 'Saving...' : 'Save Support Settings Live',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }
}
