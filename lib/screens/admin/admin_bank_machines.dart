import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/bank_dto.dart';
import '../../data/bank_store.dart';
import '../../data/validators.dart';
import '../../nav/nav.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/buttons.dart';
import '../../widgets/controls.dart';
import '../../widgets/fields.dart';
import '../../widgets/panels.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';
import '../../data/api/api_service.dart';
import '../../data/api/dto_ops.dart';
import '../../data/api/system_api.dart';
import '../../widgets/version_widgets.dart';
import 'admin_bank_common.dart';
import 'pos_terminal.dart' show posMachineAuto, setPosMachineAuto;

/// Paytm machines master (`73-paytm-terminal.md`, "Machines master").
/// Built to the guide; never run against a real Paytm account.
class BankMachinesTab extends StatefulWidget {
  const BankMachinesTab({super.key});

  @override
  State<BankMachinesTab> createState() => _BankMachinesTabState();
}

class _BankMachinesTabState extends State<BankMachinesTab> {
  BankPage<TerminalView>? _page;
  int _pageNo = 0;
  bool _loading = true;
  String? _error;
  int _gen = 0;
  final Set<String> _busy = {};
  final Map<String, TerminalTestResult> _tests = {};

  @override
  void initState() {
    super.initState();
    BankStore.instance.loadAccounts().then((_) {
      if (mounted) setState(() {});
    });
    _load();
  }

  Future<void> _load({int? page}) async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _error = null;
      if (page != null) _pageNo = page;
    });
    try {
      final r = await BankStore.instance.api.terminals(page: _pageNo, size: 20);
      if (!mounted || gen != _gen) return;
      setState(() {
        _page = r;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _error = bankError(e);
        _loading = false;
      });
    }
  }

  Future<void> _edit([TerminalView? t]) async {
    final saved = await showAppSheet<TerminalView>(
      context: context,
      title: t == null ? 'Add a Paytm machine' : 'Edit machine',
      sub: 'Adding a machine also creates its card-machine account.',
      builder: (_) => _MachineForm(existing: t),
    );
    if (saved != null) {
      showToast(t == null ? 'Machine added' : 'Machine saved', 'success');
      BankStore.instance.loadAccounts(force: true);
      _load();
    }
  }

  Future<void> _deactivate(TerminalView t) async {
    final ok = await bankConfirm(context,
        title: 'Switch off this machine?',
        body: 'The machine and its account are switched off together. You can switch it on again by editing it.',
        confirmLabel: 'Switch off');
    if (!ok) return;
    setState(() => _busy.add(t.id));
    try {
      await BankStore.instance.api.deactivateTerminal(t.id);
      showToast('Machine switched off');
      BankStore.instance.loadAccounts(force: true);
      await _load();
    } catch (e) {
      showToast(bankError(e), 'error');
    }
    if (mounted) setState(() => _busy.remove(t.id));
  }

  Future<void> _activate(TerminalView t) async {
    setState(() => _busy.add(t.id));
    try {
      await BankStore.instance.api.updateTerminal(t.id, {
        'name': t.name,
        'active': true,
        if (t.settlesToAccountId != null) 'settlesToAccountId': t.settlesToAccountId,
      });
      showToast('Machine switched on');
      BankStore.instance.loadAccounts(force: true);
      await _load();
    } catch (e) {
      showToast(bankError(e), 'error');
    }
    if (mounted) setState(() => _busy.remove(t.id));
  }

  Future<void> _test(TerminalView t) async {
    if (_busy.contains(t.id)) return;
    setState(() => _busy.add(t.id));
    try {
      final r = await BankStore.instance.api.testTerminal(t.id);
      if (mounted) setState(() => _tests[t.id] = r);
    } catch (e) {
      showToast(bankError(e), 'error');
    }
    if (mounted) setState(() => _busy.remove(t.id));
  }

  /// MID, merchant key and channel id are behind the master password.
  Future<void> _connect() async {
    try {
      final s = await MasterLock.instance.status();
      if (!mounted) return;
      if (!s.open) {
        final ok = await showDialog<bool>(
            context: context, builder: (_) => const MasterPasswordDialog());
        if (ok != true || !mounted) return;
      }
      final view = await Api.instance.ops.getConfig();
      if (!mounted) return;
      final saved = await showAppSheet<bool>(
        context: context,
        title: gt('Paytm connection'),
        sub: gt('From Paytm, for this shop'),
        builder: (_) => _PaytmForm(view),
      );
      if (saved == true) showToast(gt('Saved. Now press Test on the machine.'), 'success');
    } catch (e) {
      showToast(bankError(e), 'error');
    }
  }

  Widget _step(int n, String title, String copy, Widget? action) => BankCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('$n. ${gt(title)}', style: bankStyle(14, FontWeight.w800, AppColors.ink)),
          const SizedBox(height: 3),
          Text(gt(copy), style: bankStyle(12.5, FontWeight.w600, AppColors.ink2)),
          if (action != null) ...[const SizedBox(height: 10), action],
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = _page;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const BankInfoLine(
            'How it works: the till sends the amount over the internet to Paytm, and Paytm shows it on this machine (card, or a QR with the amount). When the customer has paid, the bill is completed by itself. Being on the same Wi-Fi is not needed, both only need internet.'),
        const SizedBox(height: 8),
        _step(1, 'Add the machine', 'The TID is on the machine and on its slips (8 characters).',
            AppButton('Add machine', icon: 'plus', block: true, onTap: () => _edit())),
        _step(2, 'Connect it to Paytm',
            'Type the MID, and the merchant key and channel id from Paytm. Ask Paytm: "Enable wireless (cloud) ECR billing integration on my MID and TID, and send me the merchant key and channel id."',
            AppButton('Paytm connection', icon: 'lock', block: true, onTap: _connect)),
        _step(3, 'Press Test on the machine below', 'It checks the connection and moves no money.', null),
        Row(children: [
          AppSwitch(
              value: posMachineAuto(),
              onChanged: (v) => setState(() => setPosMachineAuto(v))),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
                gt('Send the amount to the machine as soon as Card or UPI is chosen (this PC). Off: it is sent when Charge is pressed.'),
                style: bankStyle(13, FontWeight.w700, AppColors.ink)),
          ),
        ]),
        const SizedBox(height: 8),
        const BankInfoLine(
            'Not tried with a real Paytm account yet: after the test is OK, take one payment of Rs 1 before using it for customers.'),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: AppLink('Open Paytm settings', onTap: () => go('/admin/system?tab=config')),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: AppLink('Paytm notifications log',
              onTap: () => showAppSheet<void>(
                    context: context,
                    title: gt('Paytm notifications'),
                    sub: gt('What Paytm sent to the shop, newest first'),
                    builder: (_) => const _PaytmLog(),
                  )),
        ),
        const SizedBox(height: 12),
        if (_loading && p == null)
          const SkeletonRows(rows: 2)
        else if (_error != null)
          ErrorRetry(message: _error!, onRetry: _load)
        else if (p != null && p.items.isEmpty)
          EmptyState(
              icon: 'card',
              title: gt('No Paytm machines yet'),
              copy: gt('Add the terminal id printed on the machine.'))
        else if (p != null) ...[
          for (final t in p.items) _card(t),
          BankPager(page: p, onPage: (n) => _load(page: n)),
        ],
      ],
    );
  }

  Widget _card(TerminalView t) {
    final busy = _busy.contains(t.id);
    final test = _tests[t.id];
    final bank = BankStore.instance.byId(t.settlesToAccountId)?.name;
    return BankCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(t.name,
                  style: bankStyle(14.5, FontWeight.w800, AppColors.ink)),
            ),
            bankPill(t.active ? gt('Active') : gt('Off'),
                tone: t.active ? 'good' : 'neutral'),
          ]),
          const SizedBox(height: 3),
          Text('${gt('Terminal id')} ${t.terminalId} · ${t.provider}',
              style: bankStyle(12, FontWeight.w700, AppColors.ink2)),
          if (bank != null)
            Text('${gt('Settles into')}: $bank',
                style: bankStyle(12, FontWeight.w600, AppColors.ink3)),
          if (test != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: test.ok ? AppColors.greenTint : AppColors.redTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('${test.code}: ${test.message}',
                  style: bankStyle(12, FontWeight.w700,
                      test.ok ? AppColors.green : AppColors.red)),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            AppButton('Test',
                size: BtnSize.xs,
                variant: BtnVariant.soft,
                loading: busy,
                onTap: busy ? null : () => _test(t)),
            AppButton('Edit',
                size: BtnSize.xs,
                variant: BtnVariant.secondary,
                onTap: busy ? null : () => _edit(t)),
            if (t.active)
              AppButton('Switch off',
                  size: BtnSize.xs,
                  variant: BtnVariant.secondary,
                  onTap: busy ? null : () => _deactivate(t))
            else
              AppButton('Switch on',
                  size: BtnSize.xs,
                  variant: BtnVariant.secondary,
                  onTap: busy ? null : () => _activate(t)),
          ]),
        ],
      ),
    );
  }
}

/// The Paytm settings the till needs, in one place. Saving switches the
/// connection on when everything is there.
class _PaytmForm extends StatefulWidget {
  const _PaytmForm(this.view);
  final ConfigViewDto view;

  @override
  State<_PaytmForm> createState() => _PaytmFormState();
}

class _PaytmFormState extends State<_PaytmForm> {
  late final Map<String, ConfigItemDto> _now = {
    for (final g in widget.view.groups)
      for (final i in g.items)
        if (i.key.startsWith('paytm.')) i.key: i
  };
  late String _mid = _now['paytm.mid']?.value ?? '';
  late String _channel = _now['paytm.channelId']?.value ?? '';
  late bool _live = _mid.isEmpty || _now['paytm.environment']?.value == 'PRODUCTION';
  String _key = '';
  bool _busy = false;
  Map<String, String> _err = const {};

  bool get _hasKey => _now['paytm.merchantKey']?.isSet ?? false;

  Future<void> _save() async {
    final e = <String, String>{
      if (_mid.trim().isEmpty) 'mid': gt('Type the MID from Paytm'),
      if (_key.trim().isNotEmpty && _key.trim().length != 16)
        'key': gt('The merchant key has exactly 16 characters'),
    };
    setState(() => _err = e);
    if (e.isNotEmpty || _busy) return;
    final complete = _channel.trim().isNotEmpty && (_hasKey || _key.trim().isNotEmpty);
    setState(() => _busy = true);
    try {
      await Api.instance.ops.saveConfig({
        'paytm.mid': _mid.trim(),
        'paytm.channelId': _channel.trim(),
        if (_key.trim().isNotEmpty) 'paytm.merchantKey': _key.trim(),
        'paytm.environment': _live ? 'PRODUCTION' : 'STAGING',
        'paytm.enabled': '$complete',
      });
      if (!mounted) return;
      if (!complete) {
        showToast(gt('Saved. The machine stays off until the merchant key and channel id are typed too.'));
      }
      Navigator.of(context).pop(complete);
    } catch (ex) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(
          ex is ApiException && ex.fields.isNotEmpty ? ex.fields.values.first : bankError(ex), 'error');
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppField(
              label: gt('Merchant id (MID)'),
              value: _mid,
              maxLength: 40,
              error: _err['mid'],
              onChanged: (v) => _mid = v),
          bankGap(10),
          AppField(
              label: gt('Merchant key'),
              value: _key,
              obscure: true,
              maxLength: 64,
              placeholder: _hasKey ? gt('Saved. Leave blank to keep it.') : gt('16 characters'),
              error: _err['key'],
              onChanged: (v) => _key = v),
          bankGap(10),
          AppField(
              label: gt('Channel id'),
              value: _channel,
              maxLength: 40,
              onChanged: (v) => _channel = v),
          bankGap(10),
          Segmented(
            options: [
              SegmentOption('live', gt('Real payments')),
              SegmentOption('test', gt('Paytm test system')),
            ],
            value: _live ? 'live' : 'test',
            onChanged: (v) => setState(() => _live = v == 'live'),
          ),
          bankGap(16),
          AppButton(gt('Save'), block: true, loading: _busy, onTap: _busy ? null : _save),
          const SizedBox(height: 8),
        ],
      );
}

class _MachineForm extends StatefulWidget {
  final TerminalView? existing;
  const _MachineForm({this.existing});

  @override
  State<_MachineForm> createState() => _MachineFormState();
}

class _MachineFormState extends State<_MachineForm> {
  late String _tid = widget.existing?.terminalId ?? '';
  late String _name = widget.existing?.name ?? '';
  late bool _active = widget.existing?.active ?? true;
  late String? _bank = widget.existing?.settlesToAccountId;
  final Map<String, String> _err = {};
  bool _busy = false;

  Future<void> _save() async {
    if (_busy) return;
    final e = <String, String>{};
    if (widget.existing == null) {
      final t = _tid.trim();
      if (t.isEmpty) {
        e['terminalId'] = gt('Enter the terminal id');
      } else if (!RegExp(r'^[A-Za-z0-9]{8}$').hasMatch(t)) {
        e['terminalId'] = gt('The terminal id is exactly 8 letters or digits');
      }
    }
    final n = Validators.text(_name, label: 'Name', required: true, max: 60);
    if (n != null) e['name'] = gt(n);
    if (e.isNotEmpty) {
      setState(() => _err
        ..clear()
        ..addAll(e));
      return;
    }
    setState(() {
      _busy = true;
      _err.clear();
    });
    try {
      final api = BankStore.instance.api;
      final saved = widget.existing == null
          ? await api.createTerminal({
              'terminalId': _tid.trim(),
              'name': _name.trim(),
              'active': _active,
              if (_bank != null) 'settlesToAccountId': _bank,
            })
          : await api.updateTerminal(widget.existing!.id, {
              'name': _name.trim(),
              'active': _active,
              if (_bank != null) 'settlesToAccountId': _bank,
            });
      if (mounted) Navigator.of(context).pop(saved);
    } catch (ex) {
      if (!mounted) return;
      final f = ex is ApiException ? ex.fields : const <String, String>{};
      setState(() {
        _busy = false;
        for (final k in ['terminalId', 'name', 'settlesToAccountId']) {
          final m = ApiException.fieldError(f, [k]);
          if (m != null) _err[k] = m;
        }
        if (ex is ApiException && ex.code == 'DUPLICATE_TERMINAL') {
          _err['terminalId'] = gt('This machine is already added');
        }
      });
      showToast(bankError(ex), 'error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final banks = BankStore.instance.active(const ['BANK']);
    final bankName = BankStore.instance.byId(_bank)?.name ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldRow(
          children: [
            AppField(
                label: 'Terminal id',
                value: _tid,
                maxLength: 20,
                readOnly: widget.existing != null,
                placeholder: 'AB12CD34',
                error: _err['terminalId'],
                onChanged: (v) => _tid = v),
            AppField(
                label: 'Machine name',
                value: _name,
                maxLength: 60,
                placeholder: 'Counter 1',
                error: _err['name'],
                onChanged: (v) => _name = v),
          ],
        ),
        if (widget.existing != null)
          const BankInfoLine('The terminal id cannot change.'),
        bankGap(10),
        SelectField(
          label: 'Settles into (bank)',
          value: bankName,
          placeholder: gt('None'),
          onTap: () async {
            final k = await pickBankOption(context,
                title: 'Settles into',
                selected: _bank ?? '',
                options: [('', gt('None')), for (final b in banks) (b.id, b.name)]);
            if (k != null) setState(() => _bank = k.isEmpty ? null : k);
          },
        ),
        if (_err['settlesToAccountId'] != null)
          BankNote(_err['settlesToAccountId']!, error: true),
        bankGap(10),
        Row(children: [
          AppSwitch(value: _active, onChanged: (v) => setState(() => _active = v)),
          const SizedBox(width: 10),
          Text(gt('Active'), style: bankStyle(13, FontWeight.w700, AppColors.ink)),
        ]),
        bankGap(16),
        AppButton(widget.existing == null ? 'Add machine' : 'Save machine',
            block: true, loading: _busy, onTap: _busy ? null : _save),
        const SizedBox(height: 8),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Paytm notifications log (read only)
// ---------------------------------------------------------------------------

/// `GET /admin/payments/paytm-notifications`: every notification Paytm sent,
/// newest first, with a filter for the ones refused for a bad checksum.
class _PaytmLog extends StatefulWidget {
  const _PaytmLog();

  @override
  State<_PaytmLog> createState() => _PaytmLogState();
}

class _PaytmLogState extends State<_PaytmLog> {
  BankPage<PaytmNotificationRow>? _page;
  int _pageNo = 0;
  bool? _verified; // null = all, false = refused only
  bool _loading = true;
  String? _error;
  int _gen = 0;
  final Set<String> _open = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({int? page}) async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _error = null;
      if (page != null) _pageNo = page;
    });
    try {
      final r = await BankStore.instance.api
          .paytmNotifications(verified: _verified, page: _pageNo, size: 20);
      if (!mounted || gen != _gen) return;
      setState(() {
        _page = r;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _error = bankError(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _page;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            AppChip(gt('All'), small: true, selected: _verified == null, onTap: () {
              _verified = null;
              _load(page: 0);
            }),
            AppChip(gt('Refused (bad checksum)'), small: true, selected: _verified == false, onTap: () {
              _verified = false;
              _load(page: 0);
            }),
          ]),
          const SizedBox(height: 10),
          if (_loading && p == null)
            const SkeletonRows(rows: 3)
          else if (_error != null)
            ErrorRetry(message: _error!, onRetry: _load)
          else if (p != null && p.items.isEmpty)
            EmptyState(
                icon: 'bell',
                title: gt('No notifications'),
                copy: gt('Paytm has not sent anything to the shop yet.'))
          else if (p != null) ...[
            for (final n in p.items) _row(n),
            BankPager(page: p, onPage: (x) => _load(page: x)),
          ],
        ]),
      ),
    );
  }

  Widget _row(PaytmNotificationRow n) {
    final open = _open.contains(n.id);
    return BankCard(
      onTap: n.raw.isEmpty
          ? null
          : () => setState(() => open ? _open.remove(n.id) : _open.add(n.id)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(
                [n.kind, if (n.status.isNotEmpty) n.status].join(' · '),
                style: bankStyle(13.5, FontWeight.w800, AppColors.ink)),
          ),
          if (n.amountPaise != null)
            Text(bankMoney(n.amountPaise!), style: bankStyle(13.5, FontWeight.w800, AppColors.ink)),
        ]),
        const SizedBox(height: 3),
        Text(
            [
              bankWhen(DateTime.tryParse(n.receivedAt)),
              if (n.orderId.isNotEmpty) '${gt('Order')} ${n.orderId}',
              if (n.txnId.isNotEmpty) '${gt('Txn')} ${n.txnId}',
              if (n.applied.isNotEmpty) n.applied,
              if (n.linkedType.isNotEmpty) n.linkedType,
            ].join(' · '),
            style: bankStyle(11.5, FontWeight.w600, AppColors.ink3)),
        if (!n.verified)
          Text(gt('Refused: the checksum did not match'),
              style: bankStyle(11.5, FontWeight.w700, AppColors.red)),
        if (open) ...[
          const SizedBox(height: 6),
          SelectableText(n.raw,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: AppColors.ink2)),
        ],
      ]),
    );
  }
}
