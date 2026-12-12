import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api/api_config.dart';
import 'api/api_service.dart';
import 'api/system_api.dart';

/// Release number this app was built as (`--dart-define=APP_VERSION=1.2.0`,
/// set by the release script from the VERSION file).
const String appVersion =
    String.fromEnvironment('APP_VERSION', defaultValue: 'dev');

/// Negative, zero or positive as [a] is older than, the same as or newer than
/// [b], compared number by number (1.10.0 is newer than 1.9.0).
int compareVersions(String a, String b) {
  List<int> parts(String v) => [
        for (final p in v.split('-').first.split('.')) int.tryParse(p) ?? 0
      ];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < x.length || i < y.length; i++) {
    final c = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
    if (c != 0) return c;
  }
  return 0;
}

/// Compares this app with the server every few minutes. After the server was
/// updated, an open web page still runs the old app until it is loaded again;
/// [reloadNeeded] then shows the "Reload" bar. A phone app cannot load itself
/// again, so it is never bothered with the bar.
class VersionWatch extends ChangeNotifier {
  VersionWatch._();
  static final VersionWatch instance = VersionWatch._();

  Timer? _timer;
  String? server;
  bool _later = false;

  /// A newer release the admin can install, or null. Only ever filled for an
  /// admin; the server itself looks for releases every few hours.
  String? release;
  String? _releaseLater;
  bool Function() _isAdmin = () => false;
  DateTime _asked = DateTime(0);

  bool get showRelease =>
      release != null && release != _releaseLater && _isAdmin();

  bool get reloadNeeded =>
      kIsWeb &&
      !_later &&
      appVersion != 'dev' &&
      server != null &&
      !server!.contains('dev') &&
      compareVersions(server!, appVersion) != 0;

  void start({required bool Function() isAdmin}) {
    _isAdmin = isAdmin;
    if (!ApiConfig.isLive || appVersion == 'dev') return;
    _timer ??= Timer.periodic(const Duration(minutes: 5), (_) {
      check();
      _askRelease();
    });
    check();
    // the role is known a moment after the start
    Timer(const Duration(seconds: 20), _askRelease);
  }

  Future<void> _askRelease() async {
    if (!_isAdmin() ||
        DateTime.now().difference(_asked) < const Duration(hours: 1)) {
      return;
    }
    _asked = DateTime.now();
    try {
      final s = await UpdateApi.status();
      final v = s.available && s.canInstall ? s.latest : null;
      if (v == release) return;
      release = v;
      notifyListeners();
    } catch (_) {
      // a cashier, offline, or an older server: no bar
    }
  }

  Future<String?> check() async {
    try {
      final r = await Api.instance.client
          .get('/public/version', authRequired: false);
      final v = r is Map ? r['version']?.toString() : null;
      if (v != null && v != server) {
        server = v;
        _later = false;
        notifyListeners();
      }
      return v;
    } catch (_) {
      return null; // offline, or a server from before this endpoint
    }
  }

  /// Hides the bar until the server or the release changes again.
  void later() {
    if (reloadNeeded) {
      _later = true;
    } else {
      _releaseLater = release;
    }
    notifyListeners();
  }
}
