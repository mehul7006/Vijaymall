import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'scan_burst.dart';

/// Reads the browser's own key events (with the time the key was really
/// pressed, so a busy page does not make a scanner look slow). When a scan ran
/// into a text box (mobile number, amount, ...) the box gets its old text back.
class BarcodeScannerListener {
  BarcodeScannerListener({required this.onScan, required this.active});

  final void Function(String code) onScan;

  /// False while something else should get the keys (an open window).
  final bool Function() active;

  final _burst = ScanBurst();
  Timer? _idle;
  JSFunction? _fn;
  web.HTMLInputElement? _box;
  web.HTMLTextAreaElement? _area;
  String _before = '';

  void start() {
    if (_fn != null) return;
    _fn = ((web.KeyboardEvent e) => _key(e)).toJS;
    web.window.addEventListener('keydown', _fn, true.toJS);
  }

  void stop() {
    _idle?.cancel();
    if (_fn != null) web.window.removeEventListener('keydown', _fn, true.toJS);
    _fn = null;
  }

  void _key(web.KeyboardEvent e) {
    if (!active() || e.ctrlKey || e.altKey || e.metaKey || e.repeat) {
      _idle?.cancel();
      _burst.clear();
      return;
    }
    final ms = e.timeStamp.toDouble();
    if (e.key == 'Enter' || e.key == 'Tab') {
      _idle?.cancel();
      final code = _burst.end(ms);
      if (code == null) return;
      // neither "press the focused button" nor "submit this box"
      e.preventDefault();
      e.stopImmediatePropagation();
      _done(code);
      return;
    }
    final ch = ScanBurst.charOf(e.key, e.code, shift: e.shiftKey);
    if (ch == null) return; // Shift, Caps Lock and the like
    if (_burst.add(ch, ms)) _remember(e);
    _idle?.cancel();
    _idle = Timer(const Duration(milliseconds: ScanBurst.idle), () {
      final code = _burst.pause();
      if (code != null && active()) _done(code);
    });
  }

  void _remember(web.KeyboardEvent e) {
    _box = null;
    _area = null;
    final path = e.composedPath().toDart;
    final t = path.isEmpty ? null : path.first;
    if (t == null) return;
    if (t.isA<web.HTMLInputElement>()) {
      _box = t as web.HTMLInputElement;
      _before = _box!.value;
    } else if (t.isA<web.HTMLTextAreaElement>()) {
      _area = t as web.HTMLTextAreaElement;
      _before = _area!.value;
    }
  }

  void _done(String code) {
    final box = _box, area = _area;
    _box = null;
    _area = null;
    if (box != null && box.isConnected && box.value != _before) {
      box.value = _before;
      box.setSelectionRange(_before.length, _before.length);
      box.dispatchEvent(web.Event('input', web.EventInit(bubbles: true)));
    } else if (area != null && area.isConnected && area.value != _before) {
      area.value = _before;
      area.setSelectionRange(_before.length, _before.length);
      area.dispatchEvent(web.Event('input', web.EventInit(bubbles: true)));
    }
    onScan(code);
  }
}
