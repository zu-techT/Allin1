import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AdminApi {
  AdminApi._();
  static final AdminApi instance = AdminApi._();

  static const String compileTimeServerUrl = String.fromEnvironment(
    'RIDOVEXA_SERVER_URL',
  );
  static const String defaultServerUrl =
      'https://allin1-production-66cf2f2e.up.railway.app';

  String baseUrl = defaultServerUrl;
  String token = '';
  String adminEmail = '';
  String adminName = 'RIDOVEXA Admin';

  bool get isLoggedIn => token.isNotEmpty;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final compileUrl = compileTimeServerUrl.trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    final savedUrl = (prefs.getString('admin_server_url') ?? '')
        .trim()
        .replaceAll(RegExp(r'/+$'), '');
    baseUrl = savedUrl.isNotEmpty
        ? savedUrl
        : (compileUrl.isNotEmpty ? compileUrl : defaultServerUrl);
    token = prefs.getString('ridovexa_admin_jwt') ?? '';
    adminEmail = prefs.getString('ridovexa_admin_email') ?? '';
    adminName = prefs.getString('ridovexa_admin_name') ?? 'RIDOVEXA Admin';
  }

  Future<void> setBaseUrl(String raw) async {
    final clean = raw.trim().replaceAll(RegExp(r'/+$'), '');
    final prefs = await SharedPreferences.getInstance();
    if (clean.isEmpty) {
      await prefs.remove('admin_server_url');
      final compileUrl = compileTimeServerUrl.trim().replaceAll(
        RegExp(r'/+$'),
        '',
      );
      baseUrl = compileUrl.isNotEmpty ? compileUrl : defaultServerUrl;
    } else {
      await prefs.setString('admin_server_url', clean);
      baseUrl = clean;
    }
  }

  Future<void> logout() async {
    token = '';
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('ridovexa_admin_jwt');
  }

  Future<Map<String, dynamic>> _req(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    late http.Response resp;
    final encoded = body != null ? jsonEncode(body) : null;
    switch (method.toUpperCase()) {
      case 'POST':
        resp = await http
            .post(uri, headers: headers, body: encoded)
            .timeout(const Duration(seconds: 15));
        break;
      case 'PUT':
        resp = await http
            .put(uri, headers: headers, body: encoded)
            .timeout(const Duration(seconds: 15));
        break;
      case 'PATCH':
        resp = await http
            .patch(uri, headers: headers, body: encoded)
            .timeout(const Duration(seconds: 15));
        break;
      case 'DELETE':
        resp = await http
            .delete(uri, headers: headers, body: encoded)
            .timeout(const Duration(seconds: 15));
        break;
      default:
        resp = await http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 15));
    }

    final decoded = resp.body.isNotEmpty ? jsonDecode(resp.body) : {};
    final data = decoded is Map
        ? Map<String, dynamic>.from(decoded)
        : <String, dynamic>{};

    if (resp.statusCode == 401 && path != '/api/admin/login') {
      await logout();
      throw Exception('Session expired. Please sign in again.');
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception(
        (data['message'] ??
                data['error'] ??
                'Request failed (${resp.statusCode})')
            .toString(),
      );
    }
    return data;
  }

  Future<void> login(String email, String password) async {
    final data = await _req(
      'POST',
      '/api/admin/login',
      body: {'email': email.trim(), 'password': password.trim()},
    );
    token = (data['token'] ?? '').toString();
    final admin = data['admin'] is Map
        ? Map<String, dynamic>.from(data['admin'])
        : <String, dynamic>{};
    adminEmail = (admin['email'] ?? email.trim()).toString();
    adminName = (admin['name'] ?? 'RIDOVEXA Admin').toString();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ridovexa_admin_jwt', token);
    await prefs.setString('ridovexa_admin_email', adminEmail);
    await prefs.setString('ridovexa_admin_name', adminName);
  }

  Future<Map<String, dynamic>> getOverview() =>
      _req('GET', '/api/admin/overview');
  Future<Map<String, dynamic>> getUsers() => _req('GET', '/api/admin/users');
  Future<Map<String, dynamic>> getUserOrders(int id) =>
      _req('GET', '/api/admin/users/$id/orders');
  Future<Map<String, dynamic>> updateUser(int id, Map<String, dynamic> patch) =>
      _req('PATCH', '/api/admin/users/$id', body: patch);

  Future<Map<String, dynamic>> getConfig() => _req('GET', '/api/admin/config');
  Future<Map<String, dynamic>> updateConfig(Map<String, dynamic> cfg) =>
      _req('PUT', '/api/admin/config', body: cfg);

  Future<Map<String, dynamic>> getRules() => _req('GET', '/api/admin/rules');
  Future<Map<String, dynamic>> updateRule(
    String key,
    Map<String, dynamic> rule,
  ) => _req('PUT', '/api/admin/rules/$key', body: rule);

  Future<Map<String, dynamic>> getNotifications() =>
      _req('GET', '/api/admin/notifications');
  Future<Map<String, dynamic>> sendNotification(Map<String, dynamic> payload) =>
      _req('POST', '/api/admin/notifications/send', body: payload);

  Future<Map<String, dynamic>> getOrders({int limit = 100}) =>
      _req('GET', '/api/admin/orders?limit=$limit');

  Future<Map<String, dynamic>> getAdminPlans() =>
      _req('GET', '/api/payment/admin/plans');
  Future<Map<String, dynamic>> createPlan(Map<String, dynamic> payload) =>
      _req('POST', '/api/payment/admin/plans', body: payload);
  Future<Map<String, dynamic>> updatePlan(
    int id,
    Map<String, dynamic> payload,
  ) => _req('PUT', '/api/payment/admin/plans/$id', body: payload);
  Future<Map<String, dynamic>> deletePlan(int id) =>
      _req('DELETE', '/api/payment/admin/plans/$id');

  Future<Map<String, dynamic>> getAdminPayments({String status = ''}) => _req(
    'GET',
    '/api/payment/admin/payments${status.isNotEmpty ? '?status=$status' : ''}',
  );
  Future<Map<String, dynamic>> verifyPayment(int id) =>
      _req('POST', '/api/payment/admin/payments/$id/verify');
  Future<Map<String, dynamic>> deletePayment(int id) =>
      _req('DELETE', '/api/payment/admin/payments/$id');
  Future<Map<String, dynamic>> grantPlan(Map<String, dynamic> payload) =>
      _req('POST', '/api/payment/admin/grant', body: payload);

  Future<Map<String, dynamic>> getKeys() => _req('GET', '/api/admin/keys');
  Future<Map<String, dynamic>> createKeys(Map<String, dynamic> payload) =>
      _req('POST', '/api/admin/keys', body: payload);
  Future<Map<String, dynamic>> updateKeyStatus(int id, String status) =>
      _req('PATCH', '/api/admin/keys/$id', body: {'status': status});
  Future<Map<String, dynamic>> deleteKey(int id) =>
      _req('DELETE', '/api/admin/keys/$id');

  Future<Map<String, dynamic>> getReferrals() =>
      _req('GET', '/api/admin/referrals');

  Future<Map<String, dynamic>> getTickets({String status = ''}) => _req(
    'GET',
    '/api/admin/tickets${status.isNotEmpty ? '?status=$status' : ''}',
  );
  Future<Map<String, dynamic>> replyTicket(int id, String message) =>
      _req('POST', '/api/admin/tickets/$id/reply', body: {'message': message});
  Future<Map<String, dynamic>> updateTicketStatus(int id, String status) =>
      _req('PATCH', '/api/admin/tickets/$id', body: {'status': status});

  Future<Map<String, dynamic>> getCities() => _req('GET', '/api/admin/cities');
  Future<Map<String, dynamic>> createCity(Map<String, dynamic> payload) =>
      _req('POST', '/api/admin/cities', body: payload);
  Future<Map<String, dynamic>> updateCity(
    int id,
    Map<String, dynamic> payload,
  ) => _req('PUT', '/api/admin/cities/$id', body: payload);
  Future<Map<String, dynamic>> deleteCity(int id) =>
      _req('DELETE', '/api/admin/cities/$id');

  Future<Map<String, dynamic>> getAdminNotifications() =>
      _req('GET', '/api/admin/admin-notifications');
  Future<Map<String, dynamic>> markAdminNotificationRead(int id) =>
      _req('POST', '/api/admin/admin-notifications/$id/read');
  Future<Map<String, dynamic>> markAllAdminNotificationsRead() =>
      _req('POST', '/api/admin/admin-notifications/read-all');

  Future<Map<String, dynamic>> resetUserDevice(int id) =>
      _req('POST', '/api/admin/users/$id/reset-device');
  Future<Map<String, dynamic>> setUserDeviceExempt(int id, bool exempt) => _req(
    'POST',
    '/api/admin/users/$id/device-exempt',
    body: {'exempt': exempt},
  );

  Future<Map<String, dynamic>> getCoupons() =>
      _req('GET', '/api/admin/coupons');
  Future<Map<String, dynamic>> createCoupon(Map<String, dynamic> payload) =>
      _req('POST', '/api/admin/coupons', body: payload);
  Future<Map<String, dynamic>> updateCoupon(
    int id,
    Map<String, dynamic> payload,
  ) => _req('PUT', '/api/admin/coupons/$id', body: payload);
  Future<Map<String, dynamic>> deleteCoupon(int id) =>
      _req('DELETE', '/api/admin/coupons/$id');

  Future<Map<String, dynamic>> getReminderStatus() =>
      _req('GET', '/api/admin/reminders/status');
  Future<Map<String, dynamic>> runRemindersNow() =>
      _req('POST', '/api/admin/reminders/run-now');

  Future<Map<String, dynamic>> getLocationAnalytics() =>
      _req('GET', '/api/admin/location-analytics');
  Future<Map<String, dynamic>> getLocationPacks() =>
      _req('GET', '/api/admin/location-packs');
  Future<Map<String, dynamic>> createLocationPack(
    Map<String, dynamic> payload,
  ) => _req('POST', '/api/admin/location-packs', body: payload);
  Future<Map<String, dynamic>> updateLocationPack(
    int id,
    Map<String, dynamic> payload,
  ) => _req('PUT', '/api/admin/location-packs/$id', body: payload);
  Future<Map<String, dynamic>> deleteLocationPack(int id) =>
      _req('DELETE', '/api/admin/location-packs/$id');

  Future<Map<String, dynamic>> getAdminVersion() =>
      _req('GET', '/api/admin/version');
}
