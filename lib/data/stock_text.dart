import 'api/dto.dart' show AdminProductDto;
import 'api/purchase_dto.dart' show PackInfo;
import 'loose_item.dart' show typedInKg;
import 'models.dart';
import 'purchase_store.dart' show qtyWithPack;

/// How a stock figure reads. Loose goods (sold by weight) are counted in grams
/// or ml and must be shown as `100 kg` / `750 g` / `2.5 L`; anything counted in
/// pieces is the plain number.
String stockText(int qty, {required bool weighed, String unit = 'kg'}) =>
    weighed ? qtyWithPack(qty, PackInfo(unit, '', weighed: true), plus: false) : '$qty';

/// Loose liquids are counted in ml.
bool typedInLitres(String unit) =>
    const ['l', 'ltr', 'litre', 'liter', 'ml'].contains(unit.trim().toLowerCase());

/// How the quantity of an item is typed, the same on every page: pieces, or for
/// loose goods kg (L) as on the purchase bill (grams only when the item's own
/// unit is g or ml). What is sent and stored is always pieces or grams (ml).
class QtyUnit {
  final bool weighed;
  final String unit;
  const QtyUnit({this.weighed = false, this.unit = ''});
  QtyUnit.of(PackInfo p) : this(weighed: p.weighed, unit: p.unit);

  /// Stored grams (ml) in one typed unit; 1 for pieces.
  int get factor => weighed && typedInKg(unit) ? 1000 : 1;

  String get suffix => !weighed
      ? ''
      : typedInLitres(unit)
          ? (factor == 1 ? 'ml' : 'L')
          : (factor == 1 ? 'g' : 'kg');

  /// [name] (already translated) with the unit: `Return qty (kg)`.
  String label(String name) => weighed ? '$name ($suffix)' : name;

  /// `1.5` kg typed -> 1500; null when it is not a quantity (0 or more).
  int? parse(String typed) {
    final t = typed.trim().replaceAll(',', '.');
    if (!RegExp(factor == 1 ? r'^\d{1,9}$' : r'^(\d{1,7}(\.\d{0,3})?|\.\d{1,3})$').hasMatch(t)) return null;
    return (double.parse(t.startsWith('.') ? '0$t' : t) * factor).round();
  }

  /// A stored quantity the way it is typed: 1500 -> `1.5`.
  String typed(int qty) => factor == 1
      ? '$qty'
      : (qty / factor).toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

  /// A stored quantity to read: `1.5 kg`, `750 g`, `12`.
  String text(int qty) => stockText(qty, weighed: weighed, unit: unit);
}

extension VariantStockText on Variant {
  String qtyText(int qty) => stockText(qty, weighed: weighed, unit: unit);
}

extension AdminProductStockText on AdminProductDto {
  bool get weighed => soldBy == 'WEIGHT';
  String get stockLabel => stockText(qtyOnHand, weighed: weighed, unit: unit ?? '');
}

extension ProductStockText on Product {
  /// Every pack is sold by weight.
  bool get weighed => variants.isNotEmpty && variants.every((v) => v.weighed);

  /// The stock of all packs; pieces and weights are never added together.
  String get stockLabel {
    final sum = StockSum();
    for (final v in variants) {
      sum.add(v.stock, v);
    }
    return variants.isEmpty ? '$stock' : sum.text();
  }

  /// The low-stock alert level in the unit of the stock.
  String get lowStockLabel => stockText(lowStock, weighed: weighed, unit: variants.isEmpty ? '' : variants.first.unit);
}

/// Adds up quantities of different packs: pieces apart from weights.
class StockSum {
  int pieces = 0, grams = 0;
  final _units = <String>{};

  void add(int qty, Variant? v) => addQty(qty, v != null && v.weighed ? v.unit : null);

  /// [weighedUnit] is null for counted goods.
  void addQty(int qty, String? weighedUnit) {
    if (weighedUnit == null) {
      pieces += qty;
    } else {
      grams += qty;
      _units.add(weighedUnit);
    }
  }

  void addAll(StockSum o, {bool minus = false}) {
    pieces += minus ? -o.pieces : o.pieces;
    grams += minus ? -o.grams : o.grams;
    _units.addAll(o._units);
  }

  /// `12`, `100 kg` or `12 + 100 kg`; [sign] stands before each part (`+12, +100 kg`).
  String text([String sign = '']) {
    final weight = '$sign${stockText(grams, weighed: true, unit: _units.length == 1 ? _units.first : 'kg')}';
    if (_units.isEmpty) return pieces == 0 ? '0' : '$sign$pieces';
    if (pieces == 0) return grams == 0 ? '0' : weight;
    return grams == 0 ? '$sign$pieces' : '$sign$pieces${sign.isEmpty ? ' + ' : ', '}$weight';
  }

  /// With its own plus or minus sign.
  String get signed => pieces >= 0 && grams >= 0 ? text('+') : text();
}
