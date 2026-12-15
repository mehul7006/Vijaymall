/// Tells a barcode scanner from a person typing. A USB or Bluetooth scanner is
/// a keyboard that types the whole code within a few hundredths of a second
/// and usually ends with Enter (some with Tab, some with nothing).
class ScanBurst {
  /// Longest pause between two letters of one scan, in ms.
  static const maxGap = 70;

  /// Longest pause once the series clearly comes from a scanner: a busy PC or
  /// a Bluetooth link can hold up a few letters in the middle of a code.
  static const maxStall = 400;

  /// Pause after which a scan without Enter or Tab is finished, in ms.
  static const idle = 450;

  final _b = StringBuffer();
  double _last = 0;
  int _quick = 0;

  int get length => _b.length;

  void clear() => _b.clear();

  /// Nearly all letters came faster than a person types.
  bool get _machine => length >= 4 && _quick >= (length - 1) * .7;

  /// One typed character at [ms]. True when it starts a new series.
  bool add(String ch, double ms) {
    final gap = ms - _last;
    final fresh = _b.isEmpty || gap > (_machine ? maxStall : maxGap);
    if (fresh) {
      _b.clear();
      _quick = 0;
    } else if (gap <= 50) {
      _quick++;
    }
    _b.write(ch);
    _last = ms;
    return fresh;
  }

  /// Enter or Tab at [ms]: the scanned code, or null when a person typed.
  String? end(double ms) {
    return _take(_machine && ms - _last <= maxStall);
  }

  /// Nothing more came for [idle] ms: the scanned code, or null.
  String? pause() => _take(length >= 8 && _machine);

  String? _take(bool ok) {
    final s = _b.toString().trim();
    _b.clear();
    return ok && RegExp(r'^[\x21-\x7E ]{4,64}$').hasMatch(s) ? s : null;
  }

  /// The plain character of a key: the keyboard may be set to Gujarati, and
  /// then a scanner's digits arrive as Gujarati letters. [code] is the
  /// physical key. Null for keys that type nothing.
  static String? charOf(String key, String code, {required bool shift}) {
    if (key.length == 1 && key.codeUnitAt(0) >= 0x20 && key.codeUnitAt(0) < 0x7F) return key;
    if (key.length > 1 && key != 'Process' && key != 'Unidentified') return null;
    final d = RegExp(r'^(?:Digit|Numpad)([0-9])$').firstMatch(code);
    if (d != null) return d.group(1);
    final l = RegExp(r'^Key([A-Z])$').firstMatch(code);
    if (l != null) return shift ? l.group(1) : l.group(1)!.toLowerCase();
    return code == 'Minus' || code == 'NumpadSubtract' ? '-' : null;
  }
}
