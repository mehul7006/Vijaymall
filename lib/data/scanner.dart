/// Listens for a barcode scanner anywhere on a page, whatever has the focus.
library;

export 'scanner_stub.dart' if (dart.library.js_interop) 'scanner_web.dart';
