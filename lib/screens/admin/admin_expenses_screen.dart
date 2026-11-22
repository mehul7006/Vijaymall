import 'package:flutter/material.dart';

import '../../data/api/api_client.dart' show newIdempotencyKey;
import '../../data/api/api_exception.dart';
import '../../data/api/expense_api.dart';
import '../../data/bank_store.dart';
import '../../data/ist.dart';
import '../../state/app_state.dart' show money;
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/fields.dart';
import '../../widgets/panels.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';

/// `#/admin/expenses` - other expenses of the shop (rent, electricity,
/// salary, tea...). Each is paid from the cash drawer or a bank account and
/// comes off that account's balance at once (it shows in the account's book,
/// Bank and settlements > Accounts). Cancelling puts the money back.
class AdminExpensesScreen extends StatefulWidget {
  const AdminExpensesScreen({super.key});

  @override
  State<AdminExpensesScreen> createState() => _AdminExpensesScreenState();
}

String _rs(int paise) {
  final a = paise.abs();
  return '₹${paise < 0 ? '-' : ''}${money(a ~/ 100)}.${(a % 100).toString().padLeft(2, '0')}';
}

String _day(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

TextStyle _t(double size, FontWeight w, Color c) =>
    TextStyle(fontFamily: AppTheme.uiFont, fontSize: size, fontWeight: w, color: c, height: 1.35);

class _AdminExpensesScreenState extends State<AdminExpensesScreen> {
  String _range = 'MONTH'; // TODAY | MONTH | 30D | ALL
  String? _headId;
  bool _showCancelled = false;
  ExpenseListing? _data;
  List<ExpenseHead> _heads = const [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    BankStore.instance.loadAccounts();
    _load();
  }

  (String?, String?) get _dates {
    final now = istNow();
    final today = DateTime(now.year, now.month, now.day);
    return switch (_range) {
      'TODAY' => (_day(today), _day(today)),
      'MONTH' => (_day(DateTime(today.year, today.month, 1)), _day(today)),
      '30D' => (_day(today.subtract(const Duration(days: 29))), _day(today)),
      _ => (null, null),
    };
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final (from, to) = _dates;
      final r = await Future.wait([
        ExpenseApi.instance.list(from: from, to: to, headId: _headId, includeCancelled: _showCancelled),
        ExpenseApi.instance.heads(),
      ]);
      if (!mounted) return;
      setState(() {
        _data = r[0] as ExpenseListing;
        _heads = r[1] as List<ExpenseHead>;
        _error = null;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() {
        _error = gt('Could not load the expenses.');
        _loading = false;
      });
    }
  }

  Future<void> _add() async {
    final ok = await showAppSheet<bool>(
      context: context,
      title: gt('Add expense'),
      sub: gt('It comes off the cash or bank balance at once'),
      builder: (_) => _ExpenseForm(heads: _heads.where((h) => h.active).toList()),
    );
    if (ok == true) _load();
  }

  Future<void> _manageHeads() async {
    await showAppSheet<void>(
      context: context,
      title: gt('Expense heads'),
      sub: gt('The kinds of expense you pick from'),
      builder: (_) => const _HeadsBody(),
    );
    _load();
  }

  Future<void> _cancel(Expense e) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(gt('Cancel this expense?')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${e.headName} · ${_rs(e.amountPaise)} ${gt('goes back to')} ${e.accountName}.'),
          const SizedBox(height: 10),
          TextField(controller: reason, maxLength: 200, decoration: InputDecoration(labelText: gt('Reason (required)'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(gt('Keep'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(gt('Cancel expense'))),
        ],
      ),
    );
    final why = reason.text.trim();
    reason.dispose();
    if (ok != true) return;
    if (why.isEmpty) {
      showToast(gt('Write why it is cancelled'), 'error');
      return;
    }
    try {
      await ExpenseApi.instance.cancel(e.id, why);
      showToast(gt('Expense cancelled, the money is back in the account'), 'success');
      _load();
    } on ApiException catch (x) {
      showToast(x.message, 'error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            AdminHead(
              title: gt('Expenses'),
              sub: gt('Rent, electricity, salary and other money paid out'),
              bell: false,
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: AppButton(gt('+ Add expense'), size: BtnSize.sm, onTap: _add),
                ),
              ],
            ),
            ScreenScroll(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ChipRail(children: [
                        for (final r in const [('TODAY', 'Today'), ('MONTH', 'This month'), ('30D', 'Last 30 days'), ('ALL', 'All')]) ...[
                          AppChip(r.$2, small: true, selected: _range == r.$1, onTap: () {
                            _range = r.$1;
                            _load();
                          }),
                          const SizedBox(width: 6),
                        ],
                        AppChip(_showCancelled ? 'Hide cancelled' : 'Show cancelled', small: true, selected: _showCancelled, onTap: () {
                          _showCancelled = !_showCancelled;
                          _load();
                        }),
                        const SizedBox(width: 6),
                        AppChip('Manage heads', small: true, selected: false, onTap: _manageHeads),
                      ]),
                      const SizedBox(height: 12),
                      if (_loading && d == null)
                        const SkeletonRows(rows: 5)
                      else if (_error != null)
                        ErrorRetry(message: _error!, onRetry: _load)
                      else if (d != null) ...[
                        CardPanel(
                          title: '${gt('Total')} ${_rs(d.totalPaise)}',
                          child: d.byHead.isEmpty
                              ? Text(gt('No expenses in this period.'), style: _t(13, FontWeight.w600, AppColors.ink3))
                              : Wrap(spacing: 8, runSpacing: 8, children: [
                                  for (final h in d.byHead)
                                    AppChip('${h.headName} ${_rs(h.totalPaise)}', small: true, selected: _headId == h.headId, onTap: () {
                                      _headId = _headId == h.headId ? null : h.headId;
                                      _load();
                                    }),
                                ]),
                        ),
                        const SizedBox(height: 12),
                        if (d.items.isEmpty)
                          EmptyState(
                            icon: 'info',
                            title: gt('No expenses yet'),
                            copy: gt('Add rent, electricity, salary or any other money paid out. Pick whether it was paid from cash or a bank account.'),
                          ),
                        for (final e in d.items) _row(e),
                        if (d.hasMore)
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(gt('Showing the latest 50. Narrow the period to see older ones.'),
                                style: _t(12, FontWeight.w600, AppColors.ink3)),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(Expense e) {
    final t = parseIst(e.paidAt);
    final when = t == null ? '' : '${t.day.toString().padLeft(2, '0')}-${t.month.toString().padLeft(2, '0')}-${t.year}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.paidTo.isEmpty ? e.headName : '${e.headName} · ${e.paidTo}',
                style: _t(14, FontWeight.w800, e.cancelled ? AppColors.ink3 : AppColors.ink)),
            Text(
              [
                when,
                '${e.accountKind == 'CASH' ? gt('Cash') : gt('Bank')}: ${e.accountName}',
                if (e.reference.isNotEmpty) e.reference,
                if (e.note.isNotEmpty) e.note,
                if (e.cancelled) '${gt('Cancelled')}: ${e.voidReason ?? ''}',
              ].join(' · '),
              style: _t(12, FontWeight.w600, e.cancelled ? AppColors.red : AppColors.ink3),
            ),
          ]),
        ),
        Text(_rs(e.amountPaise),
            style: _t(15, FontWeight.w800, e.cancelled ? AppColors.ink3 : AppColors.red3)
                .copyWith(decoration: e.cancelled ? TextDecoration.lineThrough : null)),
        if (!e.cancelled)
          IconButton(
            tooltip: gt('Cancel expense'),
            icon: const Icon(Icons.undo, size: 20, color: AppColors.ink3),
            onPressed: () => _cancel(e),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Add expense
// ---------------------------------------------------------------------------

class _ExpenseForm extends StatefulWidget {
  const _ExpenseForm({required this.heads});

  final List<ExpenseHead> heads;

  @override
  State<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<_ExpenseForm> {
  final _amount = TextEditingController();
  final _paidTo = TextEditingController();
  final _ref = TextEditingController();
  final _note = TextEditingController();
  late List<ExpenseHead> _heads = widget.heads;
  String? _headId;
  String? _accountId;
  DateTime? _date; // null = today, now
  Map<String, String> _err = {};
  bool _busy = false;
  final String _key = newIdempotencyKey();

  @override
  void initState() {
    super.initState();
    BankStore.instance.addListener(_changed);
    BankStore.instance.loadAccounts().then((_) => _defaultAccount());
    WidgetsBinding.instance.addPostFrameCallback((_) => _defaultAccount());
  }

  @override
  void dispose() {
    BankStore.instance.removeListener(_changed);
    _amount.dispose();
    _paidTo.dispose();
    _ref.dispose();
    _note.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
    _defaultAccount();
  }

  /// The cash drawer is the usual way to pay a small expense.
  void _defaultAccount() {
    if (!mounted || _accountId != null) return;
    final cash = BankStore.instance.active(const ['CASH']);
    if (cash.isNotEmpty) setState(() => _accountId = cash.first.id);
  }

  Future<void> _newHead() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(gt('New expense head')),
        content: TextField(controller: c, maxLength: 60, autofocus: true, decoration: InputDecoration(labelText: gt('Name, e.g. Packing material'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(gt('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(gt('Add'))),
        ],
      ),
    );
    c.dispose();
    if (name == null || name.isEmpty) return;
    try {
      final h = await ExpenseApi.instance.createHead(name);
      setState(() {
        _heads = [..._heads, h];
        _headId = h.id;
      });
    } on ApiException catch (e) {
      showToast(e.message, 'error');
    }
  }

  Future<void> _pickDate() async {
    final now = istNow();
    final d = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _save() async {
    final err = <String, String>{};
    final v = double.tryParse(_amount.text.trim());
    final paise = v == null ? null : (v * 100).round();
    if (_headId == null) err['headId'] = gt('Choose what the expense is for');
    if (paise == null || paise < 1) err['amountPaise'] = gt('Enter the amount');
    if (_accountId == null) err['moneyAccountId'] = gt('Choose where the money was paid from');
    if (err.isNotEmpty) {
      setState(() => _err = err);
      return;
    }
    final d = _date;
    final now = istNow();
    final isToday = d == null || (d.year == now.year && d.month == now.month && d.day == now.day);
    setState(() {
      _busy = true;
      _err = {};
    });
    try {
      await ExpenseApi.instance.add({
        'headId': _headId,
        'amountPaise': paise,
        'moneyAccountId': _accountId,
        // an earlier day is booked at noon India time on that day
        if (!isToday) 'paidAt': '${_day(d)}T12:00:00+05:30',
        if (_paidTo.text.trim().isNotEmpty) 'paidTo': _paidTo.text.trim(),
        if (_ref.text.trim().isNotEmpty) 'reference': _ref.text.trim(),
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      }, _key);
      showToast(gt('Expense saved'), 'success');
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _err = e.fields.isEmpty ? {'_': e.message} : Map.of(e.fields);
          _busy = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _err = {'_': gt('Could not save the expense.')};
          _busy = false;
        });
      }
    }
  }

  Widget _error(String k) => _err[k] == null
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(top: 4), child: Text(_err[k]!, style: _t(12, FontWeight.w700, AppColors.red)));

  @override
  Widget build(BuildContext context) {
    final accounts = BankStore.instance.active(const ['CASH', 'BANK']);
    final d = _date;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(gt('What for'), style: _t(13, FontWeight.w800, AppColors.ink2)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final h in _heads)
              AppChip(h.name, small: true, selected: _headId == h.id, onTap: () => setState(() => _headId = h.id)),
            AppChip('+ New head', small: true, selected: false, onTap: _newHead),
          ]),
          _error('headId'),
          const SizedBox(height: 12),
          AppField(label: gt('Amount (₹)'), controller: _amount, numeric: true, error: _err['amountPaise']),
          const SizedBox(height: 12),
          Text(gt('Paid from'), style: _t(13, FontWeight.w800, AppColors.ink2)),
          const SizedBox(height: 6),
          if (!BankStore.instance.accountsLoaded)
            const LinearProgressIndicator(minHeight: 2)
          else if (accounts.isEmpty)
            Hint(gt('No cash or bank account is set up. Add one under Bank and settlements > Accounts.'))
          else
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in accounts)
                AppChip('${a.kind == 'CASH' ? gt('Cash') : gt('Bank')}: ${a.name}',
                    small: true, selected: _accountId == a.id, onTap: () => setState(() => _accountId = a.id)),
            ]),
          _error('moneyAccountId'),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: Text(
                  d == null ? gt('Date: today') : '${gt('Date')}: ${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}',
                  style: _t(13.5, FontWeight.w700, AppColors.ink)),
            ),
            AppButton(gt('Change date'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _pickDate),
          ]),
          _error('paidAt'),
          const SizedBox(height: 12),
          AppField(label: gt('Paid to (optional)'), controller: _paidTo, maxLength: 100, error: _err['paidTo']),
          const SizedBox(height: 8),
          AppField(label: gt('Bill / cheque / UTR number (optional)'), controller: _ref, maxLength: 100, error: _err['reference']),
          const SizedBox(height: 8),
          AppField(label: gt('Note (optional)'), controller: _note, maxLength: 200, error: _err['note']),
          _error('_'),
          const SizedBox(height: 14),
          AppButton(gt('Save expense'), block: true, loading: _busy, onTap: _busy ? null : _save),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Manage heads
// ---------------------------------------------------------------------------

class _HeadsBody extends StatefulWidget {
  const _HeadsBody();

  @override
  State<_HeadsBody> createState() => _HeadsBodyState();
}

class _HeadsBodyState extends State<_HeadsBody> {
  List<ExpenseHead>? _heads;
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final h = await ExpenseApi.instance.heads();
      if (mounted) setState(() => _heads = h);
    } on ApiException catch (e) {
      showToast(e.message, 'error');
    }
  }

  Future<void> _add() async {
    if (_name.text.trim().isEmpty) return;
    try {
      await ExpenseApi.instance.createHead(_name.text);
      _name.clear();
      _load();
    } on ApiException catch (e) {
      showToast(e.message, 'error');
    }
  }

  Future<void> _toggle(ExpenseHead h) async {
    try {
      await ExpenseApi.instance.updateHead(h.id, active: !h.active);
      _load();
    } on ApiException catch (e) {
      showToast(e.message, 'error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final heads = _heads;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: AppField(label: gt('New head'), controller: _name, maxLength: 60)),
            const SizedBox(width: 8),
            AppButton(gt('Add'), size: BtnSize.sm, onTap: _add),
          ]),
          const SizedBox(height: 10),
          if (heads == null)
            const SkeletonRows(rows: 4)
          else
            for (final h in heads)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(h.name, style: _t(14, FontWeight.w700, h.active ? AppColors.ink : AppColors.ink3)),
                subtitle: Text(h.active ? gt('Offered when adding an expense') : gt('Switched off'),
                    style: _t(12, FontWeight.w600, AppColors.ink3)),
                value: h.active,
                onChanged: (_) => _toggle(h),
              ),
        ]),
      ),
    );
  }
}
