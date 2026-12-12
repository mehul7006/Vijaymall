import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart';
import '../../data/api/dto_ops.dart';
import '../../data/api/system_api.dart';
import '../../data/ist.dart';
import '../../data/validators.dart';
import '../../nav/nav.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/panels.dart';
import '../../widgets/toast.dart';

/// `#/admin/whatsapp` - which WhatsApp messages customers get (one switch
/// each, and one over all of them), whether the connection works, and the
/// messages of online orders with Resend.
class AdminWhatsAppScreen extends StatefulWidget {
  const AdminWhatsAppScreen({super.key});

  @override
  State<AdminWhatsAppScreen> createState() => _AdminWhatsAppScreenState();
}

TextStyle _t(double size, FontWeight w, Color c) => TextStyle(
    fontFamily: AppTheme.uiFont, fontSize: size, fontWeight: w, color: c, height: 1.35);

class _AdminWhatsAppScreenState extends State<AdminWhatsAppScreen> {
  static const _all = 'whatsapp.enabled';
  static const _filters = [
    ('PROBLEM', 'Problems'),
    ('PENDING', 'Waiting'),
    ('SENT', 'Sent'),
    ('ALL', 'All'),
  ];

  List<ConfigItemDto>? _switches;
  List<String> _issues = const [];
  String? _error;
  bool _saving = false;

  final _mobile = TextEditingController();
  bool _testing = false;
  TestResultDto? _test;

  String _status = 'PROBLEM';
  List<OrderMessage> _messages = const [];
  int _page = 0;
  bool _more = false;
  bool _loadingMessages = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadMessages();
  }

  @override
  void dispose() {
    _mobile.dispose();
    super.dispose();
  }

  void _adopt(ConfigViewDto v) => setState(() {
        _error = null;
        _switches = [
          for (final g in v.groups)
            if (g.group == 'WHATSAPP_NOTIFY') ...g.items
        ];
        _issues = [
          for (final i in v.issues)
            if (i.contains('WhatsApp')) i
        ];
      });

  Future<void> _load() async {
    try {
      final v = await Api.instance.ops.getConfig();
      if (mounted) _adopt(v);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = gt(e.message));
    }
  }

  bool _on(String key) =>
      _switches?.any((s) => s.key == key && s.value == 'true') ?? false;

  Future<void> _save(Map<String, String> changes) async {
    if (_saving || changes.isEmpty) return;
    setState(() => _saving = true);
    try {
      final v = await Api.instance.ops.saveConfig(changes);
      if (!mounted) return;
      _adopt(v);
      showToast(gt('Saved'));
    } on ApiException catch (e) {
      showToast(gt(e.message), 'error');
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _runTest({required bool send}) async {
    final m = _mobile.text.trim();
    if (send) {
      final bad = Validators.mobile(m, required: true);
      if (bad != null) {
        showToast(gt(bad), 'error');
        return;
      }
    }
    setState(() {
      _testing = true;
      _test = null;
    });
    try {
      final r = await Api.instance.ops
          .testConfig('whatsapp', args: send ? {'mobile': m} : null);
      if (mounted) setState(() => _test = r);
    } on ApiException catch (e) {
      showToast(gt(e.message), 'error');
    }
    if (mounted) setState(() => _testing = false);
  }

  Future<void> _loadMessages({bool next = false}) async {
    final status = _status;
    if (!next) setState(() => _loadingMessages = true);
    try {
      final r =
          await OrderMessageApi.list(status: status, page: next ? _page + 1 : 0);
      if (!mounted || status != _status) return;
      setState(() {
        _page = next ? _page + 1 : 0;
        _messages = next ? [..._messages, ...r.items] : r.items;
        _more = r.hasMore;
        _loadingMessages = false;
      });
    } on ApiException catch (e) {
      if (!mounted || status != _status) return;
      setState(() => _loadingMessages = false);
      showToast(gt(e.message), 'error');
    }
  }

  Future<void> _resend(List<String> ids) async {
    if (ids.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      var n = 0;
      for (var i = 0; i < ids.length; i += 100) {
        n += await OrderMessageApi.resend(
            ids.sublist(i, i + 100 > ids.length ? ids.length : i + 100));
      }
      showToast('$n ${gt('messages queued for WhatsApp')}');
      if (mounted) await _loadMessages();
    } on ApiException catch (e) {
      showToast(
          e.code == 'WHATSAPP_OFF'
              ? gt('WhatsApp messages are switched off. Switch them on first.')
              : gt(e.message),
          'error');
    }
    if (mounted) setState(() => _sending = false);
  }

  Widget _switch(ConfigItemDto it, {required bool enabled}) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        activeThumbColor: AppColors.green,
        title: Text(gt(it.label),
            style: _t(14, FontWeight.w700, enabled ? AppColors.ink : AppColors.ink3)),
        subtitle:
            Text(gt(it.help), style: _t(11.5, FontWeight.w600, AppColors.ink3)),
        value: it.value == 'true',
        onChanged: _saving ? null : (v) => _save({it.key: '$v'}),
      );

  Widget _switchesCard(List<ConfigItemDto> items) {
    final master = items.where((s) => s.key == _all).toList();
    final single = items.where((s) => s.key != _all).toList();
    final on = _on(_all);
    Map<String, String> setAll(bool v) => {
          for (final s in single)
            if ((s.value == 'true') != v) s.key: '$v'
        };
    return CardPanel(
      title: gt('Messages to customers'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final m in master) _switch(m, enabled: true),
        const Divider(height: 18, color: AppColors.line),
        if (!on)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(gt('Everything is off. The switches below keep their state for later.'),
                style: _t(12, FontWeight.w700, AppColors.red)),
          ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppButton(gt('Turn all on'),
              size: BtnSize.sm,
              variant: BtnVariant.secondary,
              onTap: _saving || setAll(true).isEmpty ? null : () => _save(setAll(true))),
          AppButton(gt('Turn all off'),
              size: BtnSize.sm,
              variant: BtnVariant.secondary,
              onTap:
                  _saving || setAll(false).isEmpty ? null : () => _save(setAll(false))),
        ]),
        for (final s in single) _switch(s, enabled: on),
      ]),
    );
  }

  Widget _connectionCard() => CardPanel(
        title: gt('Connection'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final i in _issues)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(i, style: _t(12.5, FontWeight.w700, AppColors.red)),
            ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            AppButton(gt('Test the connection'),
                size: BtnSize.sm,
                loading: _testing,
                onTap: _testing ? null : () => _runTest(send: false)),
            AppButton(gt('Connection settings'),
                size: BtnSize.sm,
                variant: BtnVariant.secondary,
                onTap: () => go('/admin/system?tab=config')),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _mobile,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: gt('Your mobile number')),
              ),
            ),
            const SizedBox(width: 8),
            AppButton(gt('Send a test message'),
                size: BtnSize.sm,
                variant: BtnVariant.secondary,
                onTap: _testing ? null : () => _runTest(send: true)),
          ]),
          if (_test != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_test!.message,
                  style: _t(13, FontWeight.w700,
                      _test!.ok ? AppColors.green : AppColors.red)),
            ),
        ]),
      );

  String _when(String? iso) {
    final t = parseIst(iso);
    if (t == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.day)}-${two(t.month)}-${t.year} ${two(t.hour)}:${two(t.minute)}';
  }

  Widget _row(OrderMessage m) {
    final (bg, fg, label) = switch (m.status) {
      'SENT' => (AppColors.greenTint, AppColors.green, gt('Sent')),
      'FAILED' => (AppColors.redTint, AppColors.red, gt('Failed')),
      _ => (AppColors.goldTint, AppColors.goldInk, gt('Waiting')),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(m.orderNo, style: _t(14, FontWeight.w800, AppColors.ink)),
                  Pill(label: label, bg: bg, fg: fg),
                ]),
            Text(m.statusText, style: _t(12.5, FontWeight.w600, AppColors.ink2)),
            Text(
                [m.mobile, _when(m.sentAt ?? m.createdAt)]
                    .where((s) => s.isNotEmpty)
                    .join(' · '),
                style: _t(12, FontWeight.w600, AppColors.ink3)),
            if (m.error != null)
              Text(m.error!, style: _t(12, FontWeight.w700, AppColors.red)),
          ]),
        ),
        if (m.status == 'FAILED')
          AppButton(gt('Resend'),
              size: BtnSize.xs,
              variant: BtnVariant.secondary,
              onTap: _sending ? null : () => _resend([m.id])),
      ]),
    );
  }

  Widget _messagesCard() {
    final failed = [
      for (final m in _messages)
        if (m.status == 'FAILED') m.id
    ];
    return CardPanel(
      title: gt('Order messages'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final f in _filters)
            AppChip(gt(f.$2), small: true, selected: _status == f.$1, onTap: () {
              _status = f.$1;
              _messages = const [];
              _loadMessages();
            }),
        ]),
        const SizedBox(height: 8),
        if (failed.length > 1)
          AppButton(gt('Resend all failed'),
              size: BtnSize.sm, loading: _sending, onTap: _sending ? null : () => _resend(failed)),
        if (_loadingMessages)
          const SkeletonRows(rows: 2)
        else if (_messages.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(_status == 'PROBLEM' ? gt('No problems') : gt('Nothing here.'),
                style: _t(13, FontWeight.w600, AppColors.ink3)),
          )
        else
          for (final m in _messages) _row(m),
        if (_more)
          AppButton(gt('Load more'),
              size: BtnSize.sm,
              variant: BtnVariant.secondary,
              onTap: () => _loadMessages(next: true)),
        const SizedBox(height: 8),
        NavRow(
            icon: 'whatsapp',
            title: gt('WhatsApp bills'),
            sub: gt('Messages of counter bills'),
            onTap: () => go('/admin/whatsapp-bills')),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _switches;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
              title: gt('WhatsApp messages'),
              sub: gt('Choose what customers are told on WhatsApp'),
              bell: false),
          ScreenScroll(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: s == null
                    ? _error != null
                        ? ErrorRetry(message: _error!, onRetry: _load)
                        : const SkeletonRows(rows: 6)
                    : Column(children: [
                        _switchesCard(s),
                        const SizedBox(height: 12),
                        _connectionCard(),
                        const SizedBox(height: 12),
                        _messagesCard(),
                      ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
