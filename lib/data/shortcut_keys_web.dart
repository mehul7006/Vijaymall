import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'shortcuts.dart';

class ShortcutListener {
  ShortcutListener(this.onCombo);

  /// True when the key was used.
  final bool Function(String combo) onCombo;
  JSFunction? _fn;

  void start() {
    if (_fn != null) return;
    _fn = ((web.KeyboardEvent e) => _key(e)).toJS;
    web.window.addEventListener('keydown', _fn, true.toJS);
  }

  void stop() {
    if (_fn != null) web.window.removeEventListener('keydown', _fn, true.toJS);
    _fn = null;
  }

  String? _held;

  void _key(web.KeyboardEvent e) {
    if (e.metaKey || e.getModifierState('AltGraph')) return;
    final combo = ShopKeys.comboOf(e.key, e.code, ctrl: e.ctrlKey, alt: e.altKey, shift: e.shiftKey);
    if (combo == null) return;
    // a key held down counts once, but the browser must not get the rest
    if (e.repeat) {
      if (combo == _held) e.preventDefault();
      return;
    }
    final used = onCombo(combo);
    _held = used ? combo : null;
    if (used) {
      e.preventDefault();
      e.stopImmediatePropagation();
    }
  }
}
