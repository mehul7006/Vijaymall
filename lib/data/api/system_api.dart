import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api_service.dart';

/// The Configuration page: listed in the menus only while [MasterLock] is open.
const hiddenSettingsRoute = '/admin/system?tab=config';

/// The master password lock over the sensitive settings
/// (`/admin/master`). Holds the token of an open lock in memory only: a
/// reload, 15 minutes or signing in as someone else locks again.
class MasterLock extends ChangeNotifier {
  MasterLock._();
  static final MasterLock instance = MasterLock._();

  String? _token;
  Timer? _timer;

  bool get isOpen => _token != null;

  /// Sent with the configuration calls while the lock is open.
  Map<String, String> get headers =>
      _token == null ? const {} : {'X-Master-Token': _token!};

  /// Whether a master password exists, and whether our token still works.
  Future<({bool configured, bool open})> status() async {
    final r = await Api.instance.client.get('/admin/master', headers: headers);
    final m = r is Map ? r : const {};
    final s = (configured: m['configured'] == true, open: m['open'] == true);
    if (_token != null && !s.open) _close();
    return s;
  }

  /// Throws `ApiException` with code MASTER_WRONG, MASTER_LOCKED_OUT or
  /// MASTER_NOT_SET.
  Future<void> unlock(String password) async {
    final r = await Api.instance.client
        .post('/admin/master/unlock', body: {'password': password});
    _token = (r as Map)['token']?.toString();
    _timer?.cancel();
    _timer = Timer(const Duration(minutes: 15), _close);
    notifyListeners();
  }

  Future<void> lock() async {
    final h = headers;
    _close();
    if (h.isNotEmpty) {
      await Api.instance.client.post('/admin/master/lock', headers: h);
    }
  }

  Future<void> change(String current, String next) async {
    await Api.instance.client.post('/admin/master/password',
        body: {'current': current, 'next': next});
    _close(); // the server closed every open lock
  }

  void _close() {
    _timer?.cancel();
    if (_token == null) return;
    _token = null;
    notifyListeners();
  }
}

/// `GET /admin/updates`: the running version and the newest release.
class UpdateStatus {
  final String current;
  final String? latest;
  final bool available;
  final String notes;
  final int size;
  final String? checkedAt;

  /// IDLE | DOWNLOADING | INSTALLING | FAILED
  final String state;
  final int percent;
  final String? error;
  final bool canInstall;
  final bool configured;
  final String? lastResult;
  final String? releasePage;

  /// Whether a new version is installed by itself every night at 3 AM.
  final bool nightly;

  UpdateStatus.fromJson(Map<String, dynamic> j)
      : current = j['current']?.toString() ?? '',
        latest = j['latest']?.toString(),
        available = j['available'] == true,
        notes = j['notes']?.toString() ?? '',
        size = (j['size'] as num?)?.toInt() ?? 0,
        checkedAt = j['checkedAt']?.toString(),
        state = j['state']?.toString() ?? 'IDLE',
        percent = (j['percent'] as num?)?.toInt() ?? 0,
        error = j['error']?.toString(),
        canInstall = j['canInstall'] == true,
        configured = j['configured'] == true,
        lastResult = j['lastResult']?.toString(),
        releasePage = j['releasePage']?.toString(),
        nightly = j['nightly'] == true;
}

class UpdateApi {
  UpdateApi._();

  static UpdateStatus _read(dynamic r) =>
      UpdateStatus.fromJson(Map<String, dynamic>.from(r as Map));

  static Future<UpdateStatus> status() async =>
      _read(await Api.instance.client.get('/admin/updates'));
  static Future<UpdateStatus> check() async =>
      _read(await Api.instance.client.post('/admin/updates/check'));
  static Future<UpdateStatus> install() async =>
      _read(await Api.instance.client.post('/admin/updates/install'));
  static Future<UpdateStatus> setNightly(bool enabled) async => _read(await Api
      .instance.client
      .put('/admin/updates/nightly', body: {'enabled': enabled}));
}

/// One WhatsApp message about an online order (`/admin/order-messages`).
class OrderMessage {
  final String id;
  final String orderNo;
  final String mobile;
  final String statusText;

  /// PENDING | SENT | FAILED
  final String status;
  final int attempts;
  final String? error;
  final String? createdAt;
  final String? sentAt;

  OrderMessage.fromJson(Map<String, dynamic> j)
      : id = j['id']?.toString() ?? '',
        orderNo = j['orderNo']?.toString() ?? '',
        mobile = j['mobile']?.toString() ?? '',
        statusText = j['statusText']?.toString() ?? '',
        status = j['status']?.toString() ?? '',
        attempts = (j['attempts'] as num?)?.toInt() ?? 0,
        error = j['error']?.toString(),
        createdAt = j['createdAt']?.toString(),
        sentAt = j['sentAt']?.toString();
}

class OrderMessageApi {
  OrderMessageApi._();

  static Future<({List<OrderMessage> items, bool hasMore})> list(
      {String status = 'PROBLEM', int page = 0}) async {
    final r = await Api.instance.client.get('/admin/order-messages',
        query: {'status': status, 'page': '$page', 'size': '50'});
    final m = r is Map ? r : const {};
    return (
      items: [
        for (final x in (m['items'] as List? ?? const []))
          if (x is Map) OrderMessage.fromJson(Map<String, dynamic>.from(x))
      ],
      hasMore: m['hasMore'] == true,
    );
  }

  /// Returns how many were queued (sent ones are skipped).
  static Future<int> resend(List<String> ids) async {
    final r = await Api.instance.client
        .post('/admin/order-messages/resend', body: {'ids': ids});
    return r is Map ? ((r['queued'] as num?)?.toInt() ?? 0) : 0;
  }
}
