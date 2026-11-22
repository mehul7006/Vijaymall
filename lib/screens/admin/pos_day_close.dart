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

  /// The opening options could not be read (server unreachable / error):
  /// show Retry instead of silently offering only "Another amount".
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadOptions());
  }

  Future<void> _loadOptions() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    final st = StateScope.read(context);
    final o = await st.posOpeningOptions();
    if (!mounted) return;
    setState(() {
      _opts = o;
      // null in backend mode = the call failed (offline demo mode has none)
      _loadFailed = o == null && st.backendMode;
      _mode = o?.lastClosingPaise != null ? 'CARRY_FORWARD' : 'CUSTOM';
      _loading = false;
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

  /// A reason is needed only for "Another amount"; continuing or starting from zero
  /// (with or without an addition or deduction) never needs one.
  bool get _needsNote => _mode == 'CUSTOM' || _noteDemanded;

  /// The optional note box shows when an addition or deduction is made.
  bool get _showNote => _needsNote || (_adjustment ?? 0) != 0;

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
      showToast(gt('Write the reason for this amount'), 'error');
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
        onTap: () => setState(() {
          _mode = mode;
          _noteDemanded = false;
        }),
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
    if (_loadFailed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
              gt('Could not load the last closing from the server. Check the connection and try again.'),
              style: _t(13, FontWeight.w700, AppColors.red)),
          const SizedBox(height: 10),
          AppButton(gt('Retry'), block: true, onTap: _loadOptions),
        ],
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
        if (_showNote) ...[
          const SizedBox(height: 12),
          AppField(
            label: _needsNote
                ? (last != null ? gt('Why is it different from the last closing? (required)') : gt('Reason for this amount (required)'))
                : gt('Note (optional)'),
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
      'SUPPLIER_REFUND' => gt('Supplier refunds'),
      'OTHER_OUT' => gt('Other money out'),
      _ => c,
    };

/// Payment mode / money account kind of an entry, in words.
String dcModeLabel(String m) => switch (m.toUpperCase()) {
      'CASH' => gt('Cash'),
      'UPI' => gt('UPI'),
      'CARD' => gt('Card'),
      'CREDIT' => gt('Credit'),
      'BANK' => gt('Bank'),
      'CARD_TERMINAL' => gt('Card machine'),
      'GATEWAY' => gt('Online gateway'),
      'WALLET' => gt('Wallet'),
      _ => m,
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

  /// The day shown (yyyy-MM-dd, IST); null = today.
  late String? _date = widget.date;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String get _today => _ymd(istNow());
  static String get _yesterday => _ymd(istNow().subtract(const Duration(days: 1)));

  /// The effective day as yyyy-MM-dd (today when none was chosen).
  String get _day => _date ?? _today;

  void _setDate(String? d) {
    setState(() {
      _date = d == _today ? null : d;
      _r = null;
      _error = null;
      _category = null;
    });
    _load();
  }

  Future<void> _pickDate() async {
    final now = istNow();
    final cur = DateTime.tryParse(_day) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(cur.year, cur.month, cur.day),
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year, now.month, now.day),
    );
    if (picked != null && mounted) _setDate(_ymd(picked));
  }

  Future<void> _load() async {
    final seq = ++_seq;
    final date = _date;
    try {
      final r = await Api.instance.pos.dayClose(date: date);
      if (mounted && seq == _seq) setState(() => _r = r);
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = '$e');
    }
  }

  Widget _dayChips() {
    final d = _day;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          AppChip(gt('Today'), small: true, selected: d == _today, onTap: () => _setDate(null)),
          AppChip(gt('Yesterday'),
              small: true, selected: d == _yesterday, onTap: () => _setDate(_yesterday)),
          AppButton(
              d != _today && d != _yesterday ? d : gt('Pick date'),
              size: BtnSize.sm,
              variant: BtnVariant.secondary,
              onTap: _pickDate),
        ],
      ),
    );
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
                  return await Api.instance.pos.dayCloseReceipt(date: _date, width: w);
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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _dayChips(),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: _error != null
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(gt('The report could not be loaded.'),
                          style: _t(13, FontWeight.w700, AppColors.red)),
                      const SizedBox(height: 8),
                      AppButton(gt('Retry'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () => _setDate(_date)),
                    ])
                  : const CircularProgressIndicator(color: AppColors.red),
            ),
          ),
        ],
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
        _dayChips(),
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
          if (r.betweenShiftsPaise != 0)
            _Line('${r.betweenShiftsPaise > 0 ? '+' : '−'} ${gt('Added/taken out between shifts')}',
                dcRs(r.betweenShiftsPaise.abs())),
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
          for (final e in r.inByMode.entries) _Line('  ${dcModeLabel(e.key)}', dcRs(e.value), muted: true),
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
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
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
                  if (s.closeNote.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2, left: 8),
                      child: Text('${gt('Close note')}: “${s.closeNote.trim()}”',
                          style: _t(12, FontWeight.w600, AppColors.ink3)),
                    ),
                ]),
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
      if (e.mode != null && e.mode!.isNotEmpty) dcModeLabel(e.mode!),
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

// ---------------------------------------------------------------------------
// Shift summary (shown when closing a shift)
// ---------------------------------------------------------------------------

/// What happened in a shift, from `GET /pos/shifts/current/summary` (or
/// `/pos/shifts/{id}/summary`). The drawer lines add up to
/// [expectedCashPaise], the same figure the server checks the count against.
class ShiftSummaryDto {
  final String shiftId;
  final String? openedAt;
  final bool open;
  final int bills;
  final int billsTotalPaise;
  final Map<String, int> salesByMode;
  final Map<String, int> repaymentsByMode;
  final int openingPaise;
  final int cashSalesPaise;
  final int cashRefundsPaise;
  final int cashRepaymentsPaise;
  final int cashExpensesPaise;
  final int cashSupplierPaymentsPaise;
  final int otherCashOutPaise;
  final int cashSupplierRefundsPaise;
  final int otherCashInPaise;
  final int expectedCashPaise;

  static int _i(dynamic v) => (v as num?)?.toInt() ?? 0;
  static Map<String, int> _m(dynamic v) =>
      {for (final e in ((v as Map?) ?? const {}).entries) '${e.key}'.toUpperCase(): _i(e.value)};

  ShiftSummaryDto.fromJson(Map<String, dynamic> j)
      : shiftId = j['shiftId']?.toString() ?? '',
        openedAt = j['openedAt']?.toString(),
        open = j['open'] as bool? ?? true,
        bills = _i(j['bills']),
        billsTotalPaise = _i(j['billsTotalPaise']),
        salesByMode = _m(j['salesByMode']),
        repaymentsByMode = _m(j['repaymentsByMode']),
        openingPaise = _i(j['openingPaise']),
        cashSalesPaise = _i(j['cashSalesPaise']),
        cashRefundsPaise = _i(j['cashRefundsPaise']),
        cashRepaymentsPaise = _i(j['cashRepaymentsPaise']),
        cashExpensesPaise = _i(j['cashExpensesPaise']),
        cashSupplierPaymentsPaise = _i(j['cashSupplierPaymentsPaise']),
        otherCashOutPaise = _i(j['otherCashOutPaise']),
        cashSupplierRefundsPaise = _i(j['cashSupplierRefundsPaise']),
        otherCashInPaise = _i(j['otherCashInPaise']),
        expectedCashPaise = _i(j['expectedCashPaise']);
}

/// The close-shift summary: today's takings (bills, cash, UPI, card, sold on
/// credit), money received against credit, and the cash drawer step by step
/// (opening + cash in − cash expenses and other cash out = cash that should
/// be in the drawer). Loads the caller's open shift, or [shiftId] when given.
class ShiftSummaryPanel extends StatefulWidget {
  const ShiftSummaryPanel({super.key, this.shiftId});

  final String? shiftId;

  @override
  State<ShiftSummaryPanel> createState() => _ShiftSummaryPanelState();
}

class _ShiftSummaryPanelState extends State<ShiftSummaryPanel> {
  ShiftSummaryDto? _s;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final path = widget.shiftId == null ? '/pos/shifts/current/summary' : '/pos/shifts/${widget.shiftId}/summary';
      final raw = await Api.instance.client.get(path);
      if (!mounted) return;
      setState(() {
        _s = ShiftSummaryDto.fromJson(Map<String, dynamic>.from(raw as Map));
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = gt('Could not load the shift summary.');
      });
    }
  }

  /// One figure in the earlier close-shift style: a small grey label over a
  /// bold value, laid out in a wrapping row.
  Widget _stat(String label, String value, {Color? color}) => ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: _t(13, FontWeight.w500, AppColors.ink2)),
            const SizedBox(height: 2),
            Text(value, style: _t(15, FontWeight.w800, color ?? AppColors.ink)),
          ],
        ),
      );

  Widget _group(String title, List<Widget> stats) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title.toUpperCase(), style: _t(11.5, FontWeight.w800, AppColors.ink2).copyWith(letterSpacing: .6)),
            const SizedBox(height: 6),
            Wrap(spacing: 24, runSpacing: 10, children: stats),
          ],
        ),
      );

  Widget _row(String k, int paise, {String sign = '', bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(child: Text(k, style: _t(bold ? 14.5 : 13.5, bold ? FontWeight.w800 : FontWeight.w600, AppColors.ink2))),
            Text('$sign₹${dcRs(paise)}',
                style: _t(bold ? 16 : 13.5, FontWeight.w800, color ?? AppColors.ink)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator(minHeight: 2));
    final s = _s;
    if (s == null) {
      return Row(children: [
        Expanded(child: Text(_error ?? '', style: _t(12.5, FontWeight.w700, AppColors.red3))),
        AppButton(gt('Retry'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _load),
      ]);
    }
    final opened = parseIst(s.openedAt);
    final since = opened == null
        ? ''
        : '${gt('since')} ${opened.day.toString().padLeft(2, '0')}-${opened.month.toString().padLeft(2, '0')} '
            '${opened.hour.toString().padLeft(2, '0')}:${opened.minute.toString().padLeft(2, '0')}';
    final upi = s.salesByMode['UPI'] ?? 0;
    final card = s.salesByMode['CARD'] ?? 0;
    final credit = s.salesByMode['CREDIT'] ?? 0;
    final repayOther = s.repaymentsByMode.entries.where((e) => e.key != 'CASH').fold<int>(0, (a, e) => a + e.value);
    String rs(int p) => '₹${dcRs(p)}';
    const red = AppColors.red3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
              child: Text('${gt("Today's summary")}${since.isEmpty ? '' : ' ($since)'}',
                  style: _t(14, FontWeight.w800, AppColors.ink))),
          IconButton(
              tooltip: gt('Refresh'),
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.refresh, size: 18),
              onPressed: _load),
        ]),
        _group(gt('Sales'), [
          _stat(gt('Bills today'), '${s.bills}'),
          _stat(gt('Total sales'), rs(s.billsTotalPaise)),
          _stat(gt('Cash'), rs(s.cashSalesPaise)),
          _stat('UPI', rs(upi)),
          _stat(gt('Card'), rs(card)),
          _stat(gt('Sold on credit'), rs(credit), color: credit > 0 ? red : null),
        ]),
        const Divider(height: 22, color: AppColors.line),
        _group(gt('Cash receipts and expenses'), [
          _stat(gt('Credit received (cash)'), rs(s.cashRepaymentsPaise)),
          if (repayOther > 0) _stat(gt('Credit received (UPI / card)'), rs(repayOther)),
          if (s.cashSupplierRefundsPaise > 0) _stat(gt('Supplier refunds (cash)'), rs(s.cashSupplierRefundsPaise)),
          if (s.otherCashInPaise > 0) _stat(gt('Other cash added'), rs(s.otherCashInPaise)),
          _stat(gt('Cash expenses'), rs(s.cashExpensesPaise), color: s.cashExpensesPaise > 0 ? red : null),
          if (s.cashSupplierPaymentsPaise > 0) _stat(gt('Supplier payments (cash)'), rs(s.cashSupplierPaymentsPaise), color: red),
          if (s.cashRefundsPaise > 0) _stat(gt('Cash refunds'), rs(s.cashRefundsPaise), color: red),
          if (s.otherCashOutPaise > 0) _stat(gt('Other cash taken out'), rs(s.otherCashOutPaise), color: red),
        ]),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 4),
            dense: true,
            title: Text(gt('How the drawer cash is worked out'), style: _t(13, FontWeight.w700, AppColors.navy)),
            children: [
          _row(gt('Cash you started with'), s.openingPaise),
          _row(gt('+ Cash sales'), s.cashSalesPaise),
          if (s.cashRepaymentsPaise > 0) _row(gt('+ Credit money received in cash'), s.cashRepaymentsPaise),
          if (s.cashSupplierRefundsPaise + s.otherCashInPaise > 0)
            _row(gt('+ Other cash in'), s.cashSupplierRefundsPaise + s.otherCashInPaise),
          if (s.cashRefundsPaise > 0) _row(gt('− Cash refunds'), s.cashRefundsPaise),
          if (s.cashExpensesPaise > 0) _row(gt('− Cash expenses'), s.cashExpensesPaise),
          if (s.cashSupplierPaymentsPaise + s.otherCashOutPaise > 0)
            _row(gt('− Supplier payments and other cash out'), s.cashSupplierPaymentsPaise + s.otherCashOutPaise),
          const Divider(height: 18, color: AppColors.line),
          _row(gt('Cash that should be in the drawer'), s.expectedCashPaise, bold: true, color: AppColors.navy),
            ],
          ),
        ),
      ],
    );
  }
}
