/// Loose goods sold by weight (or by volume). The server always counts grams
/// (or ml) and prices per 1000 of them; the pack's **unit**, picked by the
/// admin, decides what the cashier types: kg or g, litre or ml.
library;

/// True when the cashier types whole kilograms / litres with decimals (1.25),
/// false when grams / ml. Anything but a small unit counts as kg, because the
/// price is per kg.
bool typedInKg(String? unit) =>
    !const {'g', 'gm', 'gms', 'gram', 'grams', 'ml'}
        .contains((unit ?? '').trim().toLowerCase());

bool _litres(String? unit) =>
    const {'l', 'ltr', 'litre', 'liter', 'ml'}.contains((unit ?? '').trim().toLowerCase());

/// What stands next to the number: kg, g, litre or ml.
String weightSuffix(String? unit) => typedInKg(unit)
    ? (_litres(unit) ? 'litre' : 'kg')
    : (_litres(unit) ? 'ml' : 'g');

/// The typed weight in grams, or null when it is not a weight from 1 g to
/// 100 kg (the most on one bill line).
int? gramsTyped(String text, String? unit) {
  final t = text.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,6}(\.\d{0,3})?$|^\.\d{1,3}$').hasMatch(t)) return null;
  final v = double.tryParse(t);
  if (v == null) return null;
  final g = typedInKg(unit) ? (v * 1000).round() : v.round();
  if (!typedInKg(unit) && v != g) return null;
  return g < 1 || g > 100000 ? null : g;
}

/// [grams] the way the cashier types them: 1250 is "1.25" for kg, "1250" for g.
String weightText(int grams, String? unit) {
  if (!typedInKg(unit)) return '$grams';
  final s = (grams / 1000).toStringAsFixed(3);
  return s.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// A product named "Loose ..." (also in Gujarati) in the grocery category is
/// sold by weight unless the admin says otherwise.
bool looksLoose(String name, String category) {
  final n = name.toLowerCase();
  final c = category.toLowerCase();
  final loose = RegExp(r'(^|[^a-z])(loose|khulla|khulli|khullu|chhuti|chhutu|chhuta)($|[^a-z])').hasMatch(n) ||
      RegExp('(છૂટ|છુટ|ખુલ્લ)').hasMatch(n);
  return loose && (c.contains('grocer') || c.contains('kirana') || c.contains('કરિયાણ'));
}

/// How many items a bill holds: every piece counts (2 KitKat = 2) and every
/// weighed pack counts once whatever it weighs (500 g and 200 g = 2, one
/// 100 kg bag = 1).
int billCount(Iterable<({int qty, bool weighed})> lines) =>
    lines.fold(0, (n, l) => n + (l.weighed ? 1 : l.qty));
