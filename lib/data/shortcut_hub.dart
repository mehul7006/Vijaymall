import 'shortcut_keys.dart';

/// Gets a pressed key by name (see `ShopKeys.comboOf`); true when it was used,
/// so the browser does not act on it too (F1 help, F5 reload, Ctrl+P print).
typedef ComboHandler = bool Function(String combo);

/// The one key listener of the app. The handler added last is asked first: the
/// open page before the app itself.
class ShortcutHub {
  ShortcutHub._();
  static final instance = ShortcutHub._();

  final _handlers = <ComboHandler>[];
  late final _keys = ShortcutListener(press);

  void add(ComboHandler h) {
    if (_handlers.isEmpty) _keys.start();
    _handlers.add(h);
  }

  void remove(ComboHandler h) {
    _handlers.remove(h);
    if (_handlers.isEmpty) _keys.stop();
  }

  bool press(String combo) {
    for (final h in _handlers.reversed.toList()) {
      if (h(combo)) return true;
    }
    return false;
  }
}
