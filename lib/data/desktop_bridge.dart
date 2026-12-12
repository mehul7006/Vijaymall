/// Talks to the Vijay Super Mall Windows program when the app runs inside its
/// window: printers of this PC, direct printing, the program's own version.
/// In a browser or on a phone [desktopAvailable] is false.
export 'desktop_bridge_stub.dart'
    if (dart.library.js_interop) 'desktop_bridge_web.dart';
