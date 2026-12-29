import 'package:flutter/foundation.dart';

import 'api/api_service.dart' show Api;

/// The signed-in admin's or cashier's own quick menu: up to [max] page routes,
/// saved with their login on the server so it is the same on every counter.
class FavouriteMenu extends ChangeNotifier {
  FavouriteMenu._();
  static final instance = FavouriteMenu._();
  static const max = 10;
  static const _path = '/me/favourite-menu';

  List<String> targets = const [];

  /// False until the server answered; the settings page must not save over a
  /// list it has not seen.
  bool loaded = false;
  int _session = 0;

  Future<void> load() async {
    final mine = _session;
    try {
      final j = await Api.instance.client.get(_path);
      if (mine == _session) _take(j);
    } catch (_) {
      // the button offers to try again
    }
  }

  /// Saves [next]; throws when the server refuses or cannot be reached.
  Future<void> save(List<String> next) async {
    final mine = _session;
    final j = await Api.instance.client.put(_path, body: {'targets': next});
    if (mine == _session) _take(j);
  }

  /// On sign-out: the next person on this PC has their own menu.
  void clear() {
    _session++;
    loaded = false;
    targets = const [];
    notifyListeners();
  }

  void _take(dynamic j) {
    targets = [for (final t in ((j as Map)['targets'] as List? ?? const [])) '$t'];
    loaded = true;
    notifyListeners();
  }
}
