import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vijay_super_mall/screens/admin/typed_date_field.dart';

void main() {
  Future<List<String?>> typeInto(WidgetTester t, String text) async {
    final got = <String?>[];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TypedDateField(label: 'Expiry date', value: null, onChanged: got.add, last: DateTime(2035)),
      ),
    ));
    await t.enterText(find.byType(EditableText), text);
    await t.pump();
    return got;
  }

  testWidgets('digits get dashes and give the date', (t) async {
    final got = await typeInto(t, '15032027');
    expect(find.text('15-03-2027'), findsOneWidget);
    expect(got.last, '2027-03-15');
  });

  testWidgets('slashes and short day work', (t) async {
    expect((await typeInto(t, '5/3/2027')).last, '2027-03-05');
  });

  testWidgets('a date that does not exist is refused', (t) async {
    final got = await typeInto(t, '31022027');
    expect(got, isEmpty);
    expect(find.text('That date does not exist'), findsOneWidget);
  });

  testWidgets('half typed shows no error yet', (t) async {
    final got = await typeInto(t, '1503');
    expect(got, isEmpty);
    expect(find.text('15-03'), findsOneWidget);
    expect(find.text('Type the date as dd-mm-yyyy'), findsNothing);
  });

  dmyTest();
}

void dmyTest() {
  test('dmy', () => expect(dmy('2027-03-15'), '15-03-2027'));
}
