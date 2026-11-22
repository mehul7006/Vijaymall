import 'package:flutter/material.dart';

import '../../data/api/api_service.dart';
import '../../data/api/dto.dart';
import '../../data/ist.dart';
import '../../provider/state_scope.dart';
import '../../state/app_state.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/buttons.dart';
import '../../widgets/controls.dart';
import '../../widgets/fields.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';
import 'pos_extras.dart' show PosReceiptBox;

/// Shared pieces of the day's cash cycle, used by the Cash drawer screen
/// (`#/admin/shift`) and the till's shift sheet:
///
/// * [OpeningCashForm] - start a shift from the last closing, from zero or
///   from a typed amount, with an addition or deduction on top
///   (`GET /pos/shifts/opening-options`, `POST /pos/shifts/open`).
/// * [DayCloseReportView] / [showDayCloseReport] - the whole day's money in
///   and out, entry by entry, with the cash drawer worked out
///   (`GET /pos/reports/day-close`, printable via `/day-close/receipt`).

/// Rupees with two decimals and Indian grouping (₹14,590.00).
String dcRs(int paise) {
  final a = paise.abs();
  return '${paise < 0 ? '- ' : ''}${money(a ~/ 100)}.${(a % 100).toString().padLeft(2, '0')}';
}

int? _paise(String raw) {
  final v = double.tryParse(raw.trim());
  if (v == null || v < 0) return null;
  return (v * 100).round();
}

TextStyle _t(double size, FontWeight w, Color c) =>
    TextStyle(fontFamily: AppTheme.uiFont, fontSize: size, fontWeight: w, color: c, height: 1.35);

// ---------------------------------------------------------------------------
// Opening cash
// ---------------------------------------------------------------------------

class OpeningCashForm extends StatefulWidget {
  const OpeningCashForm({super.key, this.onOpened, this.big = false});

  /// Called after the shift is open.
  final VoidCallback? onOpened;

  /// Large button (full screen) or compact (sheet).
  final bool big;

  @override
  State<OpeningCashForm> createState() => _OpeningCashFormState();
}

class _OpeningCashFormState extends State<OpeningCashForm> {
  final _amount = TextEditingController(text: '0');
  final _adjust = TextEditingController();
  final _note = TextEditingController();
  OpeningOptionsDto? _opts;
  bool _loading = true;
  bool _busy = false;
  String _mode = 'CUSTOM';
  bool _deduct = false;
  bool _noteDemanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final o = await StateScope.read(context).posOpeningOptions();
      if (!mounted) return;
      setState(() {
        _opts = o;
        _mode = o?.lastClosingPaise != null ? 'CARRY_FORWARD' : 'CUSTOM';
        _loading = false;
      });
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _adjust.dispose();
    _note.dispose();
    super.dispose();
  }

  int? get _last => _opts?.lastClosingPaise;

  int? get _base => switch (_mode) {
        'CARRY_FORWARD' => _last,
        'ZERO' => 0,
        _ => _paise(_amount.text),
      };

  /// The signed adjustment, or null when the typed value is not a number.
  int? get _adjustment {
    if (_adjust.text.trim().isEmpty) return 0;
    final p = _paise(_adjust.text);
    return p == null ? null : (_deduct ? -p : p);
  }

  int? get _result {
    final b = _base;
    final a = _adjustment;
    return b == null || a == null ? null : b + a;
  }

  /// A reason is needed when the drawer will not start at the last closing.
  bool get _needsNote => _noteDemanded || (_last != null && _result != null && _result != _last);

  Future<void> _open() async {
    final r = _result;
    if (r == null) {
      showToast(gt('Enter the amounts as numbers'), 'error');
      return;
    }
    if (r < 0) {
      showToast(gt('The deduction is more than the starting amount'), 'error');
      return;
    }
    if (_needsNote && _note.text.trim().isEmpty) {
      setState(() => _noteDemanded = true);
      showToast(gt('Write why the opening cash is not the last closing'), 'error');
      return;
    }
    setState(() => _busy = true);
    final st = StateScope.read(context);
    final err = await st.posOpenShift(
      _mode == 'CUSTOM' ? (_paise(_amount.text) ?? 0) : 0,
      mode: _mode,
      adjustmentPaise: _adjustment,
      note: _note.text,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (st.posOpenShiftErrorCode == 'OPENING_NEEDS_NOTE') _noteDemanded = true;
    });
    if (err != null) {
      showToast(err, 'error');
      return;
    }
    showToast(gt('Shift opened'));
    widget.onOpened?.call();
  }

  Widget _choice(String mode, String title, String sub) {
    final on = _mode == mode;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _mode = mode),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: on ? AppColors.redTint : AppColors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? AppColors.red : AppColors.line, width: on ? 1.6 : 1),
          ),
          child: Row(
            children: [
              Icon(on ? Icons.radio_button_checked : Icons.radio_button_off,
                  size: 20, color: on ? AppColors.red : AppColors.ink3),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: _t(14.5, FontWeight.w800, AppColors.ink)),
                    if (sub.isNotEmpty) Text(sub, style: _t(12, FontWeight.w600, AppColors.ink3)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(child: CircularProgressIndicator(color: AppColors.red)),
      );
    }
    final last = _last;
    final r = _result;
    final closedBy = (_opts?.lastClosedBy ?? '').trim();
    final closedAt = parseIst(_opts?.lastClosedAt);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(gt('How does the drawer start today?'), style: _t(15, FontWeight.w800, AppColors.ink)),
        const SizedBox(height: 10),
        if (last != null)
          _choice('CARRY_FORWARD', '${gt('Continue with last closing')}  ₹${dcRs(last)}', [
            if (closedBy.isNotEmpty) '${gt('closed by')} $closedBy',
            if (closedAt != null)
              '${closedAt.day.toString().padLeft(2, '0')}-${closedAt.month.toString().padLeft(2, '0')} '
                  '${closedAt.hour.toString().padLeft(2, '0')}:${closedAt.minute.toString().padLeft(2, '0')}',
          ].join(' · '))
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(gt('No earlier closing yet: start from zero or type the cash in the drawer.'),
                style: _t(12.5, FontWeight.w600, AppColors.ink3)),
          ),
        _choice('ZERO', gt('Start from zero'), ''),
        _choice('CUSTOM', gt('Another amount'), gt('Type the cash in the drawer now')),
        if (_mode == 'CUSTOM') ...[
          const SizedBox(height: 4),
          AppField(
            label: gt('Cash in the drawer now (₹)'),
            controller: _amount,
            numeric: true,
            onChanged: (_) => setState(() {}),
          ),
        ],
        const SizedBox(height: 14),
        Text(gt('Add or deduct (optional)'), style: _t(13, FontWeight.w800, AppColors.ink2)),
        const SizedBox(height: 6),
        Segmented(
          options: [SegmentOption('ADD', gt('+ Add')), SegmentOption('DEDUCT', gt('− Deduct'))],
          value: _deduct ? 'DEDUCT' : 'ADD',
          onChanged: (v) => setState(() => _deduct = v == 'DEDUCT'),
        ),
        const SizedBox(height: 8),
        AppField(
          label: _deduct ? gt('Amount to take out (₹)') : gt('Amount to add (₹)'),
          controller: _adjust,
          numeric: true,
          placeholder: '0',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: r != null && r >= 0 ? AppColors.navyTint : AppColors.redTint,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(child: Text(gt('Drawer starts with'), style: _t(14, FontWeight.w700, AppColors.ink2))),
              Text(r == null ? '—' : '₹${dcRs(r)}', style: _t(18, FontWeight.w800, AppColors.ink)),
            ],
          ),
        ),
        if (_needsNote) ...[
          const SizedBox(height: 12),
          AppField(
            label: gt('Why is it different from the last closing?'),
            controller: _note,
            maxLength: 200,
            placeholder: gt('e.g. owner took ₹2,000 to the bank'),
            onChanged: (_) => setState(() {}),
          ),
        ],
        const SizedBox(height: 14),
        SizedBox(
          height: widget.big ? 64 : 48,
          child: AppButton(
            gt('Start shift'),
            block: true,
            size: widget.big ? BtnSize.lg : BtnSize.md,
            loading: _busy,
            disabled: r == null || r < 0 || (_needsNote && _note.text.trim().isEmpty),
            onTap: _busy ? null : _open,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Day close report
// ---------------------------------------------------------------------------

/// Opens the day close report in a sheet.
Future<void> showDayCloseReport(BuildContext context, {String? date}) => showAppSheet<void>(
      context: context,
      title: gt('Day close report'),
      sub: gt('Every money in and out of the day'),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: SingleChildScrollView(child: DayCloseReportView(date: date)),
      ),
    );

String dcCategoryLabel(String c) => switch (c) {
      'SALE' => gt('Counter sales'),
      'CREDIT_REPAYMENT' => gt('Credit repayments'),
      'ONLINE_ORDER' => gt('Online orders'),
      'OTHER_IN' => gt('Other money in'),
      'REFUND' => gt('Refunds'),
      'EXPENSE' => gt('Expenses'),
      'SUPPLIER_PAYMENT' => gt('Supplier payments'),
      'OTHER_OUT' => gt('Other money out'),
      _ => c,
    };

class DayCloseReportView extends StatefulWidget {
  const DayCloseReportView({super.key, this.date});

  /// yyyy-MM-dd; null = today.
  final String? date;

  @override
  State<DayCloseReportView> createState() => _DayCloseReportViewState();
}

class _DayCloseReportViewState extends State<DayCloseReportView> {
  DayCloseDto? _r;
  String? _error;
  String _filter = 'ALL'; // ALL | IN | OUT
  String? _category;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.instance.pos.dayClose(date: widget.date);
      if (mounted) setState(() => _r = r);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _print() => showAppSheet<void>(
        context: context,
        title: gt('Print day close report'),
        builder: (_) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          child: SingleChildScrollView(
            child: PosReceiptBox(
              title: gt('Day close report'),
              load: (w) async {
                try {
                  return await Api.instance.pos.dayCloseReceipt(date: widget.date, width: w);
                } catch (_) {
                  return null;
                }
              },
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final r = _r;
    if (r == null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: _error != null
              ? Text(gt('The report could not be loaded.'), style: _t(13, FontWeight.w700, AppColors.red))
              : const CircularProgressIndicator(color: AppColors.red),
        ),
      );
    }
    final entries = r.entries
        .where((e) => _filter == 'ALL' || e.direction == _filter)
        .where((e) => _category == null || e.category == _category)
        .toList();
    final cats = <String>{for (final e in r.entries) e.category}.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(r.date, style: _t(13, FontWeight.w700, AppColors.ink3))),
            AppButton(gt('Print'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _print),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _Tile(gt('Sales'), dcRs(r.salesPaise), sub: '${r.bills} ${gt('bills')}'),
            _Tile(gt('Money in'), dcRs(r.totalInPaise), color: AppColors.green),
            _Tile(gt('Money out'), dcRs(r.totalOutPaise), color: AppColors.red),
            _Tile(gt('Net'), dcRs(r.netPaise), color: r.netPaise >= 0 ? AppColors.green : AppColors.red),
          ],
        ),
        if (r.creditGivenPaise > 0) ...[
          const SizedBox(height: 6),
          Text('${gt('Sold on credit (not received yet)')}: ₹${dcRs(r.creditGivenPaise)}',
              style: _t(12, FontWeight.w600, AppColors.ink3)),
        ],
        const SizedBox(height: 16),
        _Section(gt('Cash drawer'), [
          _Line(gt('Opening cash'), dcRs(r.openingPaise)),
          _Line('+ ${gt('Cash in')}', dcRs(r.cashInPaise)),
          _Line('− ${gt('Cash out')}', dcRs(r.cashOutPaise)),
          _Line(gt('Should be in the drawer'), dcRs(r.expectedClosingPaise), bold: true),
          if (r.countedPaise != null) _Line(gt('Counted'), dcRs(r.countedPaise!)),
          if (r.variancePaise != null)
            _Line(gt('Difference'), dcRs(r.variancePaise!),
                color: r.variancePaise == 0 ? AppColors.green : AppColors.red),
          _Line(gt('Next day starts with'), dcRs(r.nextOpeningSuggestionPaise), bold: true),
        ]),
        const SizedBox(height: 12),
        _Section(gt('Money in'), [
          for (final e in r.inByCategory.entries) _Line(dcCategoryLabel(e.key), dcRs(e.value)),
          if (r.inByMode.isNotEmpty) const Divider(height: 14, color: AppColors.line),
          for (final e in r.inByMode.entries) _Line('  ${e.key}', dcRs(e.value), muted: true),
          if (r.inByCategory.isEmpty) Text(gt('Nothing came in.'), style: _t(12.5, FontWeight.w600, AppColors.ink3)),
        ]),
        const SizedBox(height: 12),
        _Section(gt('Money out'), [
          for (final e in r.outByCategory.entries) _Line(dcCategoryLabel(e.key), dcRs(e.value)),
          if (r.outByCategory.isEmpty) Text(gt('Nothing went out.'), style: _t(12.5, FontWeight.w600, AppColors.ink3)),
        ]),
        if (r.shifts.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Section(gt('Shifts'), [
            for (final s in r.shifts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  [
                    s.cashierName.isEmpty ? gt('Cashier') : s.cashierName,
                    '${gt('started')} ₹${dcRs(s.openingFloatPaise)} (${_modeLabel(s.openingMode)}'
                        '${s.openingAdjustmentPaise != 0 ? ', ${s.openingAdjustmentPaise > 0 ? '+' : ''}${dcRs(s.openingAdjustmentPaise)}' : ''})',
                    if (s.countedCashPaise != null) '${gt('counted')} ₹${dcRs(s.countedCashPaise!)}',
                    if (s.variancePaise != null && s.variancePaise != 0) '${gt('difference')} ${dcRs(s.variancePaise!)}',
                    if (s.closedAt == null) gt('still open'),
                    if (s.openingNote.isNotEmpty) '“${s.openingNote}”',
                  ].join(' · '),
                  style: _t(12.5, FontWeight.w600, AppColors.ink2),
                ),
              ),
          ]),
        ],
        const SizedBox(height: 16),
        Text(gt('Every entry'), style: _t(15, FontWeight.w800, AppColors.ink)),
        const SizedBox(height: 8),
        ChipRail(children: [
          for (final f in const ['ALL', 'IN', 'OUT']) ...[
            AppChip(f == 'ALL' ? gt('All') : f == 'IN' ? gt('Money in') : gt('Money out'),
                small: true, selected: _filter == f, onTap: () => setState(() => _filter = f)),
            const SizedBox(width: 6),
          ],
          for (final c in cats) ...[
            AppChip(dcCategoryLabel(c),
                small: true,
                selected: _category == c,
                onTap: () => setState(() => _category = _category == c ? null : c)),
            const SizedBox(width: 6),
          ],
        ]),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(gt('No entries.'), style: _t(13, FontWeight.w600, AppColors.ink3)),
          ),
        for (final e in entries) _EntryRow(e),
      ],
    );
  }

  static String _modeLabel(String m) => switch (m) {
        'CARRY_FORWARD' => gt('last closing'),
        'ZERO' => gt('zero'),
        _ => gt('typed'),
      };
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.value, {this.sub, this.color = AppColors.ink});

  final String label;
  final String value;
  final String? sub;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 150,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: _t(12, FontWeight.w700, AppColors.ink3)),
            const SizedBox(height: 4),
            Text('₹$value', style: _t(17, FontWeight.w800, color)),
            if (sub != null) Text(sub!, style: _t(11.5, FontWeight.w600, AppColors.ink3)),
          ],
        ),
      );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: _t(14, FontWeight.w800, AppColors.ink)),
            const SizedBox(height: 6),
            ...children,
          ],
        ),
      );
}

class _Line extends StatelessWidget {
  const _Line(this.k, this.v, {this.bold = false, this.muted = false, this.color});

  final String k;
  final String v;
  final bool bold;
  final bool muted;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final w = bold ? FontWeight.w800 : FontWeight.w600;
    final c = muted ? AppColors.ink3 : AppColors.ink2;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(k, style: _t(bold ? 14 : 13, w, c))),
          Text('₹$v', style: _t(bold ? 14.5 : 13, w, color ?? AppColors.ink)),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow(this.e);

  final DayCloseEntryDto e;

  @override
  Widget build(BuildContext context) {
    final t = parseIst(e.at);
    final time = t == null ? '' : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    final details = [
      dcCategoryLabel(e.category),
      if (e.mode != null && e.mode!.isNotEmpty) e.mode!,
      if ((e.accountName ?? '').isNotEmpty) e.accountName!,
      if (e.reference.isNotEmpty) e.reference,
      if (e.by.isNotEmpty) e.by,
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: e.isIn ? AppColors.greenTint.withValues(alpha: 0.45) : AppColors.redTint.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 46, child: Text(time, style: _t(12.5, FontWeight.w700, AppColors.ink3))),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.description, style: _t(13.5, FontWeight.w700, AppColors.ink)),
                Text(details, style: _t(11.5, FontWeight.w600, AppColors.ink3)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text('${e.isIn ? '+' : '−'} ₹${dcRs(e.amountPaise)}',
              style: _t(14, FontWeight.w800, e.isIn ? AppColors.green : AppColors.red3)),
        ],
      ),
    );
  }
}
