import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
import '../../data/api/financials_api.dart';
import '../../data/ist.dart';
import '../../nav/nav.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/h_scroll.dart';
import '../../widgets/panels.dart';
import '../../widgets/report_download.dart';
import '../../widgets/toast.dart';
import 'admin_labels_common.dart' show labelText;
import 'admin_purchases_common.dart' show pDate, pickYmd, ymd;
import 'opening_balance_dialog.dart';

/// `#/admin/day-book` — the day book (rojmel): money received bill by bill and money paid to suppliers and for
/// expenses, each split into cash (counter) and bank, with totals; for today, yesterday, this week, this month or
/// any dates. Excel download.
class AdminDayBookScreen extends StatefulWidget {
  const AdminDayBookScreen({super.key});

  @override
  State<AdminDayBookScreen> createState() => _AdminDayBookScreenState();
}

class _AdminDayBookScreenState extends State<AdminDayBookScreen> {
  final _api = FinancialsApi(Api.instance.client);
  late DateTime _today;
  late String _from;
  late String _to;
  String _quick = 'today';
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;
  int _showIn = 200;
  int _showOut = 200;

  @override
  void initState() {
    super.initState();
    final n = istNow();
    _today = DateTime(n.year, n.month, n.day);
    _applyQuick('today');
  }

  void _applyQuick(String q) {
    final t = _today;
    DateTime f, e;
    switch (q) {
      case 'today':
        f = e = t;
      case 'yesterday':
        f = e = t.subtract(const Duration(days: 1));
      case 'week':
        f = t.subtract(Duration(days: t.weekday - 1)); // from Monday
        e = t;
      case 'month':
        f = DateTime(t.year, t.month, 1);
        e = t;
      case 'lastmonth':
        f = DateTime(t.year, t.month - 1, 1);
        e = DateTime(t.year, t.month, 0);
      default:
        return;
    }
    _quick = q;
    _from = ymd(f);
    _to = ymd(e);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _showIn = _showOut = 200;
    });
    try {
      final d = await _api.dayBook(_from, _to);
      if (!mounted) return;
      setState(() {
        _data = d;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.message : gt('Could not load');
      });
    }
  }

  Future<void> _pick(bool start) async {
    final d = await pickYmd(context, start ? _from : _to);
    if (d == null) return;
    _quick = 'range';
    if (start) {
      _from = d;
      if (_to.compareTo(d) < 0) _to = d;
    } else {
      _to = d;
      if (_from.compareTo(d) > 0) _from = d;
    }
    _load();
  }

  static String _rs(num paise) {
    if (paise == 0) return '—';
    final neg = paise < 0;
    final v = paise.abs();
    final r = v ~/ 100, p = (v % 100).toInt();
    final s = r.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+\d$)'), (m) => '${m[1]},');
    return '${neg ? '- ' : ''}₹$s${p == 0 ? '' : '.${p.toString().padLeft(2, '0')}'}';
  }

  String _when(String? iso) {
    final t = parseIst(iso);
    if (t == null) return '';
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final time = '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'am' : 'pm'}';
    return _from == _to ? time : '${t.day.toString().padLeft(2, '0')}-${t.month.toString().padLeft(2, '0')} $time';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
            title: gt('Day book (rojmel)'),
            sub: gt('Cash counter and bank: money in and money out'),
            bell: false,
            onBack: () => go('/admin/more'),
          ),
          ScreenScroll(
            bottom: 32,
            onRefresh: _load,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              CardPanel(
                title: gt('Period'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final q in const [
                      ('today', 'Today'),
                      ('yesterday', 'Yesterday'),
                      ('week', 'This week'),
                      ('month', 'This month'),
                      ('lastmonth', 'Last month'),
                    ])
                      AppChip(gt(q.$2), small: true, selected: _quick == q.$1, onTap: () => _applyQuick(q.$1)),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: _dateBox(gt('From'), _from, () => _pick(true))),
                    const SizedBox(width: 10),
                    Expanded(child: _dateBox(gt('To'), _to, () => _pick(false))),
                  ]),
                  const SizedBox(height: 12),
                  ReportDownloadButtons(
                      path: '/admin/reports/day-book/export', query: {'from': _from, 'to': _to}, fileName: 'DAY_BOOK_$_from'),
                ]),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                Text(_error!, style: labelText(13, FontWeight.w700, AppColors.red))
              else if (_data != null)
                ..._body(_data!),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _dateBox(String label, String v, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            const Icon(Icons.calendar_today, size: 15, color: AppColors.ink3),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: labelText(11, FontWeight.w700, AppColors.ink3)),
                Text(pDate(v), style: labelText(13.5, FontWeight.w800)),
              ]),
            ),
          ]),
        ),
      );

  // ------------------------------------------------------------------ tables

  static List<Map<String, dynamic>> _list(Object? v) =>
      [for (final x in (v as List? ?? const [])) Map<String, dynamic>.from(x as Map)];

  static num _n(Object? v) => (v as num?) ?? 0;

  DataTable _table(List<String> heads, Set<int> numeric, List<DataRow> rows) => DataTable(
        headingTextStyle: labelText(12, FontWeight.w800, AppColors.ink2),
        dataTextStyle: labelText(12.5, FontWeight.w600),
        columnSpacing: 14,
        horizontalMargin: 8,
        headingRowHeight: 38,
        dataRowMinHeight: 36,
        dataRowMaxHeight: 52,
        columns: [for (var i = 0; i < heads.length; i++) DataColumn(label: Text(gt(heads[i])), numeric: numeric.contains(i))],
        rows: rows,
      );

  DataCell _txt(String s, {double max = 220, bool bold = false, Color? color}) => DataCell(ConstrainedBox(
      constraints: BoxConstraints(maxWidth: max),
      child: Text(s, maxLines: 2, overflow: TextOverflow.ellipsis,
          style: labelText(12.5, bold ? FontWeight.w800 : FontWeight.w600, color ?? AppColors.ink))));

  DataCell _amt(num p, {bool bold = false, Color? color}) =>
      DataCell(Text(_rs(p), style: labelText(12.5, bold ? FontWeight.w900 : FontWeight.w700, color ?? AppColors.ink)));

  DataRow _totalRow(int cells, Map<int, num> amounts, String label) => DataRow(
        color: const WidgetStatePropertyAll(AppColors.navyTint),
        cells: [
          for (var i = 0; i < cells; i++)
            if (i == 0)
              DataCell(Text(gt(label), style: labelText(12.5, FontWeight.w900, AppColors.navy)))
            else if (amounts.containsKey(i))
              _amt(amounts[i]!, bold: true)
            else
              const DataCell(Text('')),
        ],
      );

  Widget _section(String title, String? sub, Widget child) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: CardPanel(
          title: gt(title),
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (sub != null) Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 6), child: Hint(gt(sub))),
            child,
          ]),
        ),
      );

  Widget _more(int shown, int total, VoidCallback onTap) => shown >= total
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 8),
          child: AppButton('${gt('Show more')} (${total - shown})', variant: BtnVariant.secondary, size: BtnSize.sm, onTap: onTap),
        );

  String _kind(String k) => switch (k) {
        'COUNTER_BILL' => gt('Counter bill'),
        'ONLINE_ORDER' => gt('Online order'),
        'UDHAR_RECEIVED' => gt('Udhar received'),
        'SUPPLIER_REFUND' => gt('Refund from supplier'),
        'SUPPLIER' => gt('Supplier payment'),
        'COUNTER_REFUND' || 'ONLINE_REFUND' => gt('Refund to customer'),
        'BALANCE_CORRECTION' => gt('Opening balance changed'),
        _ => '',
      };

  List<Widget> _body(Map<String, dynamic> d) {
    final ins = _list(d['receipts']);
    final outs = _list(d['payments']);
    final suppliers = _list(d['suppliers']);
    final expenses = _list(d['expenses']);
    final byKind = _list(d['receiptsByKind']);
    final t = Map<String, dynamic>.from(d['totals'] as Map? ?? const {});
    final rc = _n(t['receivedCashPaise']), rb = _n(t['receivedBankPaise']), ud = _n(t['udharGivenPaise']);
    final pc = _n(t['paidCashPaise']), pb = _n(t['paidBankPaise']);
    final nc = _n(t['netCashPaise']), nb = _n(t['netBankPaise']);
    final oc = _n(t['openingCashPaise']), ob = _n(t['openingBankPaise']);
    final cc = _n(t['closingCashPaise']), cb = _n(t['closingBankPaise']);

    Widget stat(String label, num v, Color c) => Container(
          width: 170,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: AppColors.white, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(gt(label), style: labelText(11.5, FontWeight.w700, AppColors.ink3)),
            const SizedBox(height: 2),
            Text(v == 0 ? '₹0' : _rs(v), style: labelText(16, FontWeight.w900, c)),
          ]),
        );

    final inRows = ins.take(_showIn).toList();
    final outRows = outs.take(_showOut).toList();
    return [
      Row(children: [
        Expanded(
          child: Text('${gt('Opening balance of')} ${_dmyDay(_from)}', style: labelText(13, FontWeight.w800, AppColors.ink)),
        ),
        AppButton(gt('Change opening balance'), icon: 'edit', size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () async {
          final saved = await showDayBookOpeningDialog(context, date: _from, cashPaise: oc.toInt(), bankPaise: ob.toInt());
          if (saved) {
            showToast(gt('Opening balance saved'), 'success');
            _load();
          }
        }),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        stat('Opening cash', oc, oc < 0 ? AppColors.red3 : AppColors.ink),
        stat('Opening bank', ob, ob < 0 ? AppColors.red3 : AppColors.ink),
        stat('Closing cash', cc, cc < 0 ? AppColors.red3 : AppColors.navy),
        stat('Closing bank', cb, cb < 0 ? AppColors.red3 : AppColors.navy),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        stat('Cash received', rc, AppColors.green),
        stat('Bank received', rb, AppColors.green),
        stat('Cash paid', pc, AppColors.red3),
        stat('Bank paid', pb, AppColors.red3),
        stat('Cash net', nc, nc < 0 ? AppColors.red3 : AppColors.navy),
        stat('Bank net', nb, nb < 0 ? AppColors.red3 : AppColors.navy),
        if (ud > 0) stat('Sold on udhar', ud, AppColors.goldInk),
      ]),
      const SizedBox(height: 12),

      // money in, bill by bill
      _section(
        'Money received (bill wise)',
        'Cash = cash at the counter and cash on delivery. Bank = UPI, card and online. Udhar sold on a bill is shown but is not money received.',
        ins.isEmpty
            ? Padding(padding: const EdgeInsets.all(12), child: Text(gt('Nothing received in these days.'), style: labelText(13, FontWeight.w600, AppColors.ink3)))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                HScroll(
                  child: _table(['Time', 'Bill / receipt', 'Customer / from', 'For', 'How paid', 'Cash', 'Bank', 'Udhar'], {5, 6, 7}, [
                    for (final l in inRows)
                      DataRow(cells: [
                        DataCell(Text(_when(l['at'] as String?))),
                        _txt('${l['ref'] ?? ''}', bold: true, color: AppColors.navy, max: 190),
                        _txt('${l['party'] ?? ''}', max: 200),
                        _txt(_kind('${l['kind']}').isEmpty ? '${l['head'] ?? ''}' : _kind('${l['kind']}'), max: 160),
                        _txt('${l['how'] ?? ''}', max: 230),
                        _amt(_n(l['cashPaise'])),
                        _amt(_n(l['bankPaise'])),
                        _amt(_n(l['udharPaise']), color: AppColors.goldInk),
                      ]),
                    _totalRow(8, {5: rc, 6: rb, 7: ud}, 'Total received'),
                  ]),
                ),
                if (ins.length > inRows.length)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                    child: Text(gt('The Total row is for all entries of these days, also those not shown yet.'),
                        style: labelText(11.5, FontWeight.w600, AppColors.ink3)),
                  ),
                _more(inRows.length, ins.length, () => setState(() => _showIn += 500)),
              ]),
      ),

      // money out, payment by payment
      _section(
        'Money paid (suppliers and expenses)',
        null,
        outs.isEmpty
            ? Padding(padding: const EdgeInsets.all(12), child: Text(gt('Nothing paid in these days.'), style: labelText(13, FontWeight.w600, AppColors.ink3)))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                HScroll(
                  child: _table(['Time', 'Invoice / ref', 'Supplier / paid to', 'For (expense type)', 'How paid', 'Cash', 'Bank'], {5, 6}, [
                    for (final l in outRows)
                      DataRow(cells: [
                        DataCell(Text(_when(l['at'] as String?))),
                        _txt('${l['ref'] ?? ''}', max: 150),
                        _txt('${l['party'] ?? ''}', bold: true, max: 210),
                        _txt(l['kind'] == 'EXPENSE' || _kind('${l['kind']}').isEmpty ? '${l['head'] ?? ''}' : _kind('${l['kind']}'), max: 190),
                        _txt('${l['how'] ?? ''}', max: 170),
                        _amt(_n(l['cashPaise'])),
                        _amt(_n(l['bankPaise'])),
                      ]),
                    _totalRow(7, {5: pc, 6: pb}, 'Total paid'),
                  ]),
                ),
                _more(outRows.length, outs.length, () => setState(() => _showOut += 500)),
              ]),
      ),

      if (suppliers.isNotEmpty)
        _section('Paid to suppliers (supplier wise)', null, _groupTable('Supplier', suppliers)),
      if (expenses.isNotEmpty)
        _section('Expenses (type wise)', null, _groupTable('Expense type', expenses)),

      // the totals at the end
      _section(
        'Total of the period',
        null,
        HScroll(
          child: _table(['', 'Cash', 'Bank', 'Total'], {1, 2, 3}, [
            DataRow(cells: [
              _txt('${gt('Opening balance')} (${pDate(_from)})', bold: true, max: 300),
              _amt(oc, bold: true),
              _amt(ob, bold: true),
              _amt(oc + ob, bold: true),
            ]),
            for (final g in byKind)
              DataRow(cells: [
                _txt('  ${gt('${g['name']}')} (${g['count']})', max: 260),
                _amt(_n(g['cashPaise'])),
                _amt(_n(g['bankPaise'])),
                _amt(_n(g['totalPaise'])),
              ]),
            DataRow(cells: [
              _txt(gt('Total received'), bold: true, color: AppColors.green),
              _amt(rc, bold: true, color: AppColors.green),
              _amt(rb, bold: true, color: AppColors.green),
              _amt(rc + rb, bold: true, color: AppColors.green),
            ]),
            DataRow(cells: [
              _txt(gt('Total paid'), bold: true, color: AppColors.red3),
              _amt(pc, bold: true, color: AppColors.red3),
              _amt(pb, bold: true, color: AppColors.red3),
              _amt(pc + pb, bold: true, color: AppColors.red3),
            ]),
            DataRow(cells: [
              _txt(gt('Net (received - paid)'), bold: true),
              _amt(nc, bold: true),
              _amt(nb, bold: true),
              _amt(nc + nb, bold: true),
            ]),
            DataRow(color: const WidgetStatePropertyAll(AppColors.navyTint), cells: [
              _txt('${gt('Closing balance')} (${pDate(_to)})', bold: true, color: AppColors.navy, max: 300),
              _amt(cc, bold: true, color: AppColors.navy),
              _amt(cb, bold: true, color: AppColors.navy),
              _amt(cc + cb, bold: true, color: AppColors.navy),
            ]),
            if (ud > 0)
              DataRow(cells: [
                _txt(gt('Sold on udhar (not received)'), color: AppColors.goldInk),
                const DataCell(Text('')),
                const DataCell(Text('')),
                _amt(ud, color: AppColors.goldInk),
              ]),
          ]),
        ),
      ),
    ];
  }

  Widget _groupTable(String first, List<Map<String, dynamic>> groups) {
    num c = 0, b = 0;
    for (final g in groups) {
      c += _n(g['cashPaise']);
      b += _n(g['bankPaise']);
    }
    return HScroll(
      child: _table([first, 'Payments', 'Cash', 'Bank', 'Total'], {1, 2, 3, 4}, [
        for (final g in groups)
          DataRow(cells: [
            _txt('${g['name']}', bold: true, max: 260),
            DataCell(Text('${g['count']}')),
            _amt(_n(g['cashPaise'])),
            _amt(_n(g['bankPaise'])),
            _amt(_n(g['totalPaise']), bold: true),
          ]),
        _totalRow(5, {2: c, 3: b, 4: c + b}, 'Total'),
      ]),
    );
  }
}

String _dmyDay(String ymd) => ymd.length == 10 ? '${ymd.substring(8)}-${ymd.substring(5, 7)}-${ymd.substring(0, 4)}' : ymd;
