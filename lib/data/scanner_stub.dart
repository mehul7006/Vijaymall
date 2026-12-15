import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'scan_burst.dart';

/// Phone app: a Bluetooth scanner works whenever no text box is open for
/// typing (a text box takes the scan itself).
class BarcodeScannerListener {
  BarcodeScannerListener({required this.onScan, required this.active});

  final void Function(String code) onScan;
  final bool Function() active;
  final _burst = ScanBurst();
  Timer? _idle;

  void start() => HardwareKeyboard.instance.addHandler(_key);

  void stop() {
    _idle?.cancel();
    HardwareKeyboard.instance.removeHandler(_key);
  }

  bool _key(KeyEvent e) {
    if (e is! KeyDownEvent) return false;
    if (!active() || FocusManager.instance.primaryFocus?.context?.widget is EditableText) {
      _burst.clear();
      return false;
    }
    final ms = e.timeStamp.inMicroseconds / 1000;
    if (e.logicalKey == LogicalKeyboardKey.enter ||
        e.logicalKey == LogicalKeyboardKey.numpadEnter ||
        e.logicalKey == LogicalKeyboardKey.tab) {
      _idle?.cancel();
      final code = _burst.end(ms);
      if (code == null) return false;
      onScan(code);
      return true;
    }
    final ch = e.character;
    if (ch == null || ch.length != 1) return false;
    _burst.add(ch, ms);
    _idle?.cancel();
    _idle = Timer(const Duration(milliseconds: ScanBurst.idle), () {
      final code = _burst.pause();
      if (code != null) onScan(code);
    });
    return false;
  }
}
