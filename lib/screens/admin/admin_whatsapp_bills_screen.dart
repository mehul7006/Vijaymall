import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/bill_message_api.dart';
import '../../data/ist.dart';
import '../../state/app_state.dart' show money;
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/panels.dart';
import '../../widgets/report_download.dart';
import '../../widgets/toast.dart';
import 'pos_extras.dart' show showPosBillSheet;

/// `#/admin/whatsapp-bills` - counter bills whose WhatsApp message is stuck
/// or failed (`GET /admin/bill-messages`), with Resend for one or many
/// (`POST /admin/bill-messages/resend`). Tap a row for the bill itself.
class AdminWhatsAppBillsScreen extends StatefulWidget {
  const AdminWhatsAppBillsScreen({super.key});

  @override
  State<AdminWhatsAppBillsScreen> createState() => _AdminWhatsAppBillsScreenState();
}

String _rs(int paise) {
  final a = paise.abs();
  return '₹${paise < 0 ? '-' : ''}${money(a ~/ 100)}.${(a % 100).toString().padLeft(2, '0')}';
}

TextStyle _t(double size, FontWeight w, Color c) =>
    TextStyle(fontFamily: AppTheme.uiFont, fontSize: size, fontWeight: w, color: c, height: 1.35);

String _when(String? iso) {
  final t = parseIst(iso);
  if (t == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.day)}-${two(t.month)}-${t.year} ${two(t.hour)}:${two(t.minute)}';
}

class _AdminWhatsAppBillsScreenState extends State<AdminWhatsAppBillsScreen> {
  static const _pageSize = 50;
  static const _filters = [
    ('PROBLEM', 'Problems'),
    ('FAILED', 'Failed'),
    ('PENDING', 'Waiting'),
    ('SENT', 'Sent'),
    ('ALL', 'All'),
  ];

  String _status = 'PROBLEM';
  final List<BillMessage> _items = [];
  final Set<String> _picked = {};
  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _sending = false;
  String? _error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await BillMessageApi.instance.list(status: _status, size: _pageSize);
      if (!mounted || seq != _seq) return;
      setState(() {
        _items
          ..clear()
          ..addAll(p.items);
        _picked.clear();
        _page = 0;
        _hasMore = p.hasMore;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted && seq == _seq) {
        setState(() {
          _error = gt(e.message);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted && seq == _seq) {
        setState(() {
          _error = gt('Could not load the WhatsApp bills.');
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    final seq = _seq;
    setState(() => _loadingMore = true);
    try {
      final p = await BillMessageApi.instance.list(status: _status, page: _page + 1, size: _pageSize);
      if (!mounted || seq != _seq) return;
      setState(() {
        _items.addAll(p.items);
        _page++;
        _hasMore = p.hasMore;
      });
    } on ApiException catch (e) {
      if (mounted) showToast(gt(e.message), 'error');
    } catch (_) {
      if (mounted) showToast(gt('Could not load more.'), 'error');
    }
    if (mounted) setState(() => _loadingMore = false);
  }

  Future<void> _resend(List<String> ids) async {
    if (ids.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      // the server takes 1 to 100 bills per call
      var n = 0;
      for (var i = 0; i < ids.length; i += 100) {
        n += await BillMessageApi.instance
            .resend(ids.sublist(i, i + 100 > ids.length ? ids.length : i + 100));
      }
      if (!mounted) return;
      showToast(
          n == 0
              ? gt('Nothing was queued (already sent or no mobile number).')
              : '$n ${gt(n == 1 ? 'bill queued for WhatsApp' : 'bills queued for WhatsApp')}',
          n == 0 ? 'error' : 'success');
      setState(() => _sending = false);
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      showToast(
          e.code == 'WHATSAPP_OFF'
              ? gt('WhatsApp bills are switched off in settings. Switch them on to resend.')
              : gt(e.message),
          'error');
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      showToast(gt('Could not resend.'), 'error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final allPicked = _items.isNotEmpty && _items.every((m) => _picked.contains(m.saleId));
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            AdminHead(
              title: gt('WhatsApp bills'),
              sub: gt('Bills that could not be sent on WhatsApp'),
              bell: false,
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
                        for (final f in _filters) ...[
                          AppChip(gt(f.$2), small: true, selected: _status == f.$1, onTap: () {
                            if (_status == f.$1) return;
                            _status = f.$1;
                            _load();
                          }),
                          const SizedBox(width: 6),
                        ],
                      ]),
                      if (_status == 'PROBLEM')
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(gt('Failed messages, and waiting ones that already hit an error.'),
                              style: _t(12, FontWeight.w600, AppColors.ink3)),
                        ),
                      const SizedBox(height: 10),
                      ReportDownloadButtons(
                          path: '/admin/bill-messages/export',
                          query: {if (_status.isNotEmpty) 'status': _status},
                          fileName: 'WHATSAPP_BILLS'),
                      const SizedBox(height: 10),
                      if (_items.isNotEmpty && _status != 'SENT')
                        Row(children: [
                          Checkbox(
                            value: allPicked,
                            activeColor: AppColors.red,
                            onChanged: (v) => setState(() {
                              if (v == true) {
                                _picked.addAll(_items.map((m) => m.saleId));
                              } else {
                                _picked.clear();
                              }
                            }),
                          ),
                          Expanded(
                            child: Text(
                                _picked.isEmpty ? gt('Select all') : '${_picked.length} ${gt('selected')}',
                                style: _t(13, FontWeight.w700, AppColors.ink2)),
                          ),
                          AppButton(gt('Resend'),
                              size: BtnSize.sm,
                              loading: _sending,
                              disabled: _picked.isEmpty,
                              onTap: _picked.isEmpty || _sending ? null : () => _resend(_picked.toList())),
                        ]),
                      const SizedBox(height: 6),
                      if (_loading && _items.isEmpty)
                        const SkeletonRows(rows: 5)
                      else if (_error != null)
                        ErrorRetry(message: _error!, onRetry: _load)
                      else if (_items.isEmpty)
                        EmptyState(
                          icon: 'whatsapp',
                          title: _status == 'PROBLEM' ? gt('No problems') : gt('No bills here'),
                          copy: _status == 'PROBLEM'
                              ? gt('Every WhatsApp bill went out or is on its way.')
                              : gt('Nothing matches this filter.'),
                        )
                      else ...[
                        for (final m in _items) _row(m),
                        if (_hasMore)
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: AppButton(gt('Load more'),
                                variant: BtnVariant.secondary,
                                block: true,
                                loading: _loadingMore,
                                onTap: _loadingMore ? null : _loadMore),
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

  Widget _row(BillMessage m) {
    final (bg, fg, label) = switch (m.status) {
      'SENT' => (AppColors.greenTint, AppColors.green, gt('Sent')),
      'FAILED' => (AppColors.redTint, AppColors.red, gt('Failed')),
      _ => (AppColors.goldTint, AppColors.goldInk, gt('Waiting')),
    };
    final when = m.status == 'SENT' && m.sentAt != null ? m.sentAt : m.createdAt;
    final canResend = m.status != 'SENT';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: m.saleId.isEmpty
            ? null
            : () async {
                await showPosBillSheet(context,
                    saleId: m.saleId, invoiceNo: m.invoiceNo, mobile: m.mobile);
                if (mounted) _load();
              },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (canResend && _status != 'SENT')
              Checkbox(
                value: _picked.contains(m.saleId),
                activeColor: AppColors.red,
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _picked.add(m.saleId);
                  } else {
                    _picked.remove(m.saleId);
                  }
                }),
              )
            else
              const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(m.invoiceNo.isEmpty ? '-' : m.invoiceNo,
                        style: _t(14, FontWeight.w800, AppColors.ink)),
                  ),
                  const SizedBox(width: 8),
                  Pill(label: label, bg: bg, fg: fg),
                ]),
                const SizedBox(height: 2),
                Text(
                  [
                    if (m.mobile.isNotEmpty) m.mobile,
                    _rs(m.totalPaise),
                    '${gt('attempts')}: ${m.attempts}',
                    if (_when(when).isNotEmpty) _when(when),
                    if (m.status == 'PENDING' && _when(m.nextTryAt).isNotEmpty)
                      '${gt('next try')} ${_when(m.nextTryAt)}',
                  ].join(' · '),
                  style: _t(12, FontWeight.w600, AppColors.ink3),
                ),
                if (m.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(m.error!, style: _t(12, FontWeight.w700, AppColors.red)),
                  ),
              ]),
            ),
            if (canResend) ...[
              const SizedBox(width: 8),
              AppButton(gt('Resend'),
                  size: BtnSize.xs,
                  variant: BtnVariant.secondary,
                  onTap: _sending ? null : () => _resend([m.saleId])),
            ],
          ]),
        ),
      ),
    );
  }
}
