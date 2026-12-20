import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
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

/// The bank statement (passbook) of one money account: day by day the
/// opening balance, every credit (money in) and debit (money out) with the
/// running balance, and the closing balance, which is the next day's opening.
/// UPI, card and online receipts, udhar repayments, supplier payments,
/// expenses, refunds and hand-entered entries all show here. The opening of a
/// day can be set to the real passbook figure, and bank charges, interest or
/// owner money can be added.
class AdminBankStatementScreen extends StatefulWidget {
  final Map<String, String> query;
  const AdminBankStatementScreen({super.key, this.query = const {}});

  @override
  State<AdminBankStatementScreen> createState() => _AdminBankStatementScreenState();
}

class _AdminBankStatementScreenState extends State<AdminBankStatementScreen> {
  late DateTime _today;
  late String _from;
  late String _to;
  String _quick = 'today';
  List<Map<String, dynamic>> _accounts = const [];
  String? _account;
  Map<String, dynamic>? _data;

  /// The whole bank side of the day book: every UPI, card, online and bank
  /// payment, whichever QR, machine or bank account it was saved to.
  static const _all = 'ALL';
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final n = istNow();
    _today = DateTime(n.year, n.month, n.day);
    _from = _to = ymd(_today);
    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    try {
      final raw = await Api.instance.client.get('/admin/money-accounts', query: {'active': 'true', 'size': '100'});
      final all = ((raw as Map)['items'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      // banks first, then UPI / card / gateway, then cash
      int rank(Map a) => switch (a['kind']) { 'BANK' => 0, 'UPI' => 1, 'CARD_TERMINAL' => 2, 'GATEWAY' => 3, _ => 4 };
      all.sort((a, b) => rank(a).compareTo(rank(b)));
      if (!mounted) return;
      final want = widget.query['account'];
      setState(() {
        _accounts = all;
        // "all bank money" (the bank side of the day book) unless one account was asked for
        _account = all.any((a) => a['id'] == want) ? want : _all;
      });
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.message : gt('Could not load');
      });
    }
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
        f = t.subtract(Duration(days: t.weekday - 1));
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
    final acc = _account;
    if (acc == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = await Api.instance.client.get(
          acc == _all ? '/admin/reports/day-book/bank-statement' : '/admin/money-accounts/$acc/statement',
          query: {'from': _from, 'to': _to});
      if (!mounted) return;
      setState(() {
        _data = Map<String, dynamic>.from(raw as Map);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? gt(ApiException.fieldError(e.fields, ['to', 'from']) ?? e.message) : gt('Could not load');
      });
    }
  }

  Future<void> _pick(bool start) async {
    final d = await pickYmd(context, start ? _from : _to, last: _today);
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

  Map<String, dynamic>? get _acc {
    for (final a in _accounts) {
      if (a['id'] == _account) return a;
    }
    return null;
  }

  static num _n(Object? v) => (v as num?) ?? 0;

  static String _rs(num paise, {bool dash = true}) {
    if (paise == 0 && dash) return '—';
    final neg = paise < 0;
    final v = paise.abs();
    final r = v ~/ 100, p = (v % 100).toInt();
    final s = r.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+\d$)'), (m) => '${m[1]},');
    return '${neg ? '- ' : ''}₹$s${p == 0 ? '' : '.${p.toString().padLeft(2, '0')}'}';
  }

  static String _dmy(String ymd) => ymd.length == 10 ? '${ymd.substring(8)}-${ymd.substring(5, 7)}-${ymd.substring(0, 4)}' : ymd;

  String _time(String? iso) {
    final t = parseIst(iso);
    if (t == null) return '';
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'am' : 'pm'}';
  }

  static String _kindLabel(String? k) => switch (k) {
        'BANK' => gt('Bank'),
        'UPI' => gt('UPI QR'),
        'CARD_TERMINAL' => gt('Card machine'),
        'GATEWAY' => gt('Online gateway'),
        'CASH' => gt('Cash'),
        _ => k ?? '',
      };

  // ------------------------------------------------------------------ actions

  Map<String, dynamic>? get _firstBank {
    for (final a in _accounts) {
      if (a['kind'] == 'BANK') return a;
    }
    return null;
  }

  Future<void> _setOpening() async {
    final d = _data;
    if (d == null) return;
    if (_account == _all) {
      final saved = await showDayBookOpeningDialog(context, date: _from, cashPaise: 0, bankPaise: _n(d['openingPaise']).toInt(), bankOnly: true);
      if (saved) {
        showToast(gt('Opening balance saved'), 'success');
        _load();
      }
      return;
    }
    final a = _acc;
    if (a == null) return;
    final saved = await showAccountOpeningDialog(context,
        accountId: '${a['id']}', accountName: '${a['name']}', date: _from, currentPaise: _n(d['openingPaise']).toInt());
    if (saved) {
      showToast(gt('Opening balance saved'), 'success');
      _load();
    }
  }

  Future<void> _addEntry() async {
    final a = _account == _all ? _firstBank : _acc;
    if (a == null) {
      showToast(gt('Add your bank account first: Bank and settlements → Accounts → Add account.'), 'error');
      return;
    }
    final saved = await _showEntryDialog(context, '${a['id']}', '${a['name']}', _to);
    if (saved) {
      showToast(gt('Entry saved'), 'success');
      _load();
    }
  }

  Future<void> _toggleDirect(bool on) async {
    final a = _acc;
    if (a == null) return;
    try {
      final r = await Api.instance.client.post('/admin/money-accounts/${a['id']}/direct-to-bank', body: {'on': on});
      if (!mounted) return;
      setState(() => a['directToBank'] = (r as Map)['directToBank'] == true);
      showToast(on ? gt('Its money now shows in the bank statement') : gt('Switched off'), 'success');
      _load();
    } on ApiException catch (e) {
      showToast(gt(ApiException.fieldError(e.fields, ['directToBank', 'settlesToAccountId']) ?? e.message), 'error');
    }
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final a = _acc;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
            title: gt('Bank statement'),
            sub: gt('Passbook: every credit and debit, day by day, with the balance'),
            bell: false,
            onBack: () => go('/admin/bank'),
          ),
          ScreenScroll(
            bottom: 32,
            onRefresh: _load,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              CardPanel(
                title: gt('Account and period'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (_accounts.isNotEmpty) ...[
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      AppChip(gt('All bank money (UPI + card + bank)'), small: true, selected: _account == _all, onTap: () {
                        if (_account == _all) return;
                        setState(() => _account = _all);
                        _load();
                      }),
                      for (final x in _accounts)
                        AppChip('${_kindLabel(x['kind'] as String?)}: ${x['name']}', small: true, selected: _account == x['id'], onTap: () {
                          if (_account == x['id']) return;
                          setState(() => _account = x['id'] as String?);
                          _load();
                        }),
                    ]),
                    const SizedBox(height: 12),
                  ],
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
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    if (_account == _all)
                      ReportDownloadButtons(
                          path: '/admin/reports/day-book/bank-statement/export', query: {'from': _from, 'to': _to}, fileName: 'BANK_STATEMENT_$_from')
                    else if (a != null)
                      ReportDownloadButtons(
                          path: '/admin/money-accounts/${a['id']}/statement/export',
                          query: {'from': _from, 'to': _to},
                          fileName: 'BANK_STATEMENT_$_from'),
                    AppButton(gt('Set opening balance'), icon: 'edit', size: BtnSize.sm, variant: BtnVariant.secondary,
                        onTap: _data == null ? null : _setOpening),
                    AppButton(gt('Add entry'), icon: 'plus', size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _addEntry),
                  ]),
                  if (_account == _all) ...[
                    const SizedBox(height: 10),
                    Hint(gt('Same as the bank side of the day book: every UPI, card, online and bank payment, whichever QR, card machine or bank account it was saved to. Pick one account above to see only that account.')),
                  ],
                  if (a != null && const {'UPI', 'CARD_TERMINAL', 'GATEWAY'}.contains(a['kind'])) ...[
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: a['directToBank'] == true,
                      onChanged: a['settlesToAccountId'] == null ? null : _toggleDirect,
                      title: Text(gt('Money reaches the bank straight away'), style: labelText(13, FontWeight.w800)),
                      subtitle: Text(
                          a['settlesToAccountId'] == null
                              ? gt('First choose the bank it pays into: Bank and settlements → Accounts → edit this account.')
                              : gt('Turn on for a shop UPI QR or soundbox whose money lands in the bank at once. Its receipts then show in the bank statement.'),
                          style: labelText(11.5, FontWeight.w600, AppColors.ink3)),
                    ),
                  ],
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

  Widget _stat(String label, num v, Color c) => Container(
        constraints: const BoxConstraints(minWidth: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: AppColors.white, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(gt(label), style: labelText(11.5, FontWeight.w700, AppColors.ink3)),
          const SizedBox(height: 2),
          Text(_rs(v, dash: false), style: labelText(16, FontWeight.w900, c)),
        ]),
      );

  DataCell _txt(String s, {double max = 340, bool bold = false, Color? color}) => DataCell(ConstrainedBox(
      constraints: BoxConstraints(maxWidth: max),
      child: Text(s, maxLines: 2, overflow: TextOverflow.ellipsis,
          style: labelText(12.5, bold ? FontWeight.w800 : FontWeight.w600, color ?? AppColors.ink))));

  DataCell _amt(num p, {bool bold = false, Color? color, bool dash = true}) =>
      DataCell(Text(_rs(p, dash: dash), style: labelText(12.5, bold ? FontWeight.w900 : FontWeight.w700, color ?? AppColors.ink)));

  List<Widget> _body(Map<String, dynamic> d) {
    final days = [for (final x in (d['days'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
    final opening = _n(d['openingPaise']), credit = _n(d['creditPaise']), debit = _n(d['debitPaise']), closing = _n(d['closingPaise']);
    final rows = <DataRow>[];
    var stripe = false;
    for (final day in days) {
      final lines = [for (final x in (day['lines'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
      // a long period lists only the days with money moving; one or a few days show every day
      if (lines.isEmpty && days.length > 7) continue;
      final date = _dmy('${day['date']}');
      rows.add(DataRow(color: const WidgetStatePropertyAll(AppColors.navyTint), cells: [
        _txt(date, bold: true, color: AppColors.navy),
        _txt(gt('Opening balance'), bold: true, color: AppColors.navy),
        const DataCell(Text('')),
        const DataCell(Text('')),
        _amt(_n(day['openingPaise']), bold: true, color: AppColors.navy, dash: false),
      ]));
      for (final l in lines) {
        stripe = !stripe;
        final cr = _n(l['creditPaise']), dr = _n(l['debitPaise']);
        rows.add(DataRow(color: stripe ? null : const WidgetStatePropertyAll(Color(0xFFF7F8FB)), cells: [
          _txt(_time(l['at'] as String?), max: 90, color: AppColors.ink3),
          _txt('${l['particulars'] ?? ''}'),
          _amt(dr, color: AppColors.red3),
          _amt(cr, color: AppColors.green),
          _amt(_n(l['balancePaise']), dash: false),
        ]));
      }
      if (lines.isEmpty) {
        rows.add(DataRow(cells: [
          const DataCell(Text('')),
          _txt(gt('No money in or out this day'), color: AppColors.ink3),
          const DataCell(Text('')),
          const DataCell(Text('')),
          const DataCell(Text('')),
        ]));
      }
      rows.add(DataRow(cells: [
        const DataCell(Text('')),
        _txt('${gt('Closing of')} $date', bold: true),
        _amt(_n(day['debitPaise']), bold: true, color: AppColors.red3),
        _amt(_n(day['creditPaise']), bold: true, color: AppColors.green),
        _amt(_n(day['closingPaise']), bold: true, dash: false),
      ]));
    }
    return [
      Wrap(spacing: 8, runSpacing: 8, children: [
        _stat('Opening balance', opening, opening < 0 ? AppColors.red3 : AppColors.ink),
        _stat('Money in (credit)', credit, AppColors.green),
        _stat('Money out (debit)', debit, AppColors.red3),
        _stat('Closing balance', closing, closing < 0 ? AppColors.red3 : AppColors.navy),
      ]),
      const SizedBox(height: 12),
      CardPanel(
        title: '${gt('Statement')} · ${d['accountName'] ?? ''}',
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            child: Hint(gt('Credit = money in (UPI, card, online, udhar received, interest). Debit = money out (suppliers, expenses, refunds, charges). Each day closes at the balance the next day opens with.')),
          ),
          if (d['cut'] == true)
            Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 6), child: Hint(gt('Only the first 20,000 lines are shown. Choose fewer days to see the rest.'))),
          if (rows.isEmpty)
            Padding(padding: const EdgeInsets.all(12), child: Hint(gt('No money came in or went out in this period.')))
          else
            HScroll(
              child: DataTable(
                headingTextStyle: labelText(12, FontWeight.w800, AppColors.ink2),
                dataTextStyle: labelText(12.5, FontWeight.w600),
                columnSpacing: 18,
                horizontalMargin: 8,
                headingRowHeight: 38,
                dataRowMinHeight: 34,
                dataRowMaxHeight: 52,
                columns: [
                  DataColumn(label: Text(gt('Date / time'))),
                  DataColumn(label: Text(gt('Particulars'))),
                  DataColumn(label: Text(gt('Debit (out)')), numeric: true),
                  DataColumn(label: Text(gt('Credit (in)')), numeric: true),
                  DataColumn(label: Text(gt('Balance')), numeric: true),
                ],
                rows: rows,
              ),
            ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: [
              Expanded(child: Text(gt('Total of the period'), style: labelText(13, FontWeight.w900, AppColors.navy))),
              Text('${gt('Out')} ${_rs(debit, dash: false)}   ${gt('In')} ${_rs(credit, dash: false)}   ${gt('Closing')} ${_rs(closing, dash: false)}',
                  style: labelText(12.5, FontWeight.w800)),
            ]),
          ),
        ]),
      ),
    ];
  }
}

// ---------------------------------------------------------------------------
// Add entry (bank charges, interest, owner money ...)
// ---------------------------------------------------------------------------

const _categories = [
  ('BANK_CHARGE', 'OUT', 'Bank charges'),
  ('INTEREST', 'IN', 'Interest received'),
  ('OWNER_IN', 'IN', 'Owner added money'),
  ('OWNER_OUT', 'OUT', 'Owner took money'),
  ('LOAN_IN', 'IN', 'Loan received'),
  ('LOAN_OUT', 'OUT', 'Loan repaid'),
  ('TRANSFER_IN', 'IN', 'Transfer in'),
  ('TRANSFER_OUT', 'OUT', 'Transfer out'),
  ('OTHER_IN', 'IN', 'Other income'),
  ('OTHER_OUT', 'OUT', 'Other payment'),
];

Future<bool> _showEntryDialog(BuildContext context, String accountId, String accountName, String day) async {
  var cat = _categories.first;
  final amount = TextEditingController();
  final note = TextEditingController();
  var date = day;
  var saving = false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      Future<void> save() async {
        final v = double.tryParse(amount.text.replaceAll(',', '').trim());
        if (v == null || v <= 0) {
          showToast(gt('Enter the amount'), 'error');
          return;
        }
        set(() => saving = true);
        try {
          // at noon India time of the chosen day, or now for today
          final now = istNow();
          final isToday = date == ymd(DateTime(now.year, now.month, now.day));
          final at = isToday ? null : '${date}T12:00:00+05:30';
          await Api.instance.client.post('/admin/money-accounts/$accountId/entries', body: {
            'direction': cat.$2,
            'amountPaise': (v * 100).round(),
            'category': cat.$1,
            'note': note.text.trim(),
            if (at != null) 'at': at,
          });
          if (ctx.mounted) Navigator.of(ctx).pop(true);
        } on ApiException catch (e) {
          showToast(gt(ApiException.fieldError(e.fields, ['amountPaise', 'direction', 'category', 'note']) ?? e.message), 'error');
          set(() => saving = false);
        } catch (_) {
          showToast(gt('Could not save. Please try again.'), 'error');
          set(() => saving = false);
        }
      }

      return AlertDialog(
        title: Text('${gt('Add entry')} · $accountName'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(gt('For money that no bill, purchase or expense records: bank charges, interest, owner money, a loan or a transfer.'),
                  style: labelText(12, FontWeight.w600, AppColors.ink3)),
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final c in _categories)
                  ChoiceChip(
                    label: Text('${gt(c.$3)} ${c.$2 == 'IN' ? '(+)' : '(−)'}'),
                    selected: cat.$1 == c.$1,
                    onSelected: (_) => set(() => cat = c),
                  ),
              ]),
              const SizedBox(height: 12),
              TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                decoration: InputDecoration(
                    isDense: true,
                    labelText: cat.$2 == 'IN' ? gt('Amount in') : gt('Amount out'),
                    prefixText: '₹ ',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: () async {
                  final d = await pickYmd(ctx, date, last: DateTime.now());
                  if (d != null) set(() => date = d);
                },
                child: InputDecorator(
                  decoration: InputDecoration(isDense: true, labelText: gt('Date'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
                  child: Text(pDate(date)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: note,
                maxLength: 200,
                decoration: InputDecoration(isDense: true, labelText: gt('Note (optional)'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.of(ctx).pop(false), child: Text(gt('Cancel'))),
          FilledButton(onPressed: saving ? null : save, child: Text(saving ? gt('Saving…') : gt('Save'))),
        ],
      );
    }),
  );
  return ok == true;
}
