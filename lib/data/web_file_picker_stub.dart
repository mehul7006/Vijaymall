/// Non-web: there is no browser file dialog, so nothing is ever picked.
Future<({List<int> bytes, String name})?> pickImageFile({
  String accept = 'image/*',
}) async =>
    null;
