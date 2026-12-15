/// The printed bill: one layout, made of lines, texts and the logo at fixed
/// places (millimetres), that the screen preview, the browser's print window
/// and the Windows program all draw the same way.
library;

import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'bill_logo.dart';

/// Prepared once from the server's `bill` of a receipt (or an offline bill).
class BillDoc {
  BillDoc._(this.paperMm, this.widthMm, this.heightMm, this.ops, this.breaks);

  /// Paper roll: 80 or 58 mm. [widthMm] is the part a printer can reach.
  final double paperMm;
  final double widthMm;
  final double heightMm;

  /// `{t: text, x, y (baseline), s (pt), b, a (l|c|r), v}`,
  /// `{t: line, x, y, x2, y2, w, d (dashed)}`, `{t: logo, x, y, w, h}`.
  final List<Map<String, Object>> ops;

  /// Heights at which the bill may be cut when a printer has short pages.
  final List<double> breaks;

  Map<String, Object> toJson() => {
        'paperMm': paperMm,
        'widthMm': widthMm,
        'heightMm': heightMm,
        'ops': ops,
        'breaks': breaks,
      };

  /// [columns] is the paper as the till keeps it: 48 = 80 mm, 32 = 58 mm.
  factory BillDoc.of(Map<String, dynamic> bill, {required int columns, BillLogo? logo}) =>
      (_Layout(wide: columns >= 48, logo: logo)..bill(bill)).doc();

  // ---- as SVG, for the browser's print window ----

  static String _x(String s) => const HtmlEscape().convert(s);

  /// [ink] = how much thicker (mm) letters and lines are drawn: darker paper.
  String toSvg(String logo64, {double ink = 0}) {
    final b = StringBuffer('<svg xmlns="http://www.w3.org/2000/svg" '
        'width="${widthMm}mm" height="${heightMm}mm" viewBox="0 0 $widthMm $heightMm" '
        'font-family="Cambria,Caladea,\'Times New Roman\',serif" fill="#000" '
        'stroke-linejoin="round">');
    for (final o in ops) {
      switch (o['t']) {
        case 'line':
          b.write('<line x1="${o['x']}" y1="${o['y']}" x2="${o['x2']}" y2="${o['y2']}" '
              'stroke="#000" stroke-width="${(o['w'] as double) + ink / 2}"${o['d'] == true ? ' stroke-dasharray="1.2 0.7"' : ''}/>');
        case 'logo':
          b.write('<image x="${o['x']}" y="${o['y']}" width="${o['w']}" height="${o['h']}" '
              'href="data:image/png;base64,$logo64"/>');
        default:
          final a = const {'l': 'start', 'c': 'middle', 'r': 'end'}['${o['a']}'];
          b.write('<text x="${o['x']}" y="${o['y']}" font-size="${(o['s'] as double) * _mmPerPt}" '
              'font-weight="${o['b'] == true ? 700 : 400}" text-anchor="$a" stroke="#000" stroke-width="$ink">${_x('${o['v']}')}</text>');
      }
    }
    b.write('</svg>');
    return b.toString();
  }
}

const _mmPerPt = 25.4 / 72;

class _Layout {
  _Layout({required this.wide, this.logo})
      : w = wide ? 72 : 48,
        k = wide ? 1 : 0.76;

  final bool wide;
  final BillLogo? logo;

  /// Printable width, and the factor for letter sizes on the narrow roll.
  final double w;
  final double k;

  final ops = <Map<String, Object>>[];
  final breaks = <double>[];
  double y = 0;

  static double _r(double v) => (v * 1000).round() / 1000;

  static double _measure(String s, double pt, bool bold) {
    final p = TextPainter(
      text: TextSpan(
          text: s,
          style: TextStyle(
              fontFamily: 'Caladea',
              fontFamilyFallback: const ['HindVadodara'],
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              fontSize: 100)),
      textDirection: TextDirection.ltr,
    )..layout();
    final v = p.width * pt * _mmPerPt / 100;
    p.dispose();
    return v;
  }

  /// A text whose baseline is at [base]; smaller letters when it is wider
  /// than [max] millimetres.
  void _text(String v, double x, double base, double pt,
      {bool b = true, String a = 'l', double? max}) {
    if (v.isEmpty) return;
    var s = pt * k;
    if (max != null) {
      final m = _measure(v, s, b);
      if (m > max) s = s * max / m;
    }
    ops.add({'t': 'text', 'x': _r(x), 'y': _r(base), 's': _r(s), 'b': b, 'a': a, 'v': v});
  }

  List<String> _wrap(String v, double pt, double max) {
    final out = <String>[];
    for (final part in v.split('\n')) {
      var cur = '';
      for (final word in part.trim().split(RegExp(r'\s+'))) {
        if (word.isEmpty) continue;
        final t = cur.isEmpty ? word : '$cur $word';
        if (cur.isNotEmpty && _measure(t, pt * k, true) > max) {
          out.add(cur);
          cur = word;
        } else {
          cur = t;
        }
      }
      if (cur.isNotEmpty) out.add(cur);
    }
    return out;
  }

  /// Height of one line of [pt] letters.
  double _lh(double pt) => pt * k * _mmPerPt * 1.42;
  double _base(double pt) => y + pt * k * _mmPerPt * 1.05;

  void _center(String v, double pt, {double extra = 0}) {
    for (final l in _wrap(v, pt, w - 5)) {
      _text(l, w / 2, _base(pt), pt, a: 'c', max: w - 3);
      y += _lh(pt) + extra;
    }
  }

  void _rule({bool dash = false, double weight = .3, double after = 1}) {
    ops.add({'t': 'line', 'x': 0.0, 'y': _r(y), 'x2': w, 'y2': _r(y), 'w': weight, 'd': dash});
    y += after;
  }

  void _under(double x1, double x2, double at) =>
      ops.add({'t': 'line', 'x': _r(x1), 'y': _r(at), 'x2': _r(x2), 'y2': _r(at), 'w': .25, 'd': false});

  static int _i(dynamic v) => (v as num?)?.toInt() ?? 0;
  static String _s(dynamic v) => v == null ? '' : '$v'.trim();

  static String _money(int paise) {
    final a = paise.abs();
    return '${paise < 0 ? '-' : ''}${a ~/ 100}.${(a % 100).toString().padLeft(2, '0')}';
  }

  static String _rate(dynamic v) {
    final d = double.tryParse('$v') ?? 0;
    return d == d.roundToDouble() ? '${d.round()}' : '$d';
  }

  void bill(Map<String, dynamic> b) {
    final shop = b['shop'] is Map ? Map<String, dynamic>.from(b['shop'] as Map) : const <String, dynamic>{};
    const pad = 1.0;

    y = 3;
    _center(_s(shop['name']).toUpperCase(), 17, extra: .4);
    _center(_s(shop['address']), 10, extra: .5);
    _center(_s(shop['email']), 10, extra: .5);
    if (_s(shop['gstin']).isNotEmpty) _center('GST No. : ${_s(shop['gstin'])}', 10, extra: .5);
    y += .6;
    _rule(dash: true, after: .5);
    _center(_s(b['title']).isEmpty ? 'Tax Invoice' : _s(b['title']), 11);
    y += .3;
    _rule(dash: true, after: 1);

    // bill number and cashier on the left, date and time on the right
    double widest(List<String> t) =>
        t.map((l) => _measure(l, 10 * k, true)).reduce((a, b) => a > b ? a : b) * 1.04;
    final lv = pad + 1 + widest(const ['Bill No : ', 'Cashier : ']) + .8;
    final date = _s(b['date']), time = _s(b['time']);
    // on the narrow roll date and time get their own line
    final rv = wide ? w - pad - 1.2 - widest([date, time]) : w * .5;
    final rl = wide ? rv - widest(const ['Date : ', 'Time : ']) - .8 : w;
    void pair(String l, String v) {
      _text(l, pad + 1, _base(10), 10);
      _text(v, lv, _base(10), 10, max: rl - lv - 1.5);
    }

    void right(String l, String v) {
      if (!wide) return;
      _text(l, rl, _base(10), 10);
      _text(v, rv, _base(10), 10);
    }

    final billNo = _s(b['billNo']);
    // an e-mail in place of a name: the part before the @ is enough
    final cashier = _wrap(_s(b['cashier']).split('@').first, 10, rl - lv - 1.5);
    final left = <(String, String)>[
      for (final (i, l) in (cashier.isEmpty ? [''] : cashier).indexed)
        (i == 0 ? 'Cashier :' : '', l),
    ];
    if (wide && _measure(billNo, 10 * k, true) * 1.04 <= rl - lv - 1.5) {
      left.insert(0, ('Bill No :', billNo));
    } else {
      // a long bill number gets the whole line instead of tiny letters
      _text('Bill No :', pad + 1, _base(10), 10);
      _text(billNo, lv, _base(10), 10, max: w - pad - lv);
      y += _lh(10) + .5;
    }
    final side = [('Date :', date), ('Time :', time)];
    for (var i = 0; i < left.length || (wide && i < side.length); i++) {
      if (i > 0) y += _lh(10) + (i == 1 ? .5 : 0);
      if (i < left.length) pair(left[i].$1, left[i].$2);
      if (i < side.length) right(side[i].$1, side[i].$2);
    }
    if (!wide) {
      y += _lh(10) + .5;
      _text('Date : $date', pad + 1, _base(10), 10, max: w * .5);
      _text(time, w - pad - .6, _base(10), 10, a: 'r', max: w * .42);
    }
    y += _lh(10) + .6;
    _rule(dash: true, after: .8);

    if (_s(b['customer']).isNotEmpty) {
      _text('Customer : ${_s(b['customer'])}', pad, _base(10.5), 10.5, max: w - 2 * pad);
      y += _lh(10.5) + .4;
    }
    if (_s(b['city']).isNotEmpty) {
      _text('City : ${_s(b['city'])}', pad, _base(10.5), 10.5, max: w - 2 * pad);
      y += _lh(10.5) + .4;
    }
    y += .3;
    _rule(after: .9);
    _rule(after: 1);

    // items: the name, then quantity, MRP, selling price and amount
    final cols = [w * .22, w * .46, w * .69, w * .965];
    void row(List<String> v, double pt) {
      for (var i = 0; i < 4; i++) {
        _text(v[i], cols[i], _base(pt), pt, a: 'r', max: w * .225);
      }
      y += _lh(pt) + .4;
    }

    _text('ITEM NAME', pad, _base(10.5), 10.5);
    y += _lh(10.5) + .2;
    row(const ['Qty', 'MRP', 'SP', 'Amount'], 10.5);
    _rule(after: .7);
    breaks.add(_r(y));
    var n = 0;
    for (final l in (b['lines'] as List? ?? const []).whereType<Map>()) {
      n++;
      for (final t in _wrap('$n. ${_s(l['name'])}', 10, w - 2 * pad)) {
        _text(t, pad, _base(10), 10, max: w - 2 * pad);
        y += _lh(10) + .1;
      }
      final q = _i(l['qty']);
      final weighed = _s(l['soldBy']) == 'WEIGHT';
      row([
        weighed ? (q / 1000).toStringAsFixed(3) : '$q.000',
        _money(_i(l['mrpPaise'])),
        _money(_i(l['pricePaise'])),
        _money(_i(l['amountPaise'])),
      ], 10);
      breaks.add(_r(y));
    }
    y += .3;
    _rule(after: .9);
    _rule(after: 1);

    const head = 'PAYMENT SUMMARY';
    final hw = _measure(head, 11 * k, true);
    _text(head, w / 2, _base(11), 11, a: 'c');
    _under((w - hw) / 2, (w + hw) / 2, _base(11) + .6);
    y += _lh(11) + 1;

    void sum(String l, String v, {double pt = 11, bool line = false, double gap = .7}) {
      final base = _base(pt);
      _text(l, pad, base, pt, max: w * .55);
      _text(':', w * .6, base, pt);
      _text(v, w - pad, base, pt, a: 'r', max: w * .37);
      if (line) {
        final lw = _measure(l, pt * k, true), vw = _measure(v, pt * k, true);
        _under(pad, pad + lw, base + .6);
        _under(w - pad - vw, w - pad, base + .6);
      }
      y += _lh(pt) + gap;
    }

    sum('Gross Amount', _money(_i(b['grossPaise'])));
    if (_i(b['discountPaise']) > 0) sum('Bill Discount', _money(_i(b['discountPaise'])));
    y += 1.2;
    sum('Total Savings', _money(_i(b['savingsPaise'])), pt: 17);
    y += 1.2;
    sum('Net Amount', _money(_i(b['netPaise'])));
    sum('Additional Charges', _money(_i(b['chargesPaise'])));
    sum('Out Standing', _money(_i(b['payablePaise'])), pt: 11.5, line: true, gap: 1.4);
    const modes = {'CASH': 'Cash', 'CARD': 'Card', 'CREDIT': 'Credit (udhar)'};
    for (final p in (b['payments'] as List? ?? const []).whereType<Map>()) {
      final m = _s(p['mode']);
      sum('Paid by ${modes[m] ?? m}'.replaceFirst('Paid by Credit', 'On credit'), _money(_i(p['amountPaise'])), pt: 9.5, gap: .2);
    }
    if (_i(b['changePaise']) > 0) sum('Change', _money(_i(b['changePaise'])), pt: 9.5, gap: .2);
    if (_i(b['coinsEarned']) > 0) sum('Coins earned', '${_i(b['coinsEarned'])}', pt: 9.5, gap: .2);
    y += 1;
    breaks.add(_r(y));

    _taxTable((b['taxes'] as List? ?? const []).whereType<Map>().toList());

    if (_s(shop['terms']).isNotEmpty) {
      _text('TERMS & CONDITIONS :', pad, _base(10), 10);
      y += _lh(10) + .5;
      for (final line in _s(shop['terms']).split('\n')) {
        for (final t in _wrap(line.trim().startsWith('*') ? line : '* ${line.trim()}', 10, w - 2 * pad)) {
          _text(t, pad, _base(10), 10);
          y += _lh(10);
        }
      }
      y += 2;
    }
    breaks.add(_r(y));

    final pic = logo;
    if (pic != null) {
      // as wide as the paper allows; a square or tall logo at most half as high
      var lw = w * .84, lh = lw * pic.height / pic.width;
      if (lh > w * .52) {
        lh = w * .52;
        lw = lh * pic.width / pic.height;
      }
      ops.add({'t': 'logo', 'x': _r((w - lw) / 2), 'y': _r(y), 'w': _r(lw), 'h': _r(lh)});
      y += lh + 1.5;
    }
    if (_s(shop['phone']).isNotEmpty) {
      _text('HELP LINE : ${_s(shop['phone'])}', w - 2, _base(14), 14, a: 'r', max: w - 4);
      y += _lh(14) + .6;
    }
    _center(_s(shop['footer']).toUpperCase(), 10, extra: .5);
    if (_s(b['note']).isNotEmpty) _center(_s(b['note']), 10, extra: .3);
    _center('This is computer generated invoice.', 10);
    y += 1.2;

    // the frame around the whole bill
    for (final l in [
      [0.15, 0.15, w - .15, 0.15],
      [0.15, y, w - .15, y],
      [0.15, 0.15, 0.15, y],
      [w - .15, 0.15, w - .15, y],
    ]) {
      ops.add({'t': 'line', 'x': _r(l[0]), 'y': _r(l[1]), 'x2': _r(l[2]), 'y2': _r(l[3]), 'w': .3, 'd': false});
    }
  }

  void _taxTable(List<Map> taxes) {
    if (taxes.isEmpty) return;
    final x = [.015, .235, .365, .565, .765, .985].map((f) => f * w).toList();
    final rows = [
      const ['Taxable', 'Tax', 'CGST', 'SGST', 'Total'],
      for (final t in taxes)
        [
          _money(_i(t['taxablePaise'])),
          '${_rate(t['percent'])} %',
          _money(_i(t['cgstPaise'])),
          _money(_i(t['sgstPaise'])),
          _money(_i(t['totalPaise'])),
        ]
    ];
    final top = y;
    final h = _lh(9.5) + 1.1;
    void line(double x1, double y1, double x2, double y2) => ops.add(
        {'t': 'line', 'x': _r(x1), 'y': _r(y1), 'x2': _r(x2), 'y2': _r(y2), 'w': .3, 'd': false});
    line(x.first, y, x.last, y);
    for (final r in rows) {
      for (var i = 0; i < 5; i++) {
        _text(r[i], (x[i] + x[i + 1]) / 2, y + .6 + 9.5 * k * _mmPerPt * 1.05, 9.5,
            a: 'c', max: x[i + 1] - x[i] - 1);
      }
      y += h;
      line(x.first, y, x.last, y);
    }
    for (final v in x) {
      line(v, top, v, y);
    }
    y += 3;
  }

  BillDoc doc() => BillDoc._(wide ? 80 : 58, w, _r(y + .3), ops, breaks);
}

/// A bill that touches every part of the layout, for the printer test page.
const sampleBill = <String, dynamic>{
  'title': 'PRINTER TEST',
  'shop': {
    'name': 'Vijay Super Mall',
    'address': 'Your shop address comes here,\nfrom Shop settings',
    'gstin': '00AAAAA0000A0Z0',
    'terms': 'Subject To Ahmedabad Jurisdiction.',
    'phone': '00000 00000',
    'footer': 'Thank you for shopping with us. Visit again.',
  },
  'billNo': 'TEST/1',
  'date': '01-01-2026',
  'time': '09:00:00 PM',
  'cashier': 'Cashier',
  'customer': 'Test customer',
  'city': 'Ahmedabad',
  'lines': [
    {'name': 'BASMATI RICE 1 KG', 'qty': 2, 'mrpPaise': 15000, 'pricePaise': 12500, 'amountPaise': 25000},
    {'name': 'LOOSE SUGAR', 'soldBy': 'WEIGHT', 'qty': 1250, 'mrpPaise': 5000, 'pricePaise': 4400, 'amountPaise': 5500},
  ],
  'grossPaise': 36250,
  'savingsPaise': 5750,
  'netPaise': 30500,
  'payablePaise': 30500,
  'taxes': [
    {'percent': 5, 'taxablePaise': 29048, 'cgstPaise': 726, 'sgstPaise': 726, 'totalPaise': 30500},
  ],
  'payments': [
    {'mode': 'CASH', 'amountPaise': 30500}
  ],
};

/// The bill on the screen, as wide as there is room (at most [maxWidth]).
class BillPreview extends StatefulWidget {
  const BillPreview(this.bill, {super.key, required this.columns, this.maxWidth = 380});

  final Map<String, dynamic> bill;
  final int columns;
  final double maxWidth;

  @override
  State<BillPreview> createState() => _BillPreviewState();
}

class _BillPreviewState extends State<BillPreview> {
  BillLogo? _logo;

  @override
  void initState() {
    super.initState();
    BillLogo.load().then((l) {
      if (mounted) setState(() => _logo = l);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final doc = BillDoc.of(widget.bill, columns: widget.columns, logo: _logo);
    final maxWidth = widget.maxWidth;
    return LayoutBuilder(builder: (context, c) {
      final width = c.maxWidth < maxWidth ? c.maxWidth : maxWidth;
      final s = width / (doc.widthMm + 4);
      return Center(
        child: Container(
          width: width,
          height: (doc.heightMm + 4) * s,
          color: const Color(0xFFFFFFFF),
          child: Stack(children: [
            for (final o in doc.ops)
              if (o['t'] == 'logo')
                Positioned(
                  left: ((o['x'] as double) + 2) * s,
                  top: ((o['y'] as double) + 2) * s,
                  width: (o['w'] as double) * s,
                  height: (o['h'] as double) * s,
                  child: Image.memory(_logo!.png, gaplessPlayback: true, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
                ),
            Positioned.fill(child: CustomPaint(painter: _BillPainter(doc, s))),
          ]),
        ),
      );
    });
  }
}

class _BillPainter extends CustomPainter {
  _BillPainter(this.doc, this.s);
  final BillDoc doc;
  final double s;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(2 * s, 2 * s);
    const black = Color(0xFF000000);
    for (final o in doc.ops) {
      final x = o['x'] as double, y = o['y'] as double;
      if (o['t'] == 'line') {
        final x2 = o['x2'] as double, y2 = o['y2'] as double;
        final p = Paint()
          ..color = black
          ..strokeWidth = (o['w'] as double) * s;
        if (o['d'] == true) {
          for (var at = x; at < x2; at += 1.9) {
            canvas.drawLine(Offset(at * s, y * s), Offset((at + 1.2).clamp(x, x2) * s, y * s), p);
          }
        } else {
          canvas.drawLine(Offset(x * s, y * s), Offset(x2 * s, y2 * s), p);
        }
      } else if (o['t'] == 'text') {
        final t = TextPainter(
          text: TextSpan(
              text: '${o['v']}',
              style: TextStyle(
                  fontFamily: 'Caladea',
                  fontFamilyFallback: const ['HindVadodara'],
                  color: black,
                  fontWeight: o['b'] == true ? FontWeight.w700 : FontWeight.w400,
                  fontSize: (o['s'] as double) * _mmPerPt * s)),
          textDirection: TextDirection.ltr,
        )..layout();
        final dx = switch (o['a']) { 'c' => t.width / 2, 'r' => t.width, _ => 0.0 };
        t.paint(canvas, Offset(x * s - dx, y * s - t.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
        t.dispose();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BillPainter old) => old.doc != doc || old.s != s;
}
