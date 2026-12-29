import 'package:flutter/material.dart';

import '../../data/api/api_client.dart' show newIdempotencyKey;
import '../../data/api/api_exception.dart';
import '../../data/api/party_api.dart';
import '../../data/api/pos_dto.dart' show PayChannelDto;
import '../../data/printing.dart';
import '../../data/validators.dart';
import '../../provider/state_scope.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/buttons.dart';
import '../../widgets/controls.dart';
import '../../widgets/fields.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';
import 'admin_purchases_common.dart';
import 'admin_purchases_suppliers.dart' show normPhone;
import 'pos_extras.dart' show posReceiptWidth, posTry;
import 'typed_date_field.dart';

/// `Debtor`: the party has to pay the shop. `Creditor`: the shop has to pay.
String standingLabel(int balancePaise) => balancePaise > 0
    ? gt('Debtor')
    : balancePaise < 0
        ? gt('Creditor')
        : gt('Settled');

Color standingColor(int balancePaise) => balancePaise > 0
    ? AppColors.red
    : balancePaise < 0
        ? AppColors.navy
        : AppColors.green;

/// `Rs 200 Debtor`
String balanceText(int balancePaise) => balancePaise == 0
    ? gt('Settled')
    : '${pRs(balancePaise.abs())} ${standingLabel(balancePaise)}';

String standingHelp(int balancePaise) => balancePaise > 0
    ? gt('They have to pay you')
    : balancePaise < 0
        ? gt('You have to pay them')
        : gt('Nothing to pay on either side');

String? _f(Map<String, String> e, List<String> names) => ApiException.fieldError(e, names);

const _sides = <(String, String)>[
  ('DEBTOR', 'Debtor: they have to pay me'),
  ('CREDITOR', 'Creditor: I have to pay them'),
];

// ---------------------------------------------------------------------------
// New account
// ---------------------------------------------------------------------------

/// Opens a customer or supplier account; [type] fixes the kind, null lets the
/// user choose. Returns the new account.
Future<Party?> showPartyForm(BuildContext context, {String? type, String? mobile, String? name}) =>
    showAppSheet<Party>(
      context: context,
      title: type == 'CUSTOMER'
          ? gt('New customer account')
          : type == 'SUPPLIER'
              ? gt('New supplier account')
              : gt('New account'),
      builder: (_) => _PartyForm(type: type, mobile: mobile, name: name),
    );

class _PartyForm extends StatefulWidget {
  const _PartyForm({this.type, this.mobile, this.name});
  final String? type, mobile, name;
  @override
  State<_PartyForm> createState() => _PartyFormState();
}

class _PartyFormState extends State<_PartyForm> {
  late String _type = widget.type ?? 'CUSTOMER';
  late final _name = TextEditingController(text: widget.name ?? '');
  late final _mobile = TextEditingController(text: widget.mobile ?? '');
  final _address = TextEditingController();
  final _gstin = TextEditingController();
  final _opening = TextEditingController();
  bool _unregistered = false;
  String _side = 'DEBTOR';
  String _key = newIdempotencyKey();
  Map<String, String> _err = {};
  bool _busy = false;

  bool get _supplier => _type == 'SUPPLIER';

  @override
  void dispose() {
    for (final c in [_name, _mobile, _address, _gstin, _opening]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final err = <String, String>{};
    void chk(String k, String? m) {
      if (m != null) err[k] = pgt(m);
    }

    chk('name', Validators.text(_name.text, label: 'Name', required: true, max: 120));
    chk('mobile', Validators.mobile(normPhone(_mobile.text), required: true));
    chk('address', Validators.text(_address.text, label: 'Address', max: 300));
    if (_supplier && !_unregistered) chk('gstin', Validators.gstin(_gstin.text, required: true));
    int? opening;
    if (_opening.text.trim().isNotEmpty) {
      opening = rsToPaise(_opening.text);
      if (opening == null) err['openingPaise'] = gt('Enter a valid amount');
    }
    if (err.isNotEmpty) {
      setState(() => _err = err);
      return;
    }
    setState(() {
      _busy = true;
      _err = {};
    });
    try {
      final p = await PartyApi.instance.create(
          _type,
          {
            'name': _name.text.trim(),
            'mobile': normPhone(_mobile.text),
            'address': _address.text.trim(),
            if (_supplier) 'unregistered': _unregistered,
            if (_supplier && !_unregistered) 'gstin': _gstin.text.trim().toUpperCase(),
            if ((opening ?? 0) > 0) 'openingPaise': opening,
            if ((opening ?? 0) > 0) 'openingSide': _side,
          },
          _key);
      if (mounted) Navigator.of(context).pop(p);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'IDEMPOTENCY_KEY_REUSED') _key = newIdempotencyKey();
      setState(() {
        _err = {...e.fields, '_': e.messageWithRef};
        _busy = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = {'_': purchaseError(e)};
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final admin = StateScope.of(context).can('ACCOUNT_CORRECT');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.type == null) ...[
        PChoice<String>(
          options: const [('CUSTOMER', 'Customer'), ('SUPPLIER', 'Supplier')],
          value: _type,
          onChanged: (v) => setState(() {
            _type = v;
            _err = {};
          }),
        ),
        const SizedBox(height: 10),
      ],
      AppField(label: 'Name', controller: _name, maxLength: 120, error: _f(_err, ['name'])),
      const SizedBox(height: 10),
      AppField(
          label: 'Mobile number',
          controller: _mobile,
          keyboardType: TextInputType.phone,
          maxLength: 14,
          error: _f(_err, ['mobile', 'phone'])),
      if (_supplier) ...[
        const SizedBox(height: 10),
        if (!_unregistered) AppField(
            label: 'GSTIN',
            controller: _gstin,
            uppercase: true,
            maxLength: 15,
            placeholder: '24ABCDE1234F1Z5',
            error: _f(_err, ['gstin'])),
        const SizedBox(height: 8),
        UnregisteredTick(value: _unregistered, onChanged: (v) => setState(() => _unregistered = v)),
      ],
      const SizedBox(height: 10),
      AppField(label: 'Address (optional)', controller: _address, maxLength: 300, error: _f(_err, ['address'])),
      if (admin) ...[
        const SizedBox(height: 10),
        AppField(
            label: 'Old balance in Rs (optional)',
            controller: _opening,
            numeric: true,
            maxLength: 12,
            error: _f(_err, ['openingPaise', 'openingSide']),
            onChanged: (_) => setState(() {})),
        if (_opening.text.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          PChoice<String>(options: _sides, value: _side, onChanged: (v) => setState(() => _side = v)),
        ],
      ],
      if (_err['_'] != null) PNote(_err['_']!, error: true),
      const SizedBox(height: 14),
      AppButton('Open account', block: true, loading: _busy, onTap: _busy ? null : _save),
      const SizedBox(height: 8),
    ]);
  }
}

/// "Unregistered supplier (no GST number)" switch.
class UnregisteredTick extends StatelessWidget {
  const UnregisteredTick({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => Row(children: [
        AppSwitch(value: value, onChanged: onChanged),
        const SizedBox(width: 10),
        Expanded(child: Text(gt('Unregistered supplier (no GST number)'), style: pBody)),
      ]);
}

/// Changes a customer's name and address.
Future<Party?> showCustomerEdit(BuildContext context, Party p) => showAppSheet<Party>(
      context: context,
      title: gt('Edit customer'),
      builder: (_) => _CustomerEdit(p),
    );

class _CustomerEdit extends StatefulWidget {
  const _CustomerEdit(this.p);
  final Party p;
  @override
  State<_CustomerEdit> createState() => _CustomerEditState();
}

class _CustomerEditState extends State<_CustomerEdit> {
  late final _name = TextEditingController(text: widget.p.name);
  late final _address = TextEditingController(text: widget.p.address);
  String? _err;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final bad = Validators.text(_name.text, label: 'Name', required: true, max: 120);
    if (bad != null) return setState(() => _err = pgt(bad));
    setState(() => _busy = true);
    try {
      final r = await PartyApi.instance.updateCustomer(widget.p.id, _name.text.trim(), _address.text.trim());
      if (mounted) Navigator.of(context).pop(r);
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = purchaseError(e);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PKv('Mobile', widget.p.mobile.isEmpty ? '-' : widget.p.mobile),
        const SizedBox(height: 8),
        AppField(label: 'Name', controller: _name, maxLength: 120),
        const SizedBox(height: 10),
        AppField(label: 'Address (optional)', controller: _address, maxLength: 300),
        if (_err != null) PNote(_err!, error: true),
        const SizedBox(height: 14),
        AppButton('Save changes', block: true, loading: _busy, onTap: _busy ? null : _save),
        const SizedBox(height: 8),
      ]);
}

/// Opening balance ([opening]) or a correction with a reason; admin only.
Future<Party?> showBalanceForm(BuildContext context, Party p, {required bool opening}) => showAppSheet<Party>(
      context: context,
      title: opening ? gt('Enter old balance') : gt('Correct the balance'),
      sub: gt('No money moves: the cash and bank books do not change'),
      builder: (_) => _BalanceForm(p, opening),
    );

class _BalanceForm extends StatefulWidget {
  const _BalanceForm(this.p, this.opening);
  final Party p;
  final bool opening;
  @override
  State<_BalanceForm> createState() => _BalanceFormState();
}

class _BalanceFormState extends State<_BalanceForm> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  final _key = newIdempotencyKey();
  String _side = 'DEBTOR';
  String? _err;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final p = rsToPaise(_amount.text) ?? 0;
    if (p < 1) return setState(() => _err = gt('Enter a valid amount'));
    if (!widget.opening && _reason.text.trim().isEmpty) return setState(() => _err = gt('Write the reason'));
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final r = widget.opening
          ? await PartyApi.instance.opening(widget.p, p, _side)
          : await PartyApi.instance.adjust(widget.p, p, _side, _reason.text.trim(), _key);
      if (mounted) Navigator.of(context).pop(r);
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = purchaseError(e);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PKv('Balance now', balanceText(widget.p.balancePaise), bold: true),
        const SizedBox(height: 10),
        AppField(label: 'Amount (Rs)', controller: _amount, numeric: true, maxLength: 12),
        const SizedBox(height: 10),
        PChoice<String>(options: _sides, value: _side, onChanged: (v) => setState(() => _side = v)),
        if (!widget.opening) ...[
          const SizedBox(height: 10),
          AppField(label: 'Reason', controller: _reason, maxLength: 200),
        ],
        if (_err != null) PNote(_err!, error: true),
        const SizedBox(height: 14),
        AppButton('Save', block: true, loading: _busy, onTap: _busy ? null : _save),
        const SizedBox(height: 8),
      ]);
}

// ---------------------------------------------------------------------------
// Received / Payment
// ---------------------------------------------------------------------------

/// Money received ([received]) from or paid to a party. Without [party] the
/// user searches one first. Returns the saved voucher.
Future<PartyVoucher?> showVoucherForm(BuildContext context, {required bool received, Party? party}) =>
    showAppSheet<PartyVoucher>(
      context: context,
      title: received ? gt('Received (money in)') : gt('Payment (money out)'),
      builder: (_) => _VoucherForm(received: received, party: party),
    );

class _VoucherForm extends StatefulWidget {
  const _VoucherForm({required this.received, this.party});
  final bool received;
  final Party? party;
  @override
  State<_VoucherForm> createState() => _VoucherFormState();
}

class _VoucherFormState extends State<_VoucherForm> {
  late Party? _party = widget.party;
  final _q = TextEditingController();
  final _amount = TextEditingController();
  final _ref = TextEditingController();
  final _note = TextEditingController();
  List<Party> _hits = const [];
  int _gen = 0;
  List<PartyBill> _bills = const [];
  final Set<String> _picked = {};
  List<PayChannelDto> _channels = const [];
  String _mode = 'CASH';
  String? _account;
  String? _date = todayYmd();
  String _key = newIdempotencyKey();
  Map<String, String> _err = {};
  bool _busy = false;

  /// Bills can be chosen when a customer pays or a supplier is paid.
  bool get _hasBills => _party != null && widget.received == _party!.customer;

  /// Customer money at the counter goes to the till's accounts.
  bool get _counter => widget.received && _party?.customer == true && const ['CASH', 'UPI', 'CARD'].contains(_mode);

  @override
  void initState() {
    super.initState();
    posTry((api) => api.paymentChannels()).then((r) {
      if (mounted && r.$1 != null) setState(() => _channels = r.$1!);
    });
    if (_party != null) _loadBills();
  }

  @override
  void dispose() {
    for (final c in [_q, _amount, _ref, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _search(String q) async {
    final gen = ++_gen;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (gen != _gen || !mounted) return;
    if (q.trim().isEmpty) return setState(() => _hits = const []);
    try {
      final r = await PartyApi.instance.list(q: q, size: 8);
      if (mounted && gen == _gen) setState(() => _hits = r.items);
    } catch (e) {
      if (mounted) setState(() => _err = {'_': purchaseError(e)});
    }
  }

  Future<void> _choose(Party p) async {
    setState(() {
      _party = p;
      _hits = const [];
      _picked.clear();
      _bills = const [];
      _account = null;
    });
    _loadBills();
  }

  Future<void> _loadBills() async {
    final p = _party!;
    if (!_hasBills) return;
    try {
      final b = await PartyApi.instance.pending(type: p.type, id: p.id);
      if (mounted && _party?.id == p.id) setState(() => _bills = b);
    } catch (e) {
      if (mounted) setState(() => _err = {'_': purchaseError(e)});
    }
  }

  int get _pickedPaise =>
      _bills.where((b) => _picked.contains(b.billId)).fold(0, (t, b) => t + b.pendingPaise);

  void _toggle(PartyBill b) {
    final before = _pickedPaise;
    setState(() => _picked.contains(b.billId) ? _picked.remove(b.billId) : _picked.add(b.billId));
    // the amount follows the ticked bills until the user types another one
    if (_amount.text.trim().isEmpty || rsToPaise(_amount.text) == before) {
      _amount.text = _pickedPaise == 0 ? '' : paiseToText(_pickedPaise);
    }
  }

  List<PayChannelDto> get _choices {
    final seen = <String>{};
    return [
      for (final c in _channels)
        if (c.mode == _mode && (c.moneyAccountId ?? '').isNotEmpty && seen.add(c.moneyAccountId!)) c
    ];
  }

  Future<void> _save({bool sure = false}) async {
    final p = _party;
    final amount = rsToPaise(_amount.text) ?? 0;
    final err = <String, String>{};
    if (p == null) err['partyId'] = gt('Choose a customer or supplier');
    if (amount < 1) err['amountPaise'] = gt('Enter a valid amount');
    if (_date == null || _date!.compareTo(todayYmd()) > 0) err['date'] = gt('Choose a date, not in the future');
    if (!_counter) {
      final a = BankAccountPick.check(_mode, _account);
      if (a != null) err['moneyAccountId'] = a;
    }
    if (err.isNotEmpty) return setState(() => _err = err);
    setState(() {
      _busy = true;
      _err = {};
    });
    final account = _counter
        ? (_choices.any((c) => c.moneyAccountId == _account) ? _account : null)
        : BankAccountPick.accountFor(_mode, _account);
    try {
      final v = await PartyApi.instance.record({
        'partyType': p!.type,
        'partyId': p.id,
        'direction': widget.received ? 'IN' : 'OUT',
        'amountPaise': amount,
        'mode': _mode,
        if (account != null) 'moneyAccountId': account,
        if (_ref.text.trim().isNotEmpty) 'reference': _ref.text.trim(),
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
        'date': _date,
        // oldest bill first, whatever the order they were ticked in
        'bills': [for (final b in _bills) if (_picked.contains(b.billId)) {'billId': b.billId}],
        if (sure) 'confirmExcess': true,
      }, _key);
      if (mounted) Navigator.of(context).pop(v);
    } on ApiException catch (e) {
      if (!mounted) return;
      _key = newIdempotencyKey(); // nothing was saved: the next try is a new request
      if (e.code == 'EXCEEDS_BALANCE') {
        setState(() => _busy = false);
        await _askExcess(e, p!, amount);
        return;
      }
      setState(() {
        _err = {...e.fields, '_': e.messageWithRef};
        _busy = false;
      });
    } catch (e) {
      // outcome unknown: the same key stays, so trying again cannot save twice
      if (mounted) {
        setState(() {
          _err = {'_': purchaseError(e)};
          _busy = false;
        });
      }
    }
  }

  Future<void> _askExcess(ApiException e, Party p, int amount) async {
    final d = e.payload is Map ? (e.payload as Map)['details'] : null;
    final more = d is Map && d['excessPaise'] is num ? (d['excessPaise'] as num).toInt() : amount;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(gt('More than the balance')),
        content: Text('${pf('You are paying {0} more than the balance. Continue?', [pRs(more)])}\n\n'
            '${pf('{0} will then be a Debtor.', [p.name])}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(gt('No'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(gt('Yes, continue'))),
        ],
      ),
    );
    if (ok == true && mounted) await _save(sure: true);
  }

  Widget _partyBox() {
    final p = _party;
    if (p == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppField(
            label: 'Customer or supplier',
            controller: _q,
            autofocus: true,
            placeholder: 'Type a name or mobile number',
            error: _f(_err, ['partyId']),
            onChanged: _search),
        for (final h in _hits)
          InkWell(
            onTap: () => _choose(h),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(h.name, style: pHead),
                    Text('${gt(h.customer ? 'Customer' : 'Supplier')} · ${h.mobile}', style: pSub),
                  ]),
                ),
                Text(balanceText(h.balancePaise), style: pBody.copyWith(color: standingColor(h.balancePaise))),
              ]),
            ),
          ),
        const SizedBox(height: 6),
        AppButton('New account', size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () async {
          final n = await showPartyForm(context);
          if (n != null && mounted) _choose(n);
        }),
      ]);
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.navyTint, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name, style: pHead),
            Text('${gt(p.customer ? 'Customer' : 'Supplier')} · ${p.mobile}', style: pSub),
            const SizedBox(height: 4),
            Text(balanceText(p.balancePaise), style: pHead.copyWith(color: standingColor(p.balancePaise))),
            Text(standingHelp(p.balancePaise), style: pSub),
          ]),
        ),
        if (widget.party == null)
          AppLink('Change', onTap: () => setState(() {
                _party = null;
                _picked.clear();
                _bills = const [];
              })),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final amount = rsToPaise(_amount.text) ?? 0;
    final extra = amount - _pickedPaise;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _partyBox(),
      if (_party != null) ...[
        if (_hasBills && _bills.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(gt('Pending bills: tick the ones this money is for'), style: pHead),
          for (final b in _bills)
            InkWell(
              onTap: () => _toggle(b),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Checkbox(value: _picked.contains(b.billId), onChanged: (_) => _toggle(b)),
                  Expanded(
                    child: Text('${b.billNo.isEmpty ? gt('No invoice no.') : b.billNo} · ${pDate(b.date)}', style: pBody),
                  ),
                  Text(pRs(b.pendingPaise), style: pHead),
                ]),
              ),
            ),
        ],
        const SizedBox(height: 10),
        FieldRow(children: [
          AppField(
              label: 'Amount (Rs)',
              controller: _amount,
              numeric: true,
              maxLength: 12,
              error: _f(_err, ['amountPaise', 'bills']),
              onChanged: (_) => setState(() {})),
          TypedDateField(
              label: gt('Date'),
              value: _date,
              onChanged: (v) => setState(() => _date = v),
              error: _f(_err, ['date']),
              last: DateTime.now()),
        ]),
        if (_hasBills && amount > 0 && _picked.isNotEmpty && extra < 0)
          PNote(gt('Part payment: the oldest ticked bill is paid first.')),
        if (_hasBills && amount > 0 && extra > 0)
          PNote(pf('{0} is not on any bill and stays on the account as advance.', [pRs(extra)])),
        const SizedBox(height: 12),
        Text(widget.received ? gt('Received by') : gt('Paid by'), style: pHead),
        const SizedBox(height: 6),
        PChoice<String>(
            options: kPayModes,
            value: _mode,
            onChanged: (v) => setState(() {
                  _mode = v;
                  _account = null;
                })),
        if (_f(_err, ['mode']) != null) PNote(_f(_err, ['mode'])!, error: true),
        if (_counter) ...[
          if (_choices.length > 1) ...[
            const SizedBox(height: 10),
            Text(gt('Money goes to'), style: pHead),
            const SizedBox(height: 6),
            PChoice<String>(
                options: [for (final c in _choices) (c.moneyAccountId!, c.name.isEmpty ? c.provider : c.name)],
                value: _account ?? _choices.where((c) => c.isDefault).firstOrNull?.moneyAccountId,
                onChanged: (v) => setState(() => _account = v)),
          ],
          if (_f(_err, ['moneyAccountId']) != null) PNote(_f(_err, ['moneyAccountId'])!, error: true),
        ] else
          BankAccountPick(
              key: ValueKey(_mode),
              mode: _mode,
              value: _account,
              onChanged: (v) => setState(() => _account = v),
              error: _f(_err, ['moneyAccountId'])),
        const SizedBox(height: 10),
        if (_mode != 'CASH') ...[
          AppField(label: refLabelFor(_mode), controller: _ref, maxLength: 80, error: _f(_err, ['reference'])),
          const SizedBox(height: 10),
        ],
        AppField(label: 'Note (optional)', controller: _note, maxLength: 200, error: _f(_err, ['note'])),
      ],
      if (_err['_'] != null) PNote(_err['_']!, error: true),
      const SizedBox(height: 14),
      AppButton(
          widget.received
              ? '${gt('Save receipt')}${amount > 0 ? ' ${pRs(amount)}' : ''}'
              : '${gt('Save payment')}${amount > 0 ? ' ${pRs(amount)}' : ''}',
          block: true,
          loading: _busy,
          disabled: _party == null,
          onTap: _busy || _party == null ? null : () => _save()),
      const SizedBox(height: 8),
    ]);
  }
}

// ---------------------------------------------------------------------------
// One voucher: view, print, cancel
// ---------------------------------------------------------------------------

/// Shows a voucher; true when it was cancelled.
Future<bool?> showVoucher(BuildContext context, PartyVoucher v) => showAppSheet<bool>(
      context: context,
      title: v.reversal
          ? gt('Cancellation voucher')
          : v.received
              ? gt('Receipt voucher')
              : gt('Payment voucher'),
      sub: v.voucherNo,
      builder: (_) => _VoucherView(v),
    );

class _VoucherView extends StatefulWidget {
  const _VoucherView(this.v);
  final PartyVoucher v;
  @override
  State<_VoucherView> createState() => _VoucherViewState();
}

class _VoucherViewState extends State<_VoucherView> {
  bool _busy = false;

  Future<void> _print() async {
    final w = posReceiptWidth();
    setState(() => _busy = true);
    try {
      final t = await PartyApi.instance.voucherText(widget.v.id, w);
      if (!await printReceipt(t, width: w, title: widget.v.voucherNo, auto: true)) {
        showToast(gt('Could not print. Check the printer.'), 'error');
      }
    } catch (e) {
      showToast(purchaseError(e), 'error');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _cancel() async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(gt('Cancel this entry?')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(gt('An opposite entry is made today in the account and in the cash or bank book. The bills it paid are pending again.')),
          const SizedBox(height: 10),
          TextField(controller: reason, maxLength: 200, decoration: InputDecoration(labelText: gt('Reason (required)'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(gt('Keep'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(gt('Cancel entry'))),
        ],
      ),
    );
    final why = reason.text.trim();
    if (ok != true || !mounted) return;
    if (why.isEmpty) return showToast(gt('Write why it is cancelled'), 'error');
    setState(() => _busy = true);
    try {
      await PartyApi.instance.cancel(widget.v.id, why);
      showToast(gt('Entry cancelled'));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      showToast(purchaseError(e), 'error');
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.v;
    final admin = StateScope.of(context).can('ACCOUNT_CORRECT');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PKv(v.received ? 'Received from' : 'Paid to', v.party.name),
      PKv('Date', pDate(v.at)),
      PKv('Amount', pRs(v.amountPaise), bold: true),
      PKv('Paid by', '${modeLabel(v.mode)}${v.accountName.isEmpty ? '' : ' · ${v.accountName}'}'),
      if (v.reference.isNotEmpty) PKv('Reference', v.reference),
      for (final b in v.bills) PKv('${gt('Bill')} ${b.billNo}', pRs(b.amountPaise)),
      if (v.onAccountPaise > 0 && !v.reversal) PKv('On account', pRs(v.onAccountPaise)),
      if (v.note.isNotEmpty) PKv('Note', v.note),
      PKv('Entered by', v.createdBy),
      if (v.cancelled) PNote('${gt('Cancelled')}: ${v.cancelReason} (${v.cancelledBy})', error: true),
      const Divider(height: 18, color: AppColors.line),
      PKv('Balance now', balanceText(v.party.balancePaise), bold: true, color: standingColor(v.party.balancePaise)),
      const SizedBox(height: 14),
      AppButton('Print voucher', block: true, loading: _busy, onTap: _busy ? null : _print),
      if (admin && !v.cancelled && !v.reversal) ...[
        const SizedBox(height: 8),
        AppButton('Cancel this entry', block: true, variant: BtnVariant.secondary, onTap: _busy ? null : _cancel),
      ],
      const SizedBox(height: 8),
    ]);
  }
}
