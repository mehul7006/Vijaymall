import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/api/party_api.dart';
import '../../data/ist.dart';
import '../../nav/nav.dart';
import '../../provider/state_scope.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/buttons.dart';
import '../../widgets/controls.dart';
import '../../widgets/fields.dart';
import '../../widgets/panels.dart';
import '../../widgets/report_download.dart';
import '../../widgets/toast.dart';
import 'admin_accounts_forms.dart';
import 'admin_purchases_common.dart';
import 'typed_date_field.dart';

/// `#/admin/accounts` - customer and supplier accounts together.
///
/// Query: `tab=all|debtors|creditors|pending|advances|daily`;
/// `party=<CUSTOMER|SUPPLIER>:<id>` opens one account with its day-wise ledger.
class AdminAccountsScreen extends StatelessWidget {
  const AdminAccountsScreen({super.key, this.query = const {}});
  final Map<String, String> query;

  @override
  Widget build(BuildContext context) {
    final p = (query['party'] ?? '').split(':');
    if (p.length == 2 && const ['CUSTOMER', 'SUPPLIER'].contains(p[0]) && p[1].isNotEmpty) {
      return _PartyScreen(key: ValueKey(query['party']), type: p[0], id: p[1]);
    }
    return _Hub(key: ValueKey(query['tab'] ?? ''), tab: query['tab'] ?? 'debtors', action: query['do']);
  }
}

void openParty(String type, String id) => go('/admin/accounts?party=$type:$id');

class _Hub extends StatefulWidget {
  const _Hub({super.key, required this.tab, this.action});
  final String tab;

  /// A form to open straight away: `receive`, `pay` or `new`.
  final String? action;
  @override
  State<_Hub> createState() => _HubState();
}

class _HubState extends State<_Hub> {
  static const _tabs = [
    ('debtors', 'Debtors'),
    ('creditors', 'Creditors'),
    ('all', 'All accounts'),
    ('pending', 'Pending bills'),
    ('advances', 'Advances'),
    ('daily', 'Received and paid'),
  ];
  late String _tab = _tabs.any((t) => t.$1 == widget.tab) ? widget.tab : 'debtors';
  PartyTotals? _totals;
  int _round = 0; // raised after every entry, so the open list reloads

  @override
  void initState() {
    super.initState();
    _loadTotals();
    if (widget.action != null) WidgetsBinding.instance.addPostFrameCallback((_) => _act());
  }

  Future<void> _act() async {
    if (!mounted) return;
    switch (widget.action) {
      case 'receive':
        await _voucher(true);
      case 'pay':
        if (!StateScope.read(context).can('PAY_MONEY')) break;
        await _voucher(false);
      case 'new':
        if (await _newAccount()) return;
    }
    // back to the plain page, so the key works again
    if (mounted) Nav.instance.replace('/admin/accounts');
  }

  /// True when an account was opened (its page is shown then).
  Future<bool> _newAccount() async {
    final p = await showPartyForm(context);
    if (p == null || !mounted) return false;
    showToast(gt('Account opened'));
    openParty(p.type, p.id);
    return true;
  }

  Future<void> _loadTotals() async {
    try {
      final t = await PartyApi.instance.totals();
      if (mounted) setState(() => _totals = t);
    } catch (_) {
      // the list below shows its own error
    }
  }

  Future<void> _reload() async {
    setState(() => _round++);
    await _loadTotals();
  }

  Future<void> _voucher(bool received) async {
    final v = await showVoucherForm(context, received: received);
    if (v == null || !mounted) return;
    showToast(gt('Saved'));
    _reload();
    await showVoucher(context, v);
    if (mounted) _reload();
  }

  Widget _tile(String label, String help, int paise, int count, Color color, String tab) => Expanded(
        child: InkWell(
          onTap: () => setState(() => _tab = tab),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: _tab == tab ? color : AppColors.line, width: _tab == tab ? 1.6 : 1),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${gt(label)} ($count)', style: pHead.copyWith(color: color)),
              const SizedBox(height: 2),
              FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(pRs(paise), style: pHead.copyWith(fontSize: 20))),
              Text(gt(help), style: pSub),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pays = StateScope.of(context).can('PAY_MONEY');
    final t = _totals;
    final key = ValueKey('$_tab-$_round');
    return PurchasePage(
      title: gt('Accounts'),
      sub: gt('Customers and suppliers: who has to pay and who has to get'),
      onRefresh: _reload,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _tile('Debtors', 'They have to pay you', t?.debtorPaise ?? 0, t?.debtors ?? 0, AppColors.red, 'debtors'),
          const SizedBox(width: 10),
          _tile('Creditors', 'You have to pay them', t?.creditorPaise ?? 0, t?.creditors ?? 0, AppColors.navy, 'creditors'),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppButton('Received', icon: 'plus', size: BtnSize.sm, onTap: () => _voucher(true)),
          if (pays)
            AppButton('Payment', size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () => _voucher(false)),
          AppButton('New account', size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _newAccount),
        ]),
        const SizedBox(height: 12),
        ChipRail(children: [
          for (final x in _tabs)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: AppChip(gt(x.$2), small: true, selected: _tab == x.$1, onTap: () => setState(() => _tab = x.$1)),
            ),
        ]),
        const SizedBox(height: 12),
        switch (_tab) {
          'pending' => _PendingList(key: key),
          'daily' => _DailyReport(key: key),
          'all' => _PartyList(key: key),
          'advances' => _PartyList(key: key, standing: 'ADVANCE'),
          'creditors' => _PartyList(key: key, standing: 'CREDITOR'),
          _ => _PartyList(key: key, standing: 'DEBTOR'),
        },
      ]),
    );
  }
}

const _types = <(String, String)>[('', 'Customers and suppliers'), ('CUSTOMER', 'Customers'), ('SUPPLIER', 'Suppliers')];

Widget _card({required Widget child, VoidCallback? onTap}) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          border: Border.all(color: AppColors.line),
        ),
        child: child,
      ),
    );

class _PartyList extends StatefulWidget {
  const _PartyList({super.key, this.standing});
  final String? standing;
  @override
  State<_PartyList> createState() => _PartyListState();
}

class _PartyListState extends State<_PartyList> {
  final _q = TextEditingController();
  Timer? _wait;
  String _type = '';
  final List<Party> _rows = [];
  int _page = 0, _gen = 0;
  bool _loading = true, _more = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load({bool next = false}) async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _error = null;
      if (!next) _rows.clear();
    });
    try {
      final r = await PartyApi.instance.list(
          type: _type.isEmpty ? null : _type, standing: widget.standing, q: _q.text, page: next ? _page + 1 : 0);
      if (!mounted || gen != _gen) return;
      setState(() {
        _page = next ? _page + 1 : 0;
        _rows.addAll(r.items);
        _more = r.hasMore;
        _loading = false;
      });
    } catch (e) {
      if (mounted && gen == _gen) {
        setState(() {
          _error = purchaseError(e);
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final advance = widget.standing == 'ADVANCE';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppField(
          label: 'Search accounts',
          controller: _q,
          placeholder: 'Name, mobile or GSTIN',
          onChanged: (_) {
            _wait?.cancel();
            _wait = Timer(const Duration(milliseconds: 300), _load);
          }),
      const SizedBox(height: 8),
      PChoice<String>(
          options: _types,
          value: _type,
          onChanged: (v) {
            _type = v;
            _load();
          }),
      const SizedBox(height: 10),
      ReportDownloadButtons(
          path: '/admin/parties/export',
          query: {
            if (_type.isNotEmpty) 'type': _type,
            if (widget.standing != null) 'standing': widget.standing!,
            if (_q.text.trim().isNotEmpty) 'q': _q.text.trim(),
          },
          fileName: 'ACCOUNTS'),
      const SizedBox(height: 10),
      if (_error != null)
        ErrorRetry(message: _error!, onRetry: _load)
      else if (_rows.isEmpty && _loading)
        const SkeletonRows(rows: 4)
      else if (_rows.isEmpty)
        EmptyState(icon: 'users', title: gt('No accounts here'), copy: gt('Nothing matches this list.'))
      else ...[
        for (final p in _rows)
          _card(
            onTap: () => openParty(p.type, p.id),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, style: pHead),
                  Text('${gt(p.customer ? 'Customer' : 'Supplier')}${p.mobile.isEmpty ? '' : ' · ${p.mobile}'}', style: pSub),
                  if (p.pendingPaise > 0) Text('${gt('Pending bills')} ${pRs(p.pendingPaise)}', style: pSub),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(advance ? pRs(p.advancePaise) : pRs(p.amountPaise),
                    style: pHead.copyWith(fontSize: 15, color: advance ? AppColors.green : standingColor(p.balancePaise))),
                Text(advance ? gt(p.customer ? 'Advance from customer' : 'Advance with supplier') : standingLabel(p.balancePaise),
                    style: pSub),
              ]),
            ]),
          ),
        if (_more)
          AppButton('Load more',
              variant: BtnVariant.secondary, block: true, loading: _loading, onTap: _loading ? null : () => _load(next: true)),
      ],
    ]);
  }
}

class _PendingList extends StatefulWidget {
  const _PendingList({super.key});
  @override
  State<_PendingList> createState() => _PendingListState();
}

class _PendingListState extends State<_PendingList> {
  String _type = '';
  List<PartyBill>? _rows;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final type = _type;
    setState(() {
      _rows = null;
      _error = null;
    });
    try {
      final r = await PartyApi.instance.pending(type: type.isEmpty ? null : type);
      if (mounted && type == _type) setState(() => _rows = r);
    } catch (e) {
      if (mounted) setState(() => _error = purchaseError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    int sum(bool customer) =>
        (rows ?? const []).where((b) => (b.partyType == 'CUSTOMER') == customer).fold(0, (t, b) => t + b.pendingPaise);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PChoice<String>(
          options: _types,
          value: _type,
          onChanged: (v) {
            _type = v;
            _load();
          }),
      const SizedBox(height: 10),
      ReportDownloadButtons(
          path: '/admin/parties/pending-bills/export',
          query: {if (_type.isNotEmpty) 'type': _type},
          fileName: 'PENDING_BILLS'),
      const SizedBox(height: 10),
      if (_error != null)
        ErrorRetry(message: _error!, onRetry: _load)
      else if (rows == null)
        const SkeletonRows(rows: 4)
      else if (rows.isEmpty)
        EmptyState(icon: 'info', title: gt('No pending bills'), copy: gt('Every bill is paid.'))
      else ...[
        CardPanel(
          child: Column(children: [
            if (_type != 'SUPPLIER') PKv('Customers have to pay', pRs(sum(true)), color: AppColors.red),
            if (_type != 'CUSTOMER') PKv('You have to pay suppliers', pRs(sum(false)), color: AppColors.navy),
          ]),
        ),
        const SizedBox(height: 10),
        for (final b in rows)
          _card(
            onTap: () => openParty(b.partyType, b.partyId),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(b.partyName, style: pHead),
                  Text(
                      [
                        gt(b.partyType == 'CUSTOMER' ? 'Customer' : 'Supplier'),
                        if (b.billNo.isNotEmpty) b.billNo,
                        pDate(b.date),
                        if (b.dueDate != null) '${gt('pay by')} ${pDate(b.dueDate)}',
                      ].join(' · '),
                      style: pSub),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(pRs(b.pendingPaise),
                    style: pHead.copyWith(color: b.partyType == 'CUSTOMER' ? AppColors.red : AppColors.navy)),
                Text('${gt('of')} ${pRs(b.totalPaise)}', style: pSub),
              ]),
            ]),
          ),
      ],
    ]);
  }
}

class _DailyReport extends StatefulWidget {
  const _DailyReport({super.key});
  @override
  State<_DailyReport> createState() => _DailyReportState();
}

class _DailyReportState extends State<_DailyReport> {
  String _from = todayYmd(), _to = todayYmd();
  PartyDaily? _d;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_from.compareTo(_to) > 0) return setState(() => _error = gt('To must not be before From'));
    setState(() {
      _d = null;
      _error = null;
    });
    final f = _from, t = _to;
    try {
      final d = await PartyApi.instance.daily(f, t);
      if (mounted && f == _from && t == _to) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _error = purchaseError(e));
    }
  }

  String _source(PartyMovement m) => switch (m.source) {
        'VOUCHER' => m.cancelled ? gt('Voucher (cancelled)') : gt('Voucher'),
        'UDHAR' => gt('Udhar repayment'),
        'PURCHASE' => gt('Paid on a purchase bill'),
        'SUPPLIER_REFUND' => gt('Refund received'),
        _ => m.source,
      };

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FieldRow(children: [
        TypedDateField(
            label: gt('From'),
            value: _from,
            last: DateTime.now(),
            onChanged: (v) {
              if (v == null) return;
              _from = v;
              _load();
            }),
        TypedDateField(
            label: gt('To'),
            value: _to,
            last: DateTime.now(),
            onChanged: (v) {
              if (v == null) return;
              _to = v;
              _load();
            }),
      ]),
      const PHint('Money received from and paid to customers and suppliers. Bills paid at the till are in the day book.'),
      const SizedBox(height: 10),
      ReportDownloadButtons(
          path: '/admin/parties/daily/export', query: {'from': _from, 'to': _to}, fileName: 'RECEIVED_AND_PAID_$_from'),
      const SizedBox(height: 10),
      if (_error != null)
        ErrorRetry(message: _error!, onRetry: _load)
      else if (d == null)
        const SkeletonRows(rows: 4)
      else ...[
        CardPanel(
          child: Column(children: [
            PKv('Total received', pRs(d.receivedPaise), bold: true, color: AppColors.green),
            PKv('Total paid', pRs(d.paidPaise), bold: true, color: AppColors.red),
            for (final m in d.byMode)
              PKv(modeLabel(m.mode), '${gt('in')} ${pRs(m.receivedPaise)} · ${gt('out')} ${pRs(m.paidPaise)}'),
          ]),
        ),
        const SizedBox(height: 10),
        if (d.rows.isEmpty)
          EmptyState(icon: 'info', title: gt('No entries'), copy: gt('Nothing was received or paid in this period.')),
        if (d.cut) PNote(gt('Too many entries to show: choose a shorter period.'), error: true),
        for (final m in d.rows)
          _card(
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.partyName, style: pHead),
                  Text(
                      [pDate(m.at), _source(m), if (m.refNo.isNotEmpty) m.refNo, modeLabel(m.mode), if (m.byName.isNotEmpty) m.byName]
                          .join(' · '),
                      style: pSub),
                ]),
              ),
              Text('${m.direction == 'IN' ? '+' : '-'} ${pRs(m.amountPaise)}',
                  style: pHead.copyWith(color: m.direction == 'IN' ? AppColors.green : AppColors.red)),
            ]),
          ),
      ],
    ]);
  }
}

// ---------------------------------------------------------------------------
// One party: balance, actions, pending bills, day-wise ledger
// ---------------------------------------------------------------------------

class _PartyScreen extends StatefulWidget {
  const _PartyScreen({super.key, required this.type, required this.id});
  final String type, id;
  @override
  State<_PartyScreen> createState() => _PartyScreenState();
}

class _PartyScreenState extends State<_PartyScreen> {
  PartyLedger? _l;
  List<PartyBill> _bills = const [];
  String? _error;
  late String _from = ymd(istNow().subtract(const Duration(days: 365)));
  String _to = todayYmd();
  bool _paymentsOnly = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await Future.wait<Object>([
        PartyApi.instance.ledger(widget.type, widget.id, from: _from, to: _to),
        PartyApi.instance.pending(type: widget.type, id: widget.id),
      ]);
      if (!mounted) return;
      setState(() {
        _l = r[0] as PartyLedger;
        _bills = r[1] as List<PartyBill>;
      });
    } catch (e) {
      if (mounted) setState(() => _error = purchaseError(e));
    }
  }

  Future<void> _voucher(bool received) async {
    final v = await showVoucherForm(context, received: received, party: _l!.party);
    if (v == null || !mounted) return;
    showToast(gt('Saved'));
    _load();
    if (await showVoucher(context, v) == true && mounted) _load();
  }

  Future<void> _open(PartyLedgerRow r) async {
    switch (r.kind) {
      case 'RECEIVED' || 'PAID_OUT' || 'REVERSAL':
        try {
          final v = await PartyApi.instance.voucher(r.refId);
          if (mounted && await showVoucher(context, v) == true) _load();
        } catch (e) {
          showToast(purchaseError(e), 'error');
        }
      case 'PURCHASE' || 'BILL_PAYMENT' || 'PURCHASE_RETURN':
        go('/admin/purchases?id=${r.refId}');
    }
  }

  static String kind(String k) => switch (k) {
        'BILL' => gt('Sales bill'),
        'RETURN' => gt('Sales return'),
        'PURCHASE' => gt('Purchase bill'),
        'BILL_PAYMENT' => gt('Paid on a purchase bill'),
        'PURCHASE_RETURN' => gt('Purchase return'),
        'SUPPLIER_REFUND' => gt('Refund received'),
        'RECEIVED' => gt('Money received'),
        'PAID_OUT' => gt('Money paid'),
        'REVERSAL' => gt('Cancelled entry'),
        'PAYMENT' || 'REPAYMENT' => gt('Udhar repayment'),
        'OPENING' => gt('Opening balance'),
        'ADJUST' => gt('Correction'),
        _ => k,
      };

  Widget _amount(String label, int paise, Color color) => SizedBox(
        width: 92,
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(paise == 0 ? '-' : pRs(paise), style: pBody.copyWith(color: paise == 0 ? AppColors.ink3 : color)),
          Text(label, style: pSub.copyWith(fontSize: 10)),
        ]),
      );

  /// What was received and paid on one line: of a bill only the part paid on
  /// the spot, of a return only what was paid back (as in the download).
  static (int, int) _money(PartyLedgerRow r) => switch (r.kind) {
        'BILL' => (r.creditPaise, 0),
        'RETURN' => (0, r.debitPaise),
        'RECEIVED' ||
        'PAID_OUT' ||
        'REVERSAL' ||
        'BILL_PAYMENT' ||
        'SUPPLIER_REFUND' ||
        'PAYMENT' ||
        'REPAYMENT' =>
          (r.creditPaise, r.debitPaise),
        _ => (0, 0),
      };

  Widget _payments(PartyLedger l) {
    var got = 0, gave = 0;
    final kids = <Widget>[];
    for (final r in l.rows) {
      final (a, b) = _money(r);
      if (a == 0 && b == 0) continue;
      got += a;
      gave += b;
      final open = const ['RECEIVED', 'PAID_OUT', 'REVERSAL', 'BILL_PAYMENT'].contains(r.kind);
      kids.add(InkWell(
        onTap: open ? () => _open(r) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                    switch (r.kind) {
                      'BILL' => gt('Paid with the bill'),
                      'RETURN' => gt('Paid back for a return'),
                      _ => kind(r.kind),
                    },
                    style: pHead.copyWith(color: open ? AppColors.navy : AppColors.ink)),
                Text(
                    [
                      pDate(r.date),
                      if (r.refNo.isNotEmpty) r.refNo,
                      if (r.mode.isNotEmpty) r.mode.split(' + ').map(payLabel).join(' + '),
                      if (r.note.isNotEmpty) r.note,
                    ].join(' · '),
                    style: pSub),
              ]),
            ),
            _amount(gt('Received'), a, AppColors.green),
            _amount(gt('Paid'), b, AppColors.red),
          ]),
        ),
      ));
    }
    if (kids.isEmpty) kids.add(Text(gt('Nothing was received or paid in this period.'), style: pSub));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ...kids,
      const Divider(height: 16, color: AppColors.line),
      PKv('Total received', pRs(got), bold: true, color: AppColors.green),
      PKv('Total paid', pRs(gave), bold: true, color: AppColors.red),
      if (l.cut) PNote(gt('Too many entries to show: choose a shorter period.'), error: true),
    ]);
  }

  Widget _ledger(PartyLedger l) {
    final kids = <Widget>[
      PKv('Opening balance', balanceText(l.openingPaise)),
      const Divider(height: 14, color: AppColors.line),
    ];
    String? day;
    for (var i = 0; i < l.rows.length; i++) {
      final r = l.rows[i];
      if (r.date != day) {
        day = r.date;
        // the last line of the day carries the day's closing balance
        final last = l.rows.lastWhere((x) => x.date == r.date);
        kids.add(Container(
          margin: const EdgeInsets.only(top: 8, bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8)),
          child: Row(children: [
            Expanded(child: Text(pDate(r.date), style: pHead)),
            Text('${gt('Day balance')}: ${balanceText(last.balancePaise)}',
                style: pBody.copyWith(color: standingColor(last.balancePaise))),
          ]),
        ));
      }
      final open = const ['RECEIVED', 'PAID_OUT', 'REVERSAL', 'PURCHASE', 'BILL_PAYMENT', 'PURCHASE_RETURN'].contains(r.kind);
      kids.add(InkWell(
        onTap: open ? () => _open(r) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(kind(r.kind), style: pHead.copyWith(color: open ? AppColors.navy : AppColors.ink)),
                Text(
                    [
                      if (r.refNo.isNotEmpty) r.refNo,
                      if (r.mode.isNotEmpty) r.mode.split(' + ').map(payLabel).join(' + '),
                      if (r.note.isNotEmpty) r.note,
                    ].join(' · '),
                    style: pSub),
              ]),
            ),
            _amount(gt('Debit'), r.debitPaise, AppColors.red),
            _amount(gt('Credit'), r.creditPaise, AppColors.green),
            _amount(standingLabel(r.balancePaise), r.balancePaise.abs(), standingColor(r.balancePaise)),
          ]),
        ),
      ));
    }
    if (l.rows.isEmpty) kids.add(Text(gt('No entries in this period.'), style: pSub));
    kids.addAll([
      const Divider(height: 16, color: AppColors.line),
      PKv('Total debit', pRs(l.debitPaise)),
      PKv('Total credit', pRs(l.creditPaise)),
      PKv('Closing balance', balanceText(l.closingPaise), bold: true, color: standingColor(l.closingPaise)),
      if (l.cut) PNote(gt('Too many entries to show: choose a shorter period.'), error: true),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: kids);
  }

  @override
  Widget build(BuildContext context) {
    final l = _l;
    final pays = StateScope.of(context).can('PAY_MONEY');
    final admin = StateScope.of(context).can('ACCOUNT_CORRECT');
    final p = l?.party;
    return PurchasePage(
      title: p?.name ?? gt('Account'),
      sub: p == null ? '' : gt(p.customer ? 'Customer account' : 'Supplier account'),
      back: true,
      onRefresh: _load,
      child: _error != null && l == null
          ? ErrorRetry(message: _error!, onRetry: _load)
          : l == null || p == null
              ? const SkeletonRows(rows: 5)
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (_error != null) PNote(_error!, error: true),
                  CardPanel(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(balanceText(p.balancePaise),
                          style: pHead.copyWith(fontSize: 24, color: standingColor(p.balancePaise))),
                      Text(standingHelp(p.balancePaise), style: pSub),
                      const SizedBox(height: 8),
                      PKv('Mobile', p.mobile.isEmpty ? '-' : p.mobile),
                      if (p.address.isNotEmpty) PKv('Address', p.address),
                      if (!p.customer) PKv('GSTIN', p.gstin.isNotEmpty ? p.gstin : p.unregistered ? gt('Unregistered') : '-'),
                      if (p.pendingPaise > 0) PKv('Pending bills', pRs(p.pendingPaise)),
                      if (p.advancePaise > 0) PKv('Advance not used yet', pRs(p.advancePaise), color: AppColors.green),
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        AppButton('Received', size: BtnSize.sm, onTap: () => _voucher(true)),
                        if (pays)
                          AppButton('Payment', size: BtnSize.sm, onTap: () => _voucher(false)),
                        if (p.customer)
                          AppButton('Edit', size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () async {
                            if (await showCustomerEdit(context, p) != null) _load();
                          })
                        else
                          AppButton('Supplier details and bills',
                              size: BtnSize.sm,
                              variant: BtnVariant.secondary,
                              onTap: () => go('/admin/purchases?supplier=${p.id}')),
                        if (admin && !l.rows.any((r) => r.kind == 'OPENING'))
                          AppButton('Enter old balance', size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () async {
                            if (await showBalanceForm(context, p, opening: true) != null) _load();
                          }),
                        if (admin)
                          AppButton('Correct the balance', size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () async {
                            if (await showBalanceForm(context, p, opening: false) != null) _load();
                          }),
                      ]),
                    ]),
                  ),
                  if (_bills.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    CardPanel(
                      title: gt('Pending bills'),
                      child: Column(children: [
                        for (final b in _bills)
                          PKv('${b.billNo.isEmpty ? gt('No invoice no.') : b.billNo} · ${pDate(b.date)}',
                              '${pRs(b.pendingPaise)} ${gt('of')} ${pRs(b.totalPaise)}'),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 12),
                  CardPanel(
                    title: gt('All entries, day by day'),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      FieldRow(children: [
                        TypedDateField(
                            label: gt('From'),
                            value: _from,
                            last: DateTime.now(),
                            onChanged: (v) {
                              if (v == null) return;
                              _from = v;
                              _load();
                            }),
                        TypedDateField(
                            label: gt('To'),
                            value: _to,
                            last: DateTime.now(),
                            onChanged: (v) {
                              if (v == null) return;
                              _to = v;
                              _load();
                            }),
                      ]),
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        AppChip(gt('All entries'),
                            small: true, selected: !_paymentsOnly, onTap: () => setState(() => _paymentsOnly = false)),
                        AppChip(gt('Payments only'),
                            small: true, selected: _paymentsOnly, onTap: () => setState(() => _paymentsOnly = true)),
                      ]),
                      const SizedBox(height: 10),
                      ReportDownloadButtons(
                          path: '/admin/parties/${widget.type}/${widget.id}/ledger/export',
                          query: {'from': _from, 'to': _to, if (_paymentsOnly) 'paymentsOnly': 'true'},
                          fileName: _paymentsOnly ? 'PAYMENTS' : 'STATEMENT'),
                      const SizedBox(height: 10),
                      _paymentsOnly ? _payments(l) : _ledger(l),
                    ]),
                  ),
                ]),
    );
  }
}

/// [modeLabel] plus the ways of settling that are not money.
String payLabel(String m) => switch (m) {
      'ADVANCE' => gt('Advance'),
      'CREDIT' => gt('Udhar'),
      _ => modeLabel(m),
    };
