import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

/// Draws one label from its laid-out elements (millimetres from the
/// top-left corner), as the server lays it out for printing.
/// Draws the JSON `elements` of one item at screen scale (millimetres to
/// pixels): text boxes and the barcode box with its payload.
class LabelPreview extends StatelessWidget {
  final double wMm;
  final double hMm;
  final Map<String, dynamic> item;
  final Uint8List? logo;
  final double maxWidth;
  const LabelPreview(this.wMm, this.hMm, this.item, {super.key, this.logo, this.maxWidth = 300});

  @override
  Widget build(BuildContext context) {
    final scale = (maxWidth / wMm).clamp(1.0, 7.0);
    final els = (item['elements'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    return Container(
      width: wMm * scale,
      height: hMm * scale,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.ink3),
      ),
      child: Stack(children: [
        for (final e in els)
          Positioned(
            left: d(e['xMm']) * scale,
            top: d(e['yMm']) * scale,
            width: d(e['widthMm']) * scale,
            height: d(e['heightMm']) * scale,
            child: e['type'] == 'logo'
                ? (logo != null
                    ? Image.memory(logo!, fit: BoxFit.contain, gaplessPlayback: true,
                        color: Colors.black, colorBlendMode: BlendMode.saturation)
                    : Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(border: Border.all(color: AppColors.ink3)),
                        child: const FittedBox(child: Text('LOGO'))))
                : e['type'] == 'barcode'
                ? Container(
                    alignment: Alignment.bottomCenter,
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.ink3),
                    ),
                    child: '${e['barcodeType']}' == 'EAN13' &&
                            RegExp(r'^\d{13}$').hasMatch('${e['payload']}')
                        ? _Ean13Bars('${e['payload']}')
                        : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('${e['barcodeType'] ?? ''}  ${e['payload'] ?? ''}',
                          style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9,
                              color: AppColors.ink)),
                    ),
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: switch ('${e['align']}') {
                      'LEFT' => Alignment.centerLeft,
                      'RIGHT' => Alignment.centerRight,
                      _ => Alignment.center,
                    },
                    child: Text('${e['text'] ?? ''}',
                        style: TextStyle(
                            fontSize: d(e['fontPt']) * scale / 2.83,
                            fontWeight: e['bold'] == true
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: AppColors.ink)),
                  ),
          ),
      ]),
    );
  }
}

/// EAN-13 bars with the digits under them, for the JSON preview.
class _Ean13Bars extends StatelessWidget {
  final String code;
  const _Ean13Bars(this.code);

  static const _l = ['0001101', '0011001', '0010011', '0111101', '0100011', '0110001', '0101111', '0111011', '0110111', '0001011'];
  static const _g = ['0100111', '0110011', '0011011', '0100001', '0011101', '0111001', '0000101', '0010001', '0001001', '0010111'];
  static const _r = ['1110010', '1100110', '1101100', '1000010', '1011100', '1001110', '1010000', '1000100', '1001000', '1110100'];
  static const _parity = ['LLLLLL', 'LLGLGG', 'LLGGLG', 'LLGGGL', 'LGLLGG', 'LGGLLG', 'LGGGLL', 'LGLGLG', 'LGLGGL', 'LGGLGL'];

  /// 95 modules: guard, 6 left digits, centre guard, 6 right digits, guard.
  String get bits {
    final d = code.codeUnits.map((c) => c - 48).toList();
    final par = _parity[d[0]];
    final b = StringBuffer('101');
    for (var i = 0; i < 6; i++) {
      b.write(par[i] == 'L' ? _l[d[i + 1]] : _g[d[i + 1]]);
    }
    b.write('01010');
    for (var i = 7; i < 13; i++) {
      b.write(_r[d[i]]);
    }
    b.write('101');
    return b.toString();
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Expanded(
            child: CustomPaint(
                size: Size.infinite, painter: _BarPainter(bits)),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(code,
                style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 8,
                    letterSpacing: 2,
                    color: AppColors.ink)),
          ),
        ],
      );
}

class _BarPainter extends CustomPainter {
  final String bits;
  _BarPainter(this.bits);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / bits.length;
    final paint = Paint()..color = AppColors.ink;
    for (var i = 0; i < bits.length; i++) {
      if (bits[i] == '1') {
        canvas.drawRect(Rect.fromLTWH(i * w, 0, w + 0.3, size.height), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarPainter old) => old.bits != bits;
}
