/// Opens the browser's file picker and returns the chosen file's bytes + name,
/// or null when the dialog was dismissed / the file couldn't be read. Web
/// only; other platforms always return null (treated as "nothing picked").
library;

export 'web_file_picker_stub.dart'
    if (dart.library.js_interop) 'web_file_picker_web.dart';
