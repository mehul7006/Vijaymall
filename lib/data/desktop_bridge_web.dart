import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

extension type _WebView(JSObject _) implements JSObject {
  external void postMessage(JSAny message);
  external void addEventListener(String type, JSFunction listener);
}

/// `window.chrome.webview` exists only inside a WebView2 window.
final _WebView? _webview = () {
  try {
    final chrome = globalContext['chrome'];
    if (chrome == null || !chrome.isA<JSObject>()) return null;
    final w = (chrome as JSObject)['webview'];
    return w == null || !w.isA<JSObject>() ? null : _WebView(w as JSObject);
  } catch (_) {
    return null;
  }
}();

int _next = 1;
bool _listening = false;
final _waiting = <int, Completer<Map<String, dynamic>>>{};

/// Whether the app runs inside the Windows program.
bool get desktopAvailable => _webview != null;

void _listen(_WebView w) {
  if (_listening) return;
  _listening = true;
  w.addEventListener(
      'message',
      ((web.MessageEvent e) {
        try {
          final m = jsonDecode((e.data as JSString).toDart);
          if (m is Map && m['id'] is num) {
            _waiting
                .remove((m['id'] as num).toInt())
                ?.complete(Map<String, dynamic>.from(m));
          }
        } catch (_) {
          // not an answer to one of our requests
        }
      }).toJS);
}

/// Sends one request to the Windows program and returns its answer. Throws
/// with a message for the user when the program reports a problem, or a
/// [TimeoutException] when it does not answer (an older program version).
Future<Map<String, dynamic>> desktopRequest(String cmd,
    [Map<String, Object?> args = const {}]) async {
  final w = _webview;
  if (w == null) throw StateError('Not running inside the Windows program');
  _listen(w);
  final id = _next++;
  final c = _waiting[id] = Completer<Map<String, dynamic>>();
  w.postMessage(jsonEncode({...args, 'id': id, 'cmd': cmd}).toJS);
  try {
    final r = await c.future.timeout(const Duration(seconds: 60));
    if (r['ok'] != true) throw DesktopException('${r['error'] ?? 'Error'}');
    return r;
  } finally {
    _waiting.remove(id);
  }
}

/// A problem the Windows program reported (for example: printer missing).
class DesktopException implements Exception {
  const DesktopException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Loads the page again. Inside the Windows program that also starts a newer
/// program version when one was installed meanwhile.
void reloadPage() {
  final w = _webview;
  if (w != null) {
    w.postMessage(jsonEncode({'id': _next++, 'cmd': 'reload'}).toJS);
  } else {
    web.window.location.reload();
  }
}
