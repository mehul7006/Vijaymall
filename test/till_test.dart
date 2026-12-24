import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vijay_super_mall/data/shortcuts.dart';
import 'package:vijay_super_mall/data/api/system_api.dart' show hiddenSettingsRoute;
import 'package:vijay_super_mall/data/staff_rights.dart';
import 'package:vijay_super_mall/nav/admin_menu.dart';
import 'package:vijay_super_mall/nav/staff_pages.dart';
import 'package:vijay_super_mall/data/bill_doc.dart';
import 'package:vijay_super_mall/data/bill_logo.dart';
import 'package:vijay_super_mall/data/loose_item.dart';
import 'package:vijay_super_mall/data/scan_burst.dart';

void main() {
  group('scanner', () {
    String? type(ScanBurst b, String s, double gap, {double endGap = 5}) {
      var t = 1000.0;
      for (final c in s.split('')) {
        b.add(c, t += gap);
      }
      return b.end(t + endGap);
    }

    test('a fast series with Enter is a scan', () {
      expect(type(ScanBurst(), '8901234567890', 8), '8901234567890');
      expect(type(ScanBurst(), 'VSM-12A', 30), 'VSM-12A');
    });
    test('a person typing is not', () {
      expect(type(ScanBurst(), 'sugar', 110), null);
      expect(type(ScanBurst(), 'rice', 60), null);
      expect(type(ScanBurst(), '12', 8), null);
    });
    test('a short stall in the middle does not cut the code', () {
      final b = ScanBurst();
      var t = 1000.0;
      for (final (i, c) in '8901234567890'.split('').indexed) {
        b.add(c, t += i == 6 ? 260 : 8);
      }
      expect(b.end(t + 5), '8901234567890');
    });
    test('letters typed before the scan do not become part of it', () {
      final b = ScanBurst()..add('x', 100);
      expect(type(b, '8901234567890', 8), '8901234567890');
    });
    test('a scanner without Enter', () {
      final b = ScanBurst();
      for (var i = 0; i < 13; i++) {
        b.add('${i % 10}', 1000.0 + i * 8);
      }
      expect(b.pause(), '0123456789012');
      expect(b.end(2000), null);
    });
    test('a Gujarati keyboard still gives the digits', () {
      expect(ScanBurst.charOf('૮', 'Digit8', shift: false), '8');
      expect(ScanBurst.charOf('Process', 'KeyA', shift: true), 'A');
      expect(ScanBurst.charOf('Shift', 'ShiftLeft', shift: true), null);
      expect(ScanBurst.charOf('5', 'Numpad5', shift: false), '5');
    });
  });

  group('loose goods', () {
    test('kg and gram', () {
      expect(gramsTyped('1.25', 'kg'), 1250);
      expect(gramsTyped('.5', 'KG'), 500);
      expect(gramsTyped('750', 'g'), 750);
      expect(gramsTyped('1.5', 'g'), null);
      expect(gramsTyped('0', 'kg'), null);
      expect(gramsTyped('101', 'kg'), null);
      expect(gramsTyped('8901234567890', 'kg'), null);
      expect(weightText(1250, 'kg'), '1.25');
      expect(weightText(10000, 'kg'), '10');
      expect(weightText(1250, 'g'), '1250');
    });
    test('by name and category', () {
      expect(looksLoose('Loose Sugar', 'grocery'), true);
      expect(looksLoose('SUGAR LOOSE', 'Grocery & Staples'), true);
      expect(looksLoose('Loose Powder', 'cosmetics'), false);
      expect(looksLoose('Looser tie', 'grocery'), false);
    });
  });

  test('item count of a bill', () {
    // two loose packs of one item are two items, however much they weigh
    expect(billCount([(qty: 500, weighed: true), (qty: 200, weighed: true)]), 2);
    expect(billCount([(qty: 100000, weighed: true)]), 1);
    expect(billCount([(qty: 2, weighed: false)]), 2);
    expect(billCount([(qty: 3, weighed: false), (qty: 1250, weighed: true), (qty: 4, weighed: false)]), 8);
    expect(billCount([]), 0);
  });

  test('every page and quick form has a shortcut key, and cashier pages have a known right', () {
    final rights = {for (final g in staffRightGroups) for (final r in g.$2) r.$1};
    for (final g in menuFor((_) => true)) {
      for (final i in g.items) {
        if (i.target != hiddenSettingsRoute) {
          expect(ShopKeys.instance.keyOfRoute(i.target), isNotEmpty, reason: i.target);
        }
        expect(RegExp(r'^/admin[A-Za-z0-9/_?=&-]{0,90}$').hasMatch(i.target), isTrue, reason: i.target);
        final need = rightForRoute(i.target);
        if (need != null && need.isNotEmpty) expect(rights, contains(need), reason: i.target);
      }
    }
    for (final a in [...quickKeys, ...pageKeys]) {
      expect(menuItemOf(a.route!), isNotNull, reason: a.id);
    }
    expect(rightForRoute(payMoneyRoute), 'PAY_MONEY');
    for (final adminOnly in ['/admin', '/admin/staff-rights', '/admin/shop-settings', '/admin/system?tab=config', '/admin/shortcuts', '/admin/counter?tab=audit', '/admin/payments']) {
      expect(rightForRoute(adminOnly), isNull, reason: adminOnly);
    }
    // the same names as the server
    final java = File('E:/vijay mall/Vijay-super-mall/backend/src/main/java/com/vijay/mall/common/security/StaffRight.java');
    if (java.existsSync()) {
      final names = RegExp(r'^  ([A-Z_]+)\("', multiLine: true).allMatches(java.readAsStringSync()).map((m) => m.group(1)).toSet();
      expect(rights, names);
    }
  });

  test('shortcut keys', () {
    // the physical key counts, so Gujarati typing changes nothing
    expect(ShopKeys.comboOf('ક', 'KeyK', alt: true), 'Alt+K');
    expect(ShopKeys.comboOf('F1', 'F1'), 'F1');
    expect(ShopKeys.comboOf('@', 'Digit2', ctrl: true, shift: true), 'Ctrl+Shift+2');
    expect(ShopKeys.comboOf('ArrowUp', 'ArrowUp', alt: true), 'Alt+Up');
    expect(ShopKeys.comboOf('Control', 'ControlLeft', ctrl: true), null);
    for (final bad in ['A', '5', 'Enter', 'Ctrl+C', 'Ctrl+Shift+V', 'Ctrl+W', 'Alt+F4', 'Ctrl+J', 'Ctrl+Alt+K', 'F13']) {
      expect(ShopKeys.problem(bad), isNotNull, reason: bad);
    }
    // every built-in key is allowed, used once, and has a Gujarati name
    final used = [for (final a in allKeys) if (a.key.isNotEmpty) a.key];
    expect(used.toSet().length, used.length);
    for (final k in used) {
      expect(ShopKeys.problem(k), null, reason: k);
    }
    expect(allKeys.map((a) => a.id).toSet().length, allKeys.length);
    // only what differs is saved, and a key moved to another action is not doubled
    expect(ShopKeys.encode(ShopKeys.withOwn(const {})), '');
    final own = ShopKeys.withOwn(const {})..['pos.cash'] = 'F2'..['pos.upi'] = '';
    expect(ShopKeys.decode(ShopKeys.encode(own)), {'pos.cash': 'F2', 'pos.upi': ''});
    expect(ShopKeys.withOwn(const {'pos.cash': 'F2'})['pos.upi'], '');
    expect(ShopKeys.decode('garbage'), isEmpty);
  });

  testWidgets('the printed bill', (tester) async {
    await tester.runAsync(() async {
      final f = FontLoader('Caladea');
      for (final n in ['Regular', 'Bold']) {
        f.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Caladea-$n.ttf').readAsBytesSync())));
      }
      await f.load();
    });
    late BillLogo logo;
    await tester.runAsync(() async => logo = await BillLogo.load());
    for (final columns in [48, 32]) {
      final doc = BillDoc.of(sampleBill, columns: columns, logo: logo);
      for (final o in doc.ops) {
        expect(o['x'] as double, inInclusiveRange(0, doc.widthMm));
        expect(o['y'] as double, inInclusiveRange(0, doc.heightMm));
      }
      final texts = [for (final o in doc.ops) if (o['t'] == 'text') o['v']];
      expect(texts, containsAll(['MRP', 'SP', '1.250', 'Total Savings', '57.50', 'Out Standing']));
      final key = GlobalKey();
      tester.view.physicalSize = const Size(900, 3200);
      tester.view.devicePixelRatio = 1;
      await tester.runAsync(() => precacheImage(MemoryImage(logo.png), tester.element(find.byType(View))).catchError((_) {}));
      await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: SingleChildScrollView(
              child: RepaintBoundary(
                  key: key, child: BillPreview(sampleBill, columns: columns, maxWidth: 600)))));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      final dir = Platform.environment['BILL_PICTURES'];
      if (dir != null) {
        await tester.runAsync(() async {
          await precacheImage(MemoryImage(logo.png), key.currentContext!);
          final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage();
          final b = await img.toByteData(format: ui.ImageByteFormat.png);
          File('$dir/bill$columns.png').writeAsBytesSync(b!.buffer.asUint8List());
          File('$dir/bill$columns.svg.html').writeAsStringSync(doc.toSvg(logo.base64, ink: .1));
          File('$dir/bill$columns.json').writeAsStringSync(
              '{"bill":${_json({...doc.toJson(), 'ink': .1})},"logo":"${logo.base64}"}');
        });
      }
    }
  });

  testWidgets('a colour logo becomes black on white', (tester) async {
    await tester.runAsync(() async {
      final r = ui.PictureRecorder();
      Canvas(r)
        ..drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..color = const Color(0xFF102060))
        ..drawRect(const Rect.fromLTWH(20, 30, 60, 20), Paint()..color = const Color(0xFFFFFFFF));
      final png = await (await r.endRecording().toImage(100, 100)).toByteData(format: ui.ImageByteFormat.png);
      final l = (await BillLogo.blackOnWhite(png!.buffer.asUint8List()))!;
      expect([l.width, l.height], [60, 20]);
    });
  });
}

String _json(Object? v) => jsonEncode(v);

