import 'package:flutter/material.dart';

import '../data/stock_text.dart';
import '../state/gu_strings.dart';
import 'fields.dart';

/// A quantity box that shows and takes pieces, or kg (L) for loose goods, and
/// hands out the stored number (pieces or grams). Its text is only replaced
/// when the quantity was changed elsewhere, so `1.` can be typed on to `1.5`.
class QtyField extends StatefulWidget {
  final String label;
  final QtyUnit unit;
  final int qty;

  /// The stored quantity, null while the text is not a quantity.
  final ValueChanged<int?> onChanged;
  final String? error;
  const QtyField({super.key, required this.label, required this.unit, required this.qty, required this.onChanged, this.error});

  @override
  State<QtyField> createState() => _QtyFieldState();
}

class _QtyFieldState extends State<QtyField> {
  late final _text = TextEditingController(text: widget.unit.typed(widget.qty));

  @override
  void didUpdateWidget(QtyField old) {
    super.didUpdateWidget(old);
    final otherUnit = old.unit.factor != widget.unit.factor;
    if ((otherUnit || old.qty != widget.qty) && widget.unit.parse(_text.text) != widget.qty) {
      _text.text = widget.unit.typed(widget.qty);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppField(
      label: widget.unit.label(gt(widget.label)),
      controller: _text,
      numeric: true,
      maxLength: 11,
      error: widget.error,
      onChanged: (s) => widget.onChanged(widget.unit.parse(s)));
}
