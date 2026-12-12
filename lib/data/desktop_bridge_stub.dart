/// Whether the app runs inside the Windows program.
bool get desktopAvailable => false;

/// Sends one request to the Windows program; never called while
/// [desktopAvailable] is false.
Future<Map<String, dynamic>> desktopRequest(String cmd,
        [Map<String, Object?> args = const {}]) =>
    Future.error(StateError('Not running inside the Windows program'));

/// Loads the page again; does nothing outside the web build.
void reloadPage() {}
