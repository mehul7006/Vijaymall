import 'package:flutter/material.dart';

import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/fields.dart';
import 'admin_purchases_common.dart' show pickYmd;

/// A date box the user can type into as `dd-mm-yyyy` (the dashes are added
/// while typing; `15/03/2027`, `15.3.2027` and `15032027` work too) or fill
/// from the calendar button. [value] and [onChanged] use `yyyy-mm-dd`;
/// [onChanged] gets null when the box is emptied.
class TypedDateField extends StatefulWidget {
  const TypedDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.error,
    this.hint = '',
    this.first,
    this.last,
  });

  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String? error;
  final String hint;
  final DateTime? first;
  final DateTime? last;

  @override
  State<TypedDateField> createState() => _TypedDateFieldState();
}

/// `2027-03-15` -> `15-03-2027`.
String dmy(String? ymd) {
  final d = DateTime.tryParse(ymd ?? '');
  if (d == null) return '';
  return '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year.toString().padLeft(4, '0')}';
}

class _TypedDateFieldState extends State<TypedDateField> {
  late final TextEditingController _c = TextEditingController(text: dmy(widget.value));
  String? _local;

  @override
  void didUpdateWidget(covariant TypedDateField old) {
    super.didUpdateWidget(old);
    // A date set from outside (calendar, another rule): show it unless the
    // box already shows that same date.
    if (widget.value != old.value && _parse(_c.text).$1 != widget.value) {
      _c.text = dmy(widget.value);
      _local = null;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// (yyyy-mm-dd or null, error or null) for the text in the box.
  (String?, String?) _parse(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return (null, null);
    int? d, m, y;
    final parts = t.split(RegExp(r'[-/. ]+')).where((p) => p.isNotEmpty).toList();
    if (parts.length == 3) {
      d = int.tryParse(parts[0]);
      m = int.tryParse(parts[1]);
      y = int.tryParse(parts[2]);
      if (y != null && parts[2].length == 2) y += 2000;
      if (parts[2].length != 2 && parts[2].length != 4) return (null, gt('Type the date as dd-mm-yyyy'));
    } else {
      final digits = t.replaceAll(RegExp(r'\D'), '');
      if (digits.length != 8) return (null, gt('Type the date as dd-mm-yyyy'));
      d = int.parse(digits.substring(0, 2));
      m = int.parse(digits.substring(2, 4));
      y = int.parse(digits.substring(4));
    }
    if (d == null || m == null || y == null) return (null, gt('Type the date as dd-mm-yyyy'));
    final date = DateTime(y, m, d);
    if (m < 1 || m > 12 || d < 1 || date.month != m || date.day != d) return (null, gt('That date does not exist'));
    final first = widget.first ?? DateTime(DateTime.now().year - 5);
    final last = widget.last ?? DateTime(DateTime.now().year + 10);
    if (date.isBefore(DateTime(first.year, first.month, first.day)) || date.isAfter(DateTime(last.year, last.month, last.day))) {
      return (null, '${gt('Date must be between')} ${dmy(_ymd(first))} ${gt('and')} ${dmy(_ymd(last))}');
    }
    return (_ymd(date), null);
  }

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _typed(String raw) {
    // Only digits typed: add the dashes as dd-mm-yyyy.
    if (RegExp(r'^\d*$').hasMatch(raw.replaceAll('-', '')) && !raw.contains(RegExp(r'[/. ]'))) {
      final digits = raw.replaceAll('-', '');
      final cut = digits.length > 8 ? digits.substring(0, 8) : digits;
      final b = StringBuffer();
      for (var i = 0; i < cut.length; i++) {
        if (i == 2 || i == 4) b.write('-');
        b.write(cut[i]);
      }
      final text = b.toString();
      if (text != raw) {
        _c.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
      }
    }
    final t = _c.text.trim();
    final (ymd, err) = _parse(t);
    final digits = t.replaceAll(RegExp(r'\D'), '');
    final finished = ymd != null || digits.length >= 8 || t.split(RegExp(r'[-/. ]+')).where((p) => p.length >= 4).isNotEmpty;
    setState(() => _local = t.isEmpty || !finished ? null : err);
    if (t.isEmpty) {
      widget.onChanged(null);
    } else if (ymd != null) {
      widget.onChanged(ymd);
    }
  }

  Future<void> _pick() async {
    final r = await pickYmd(context, _parse(_c.text).$1 ?? widget.value, first: widget.first, last: widget.last);
    if (r == null || !mounted) return;
    _c.text = dmy(r);
    setState(() => _local = null);
    widget.onChanged(r);
  }

  @override
  Widget build(BuildContext context) {
    return AppField(
      label: widget.label,
      value: _c.text,
      controller: _c,
      placeholder: widget.hint.isEmpty ? 'dd-mm-yyyy' : widget.hint,
      keyboardType: TextInputType.datetime,
      maxLength: 10,
      error: _local ?? widget.error,
      onChanged: _typed,
      suffix: InkWell(
        onTap: _pick,
        borderRadius: BorderRadius.circular(8),
        child: const Padding(
          padding: EdgeInsets.all(4),
          child: Icon(Icons.calendar_month, size: 20, color: AppColors.navy),
        ),
      ),
    );
  }
}
