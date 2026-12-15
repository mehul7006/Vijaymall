import 'package:flutter/services.dart';

import 'shortcuts.dart';

/// Phone and tablet app: a connected keyboard.
class ShortcutListener {
  ShortcutListener(this.onCombo);

  final bool Function(String combo) onCombo;

  void start() => HardwareKeyboard.instance.addHandler(_key);
  void stop() => HardwareKeyboard.instance.removeHandler(_key);

  bool _key(KeyEvent e) {
    if (e is! KeyDownEvent) return false;
    final k = HardwareKeyboard.instance;
    if (k.isMetaPressed) return false;
    final label = e.logicalKey.keyLabel;
    final code = RegExp(r'^[A-Za-z]$').hasMatch(label)
        ? 'Key${label.toUpperCase()}'
        : RegExp(r'^[0-9]$').hasMatch(label)
            ? 'Digit$label'
            : label.replaceAll(' ', '');
    if (RegExp(r'^(Control|Alt|Shift|Meta|CapsLock)').hasMatch(code)) return false;
    final combo = ShopKeys.comboOf(label, code,
        ctrl: k.isControlPressed, alt: k.isAltPressed, shift: k.isShiftPressed);
    return combo != null && onCombo(combo);
  }
}
