import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vijay_super_mall/data/api/dto.dart';
import 'package:vijay_super_mall/data/models.dart';
import 'package:vijay_super_mall/data/stock_text.dart';
import 'package:vijay_super_mall/widgets/qty_field.dart';

Variant _v(int stock, {bool weighed = false, String unit = 'kg'}) =>
    Variant(label: '1 kg', price: 120, mrp: 140, unit: unit, stock: stock, weighed: weighed);

void main() {
  test('100 kg of loose dal reads 100 kg, not 100000', () {
    expect(stockText(100000, weighed: true), '100 kg');
    expect(stockText(98750, weighed: true), '98.75 kg');
    expect(stockText(750, weighed: true), '750 g');
    expect(stockText(2500, weighed: true, unit: 'ltr'), '2.5 L');
  });

  test('a packed 1 kg packet stays a count', () {
    expect(_v(58).qtyText(58), '58');
    expect(_v(58000, weighed: true).copy().qtyText(58000), '58 kg');
  });

  test('totals keep pieces and weights apart', () {
    final sum = StockSum()..add(12, _v(12));
    expect(sum.text(), '12');
    sum.add(100000, _v(100000, weighed: true));
    expect(sum.text(), '12 + 100 kg');
    expect(sum.signed, '+12, +100 kg');
    expect(StockSum().text('−'), '0');
  });

  test('the server flag decides', () {
    final p = AdminProductDto.fromJson({'qtyOnHand': 100000, 'unit': 'kg', 'soldBy': 'WEIGHT'});
    expect(p.stockLabel, '100 kg');
    expect(AdminProductDto.fromJson({'qtyOnHand': 58, 'unit': 'kg', 'soldBy': 'UNIT'}).stockLabel, '58');
  });

  test('100 typed for a loose item is 100 kg, as on the purchase bill', () {
    const kg = QtyUnit(weighed: true, unit: 'kg');
    expect(kg.parse('100'), 100000);
    expect(kg.parse('2.5'), 2500);
    expect(kg.parse('0.250'), 250);
    expect(kg.typed(98750), '98.75');
    expect(kg.typed(100000), '100');
    expect(kg.label('Return qty'), 'Return qty (kg)');
    expect(const QtyUnit(weighed: true, unit: 'ltr').label('Stock'), 'Stock (L)');
    expect(const QtyUnit(weighed: true, unit: 'g').parse('750'), 750);
    for (final bad in ['', 'x', '1.2345', '1.2.3', '-1']) {
      expect(kg.parse(bad), isNull, reason: bad);
    }
  });

  test('pieces stay pieces, also with the unit kg', () {
    const packet = QtyUnit(unit: 'kg');
    expect(packet.parse('10'), 10);
    expect(packet.parse('1.5'), isNull);
    expect(packet.label('Stock'), 'Stock');
  });

  testWidgets('the box lets 1.5 be typed and follows a change of the unit', (t) async {
    var qty = 0;
    var unit = const QtyUnit(weighed: true, unit: 'kg');
    late StateSetter set;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StatefulBuilder(builder: (_, s) {
      set = s;
      return QtyField(label: 'Stock', unit: unit, qty: qty, onChanged: (n) => s(() => qty = n ?? qty));
    }))));
    for (final step in ['1', '1.', '1.5']) {
      await t.enterText(find.byType(TextField), step);
      await t.pump();
      expect(find.text(step), findsOneWidget);
    }
    expect(qty, 1500);
    set(() => unit = const QtyUnit(weighed: true, unit: 'g'));
    await t.pump();
    expect(find.text('1500'), findsOneWidget);
  });
}
