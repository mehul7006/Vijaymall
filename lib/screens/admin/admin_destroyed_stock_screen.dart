import 'package:flutter/material.dart';

import '../../data/api/api_client.dart' show newIdempotencyKey;
import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
import '../../data/api/lots_api.dart';
import '../../data/ist.dart';
import '../../nav/nav.dart';
import '../../provider/state_scope.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/fields.dart';
import '../../widgets/panels.dart';
import '../../widgets/report_download.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';
import 'admin_labels_common.dart' show labelText;
import 'admin_purchases_common.dart' show pDate, pRs, pickYmd, ymd, pf;
import 'admin_purchases_detail.dart' show returnSettlementText;
import 'admin_stock_lots_common.dart' show LotUnit;
import 'admin_stock_remove.dart';

/// `#/admin/destroyed-stock` — stock removed without a sale (damaged, expired,
/// stolen, own use, other) in a period (`GET /admin/reports/destroyed`).
class AdminDestroyedStockScreen extends StatefulWidget {
  const AdminDestroyedStockScreen({super.key});

  @override
  State<AdminDestroyedStockScreen> createState() => _AdminDestroyedStockScreenState();
}

class _AdminDestroyedStockScreenState extends State<AdminDestroyedStockScreen> {
  late String _from, _to;
  String _quick = 'month', _reason = '';
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _pick('month');
  }

  void _pick(String q) {
    final n = istNow();
    final t = DateTime(n.year, n.month, n.day);
    _quick = q;
    _to = ymd(q == 'last' ? DateTime(t.year, t.month, 0) : t);
    _from = ymd(switch (q) {
      'today' => t,
      'week' => t.subtract(const Duration(days: 6)),
      'last' => DateTime(t.year, t.month - 1, 1),
      _ => DateTime(t.year, t.month, 1),
    });
    _load();
  }

  Map<String, String> get _query => {'from': _from, 'to': _to, if (_reason.isNotEmpty) 'reason': _reason};

  Future<void> _load() async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = await Api.instance.client.get('/admin/reports/destroyed', query: _query);
      if (!mounted || gen != _gen) return;
      setState(() {
        _data = Map<String, dynamic>.from(raw as Map);
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.message : gt('Could not load');
      });
    }
  }

  Future<void> _date(bool start) async {
    final d = await pickYmd(context, start ? _from : _to);
    if (d == null) return;
    _quick = '';
    if (start) {
      _from = d;
      if (_to.compareTo(d) < 0) _to = d;
    } else {
      _to = d;
      if (_from.compareTo(d) > 0) _from = d;
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final items = [for (final i in (d?['items'] as List? ?? const [])) i as Map];
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
              title: gt('Destroyed stock report'),
              sub: gt('Damaged, expired, stolen or used stock · not a sale'),
              bell: false,
              onBack: () => go('/admin/more')),
          ScreenScroll(
            bottom: 32,
            onRefresh: _load,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              CardPanel(
                title: gt('Show'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final q in const [('today', 'Today'), ('week', 'Last 7 days'), ('month', 'This month'), ('last', 'Last month')])
                      AppChip(gt(q.$2), small: true, selected: _quick == q.$1, onTap: () => _pick(q.$1)),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    AppButton('${gt('From')} ${pDate(_from)}', size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () => _date(true)),
                    AppButton('${gt('To')} ${pDate(_to)}', size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () => _date(false)),
                  ]),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final r in [('', 'All reasons'), ...removalReasons])
                      AppChip(gt(r.$2), small: true, selected: _reason == r.$1, onTap: () {
                        _reason = r.$1;
                        _load();
                      }),
                  ]),
                  const SizedBox(height: 12),
                  ReportDownloadButtons(
                      path: '/admin/reports/destroyed/export', query: _query, fileName: 'DESTROYED_STOCK_${_from}_$_to'),
                  if (StateScope.of(context).mayOpen(removeStockRoute())) ...[
                    const SizedBox(height: 10),
                    AppButton('Remove damaged or expired stock',
                        size: BtnSize.sm, variant: BtnVariant.dangerSoft, onTap: () => go(removeStockRoute())),
                  ],
                ]),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                Text(_error!, style: labelText(13, FontWeight.w700, AppColors.red))
              else if (d != null) ...[
                CardPanel(
                  child: Wrap(spacing: 28, runSpacing: 12, children: [
                    _stat(gt('Entries'), '${d['entries']}'),
                    _stat(gt('Loss at cost'), pRs((d['costPaise'] as num).toInt())),
                    for (final r in (d['reasons'] as List))
                      _stat('${removalReasonLabel('${(r as Map)['reason']}')} (${r['entries']})', pRs((r['costPaise'] as num).toInt())),
                  ]),
                ),
                if (d['truncated'] == true)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(gt('Only the newest 3000 entries are shown. Choose a shorter period to see all.'),
                        style: labelText(12.5, FontWeight.w700, AppColors.red)),
                  ),
                const SizedBox(height: 12),
                CardPanel(
                  child: items.isEmpty
                      ? Text(gt('No stock was removed in these days.'), style: labelText(13.5, FontWeight.w700, AppColors.ink3))
                      : Column(children: [
                          for (var i = 0; i < items.length; i++) ...[if (i > 0) const Divider(height: 18), _row(items[i])],
                        ]),
                ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  /// Asks how many of a removal go back to the supplier and makes the debit note.
  Future<void> _sendToSupplier(Map x, int left, LotUnit unit) async {
    final qty = TextEditingController(text: unit.input.typed(left));
    String? err, key;
    var busy = false;
    await showAppSheet<void>(
      context: context,
      title: gt('Send to supplier'),
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        Future<void> save() async {
          final n = unit.input.parse(qty.text);
          if (n == null || n < 1 || n > left) {
            set(() => err = unit.weight ? pf('At most {0}', [unit.qty(left)]) : '${gt('Enter a number from 1 to')} $left');
            return;
          }
          set(() {
            busy = true;
            err = null;
          });
          try {
            key ??= newIdempotencyKey();
            final note = await LotsApi.instance.sendRemovalToSupplier('${x['id']}', qty: n, key: key!);
            showToast(returnSettlementText(note));
            if (ctx.mounted) Navigator.of(ctx).pop();
            if (mounted) _load();
          } on ApiException catch (e) {
            // the server answered: the next try is a new request
            if (e.statusCode >= 400 && e.statusCode < 500) key = null;
            if (!ctx.mounted) return;
            set(() {
              busy = false;
              err = switch (e.code) {
                'NO_PURCHASE_BILL' => gt('This batch was not entered with a purchase bill, so there is no supplier to return it to.'),
                'RETURN_EXCEEDS_RECEIVED' => gt('The purchase bill has fewer units left to return.'),
                _ => ApiException.fieldError(e.fields, ['qty']) ?? e.messageWithRef,
              };
            });
          } catch (_) {
            if (!ctx.mounted) return;
            set(() {
              busy = false;
              err = gt('The server could not be reached. Try again.');
            });
          }
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${x['name']}', style: labelText(14, FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
              gt('A debit note is made for the supplier. The amount is taken off what you owe; if everything is paid, it is kept for the next bill. The loss goes down. Shop stock does not change.'),
              style: labelText(12.5, FontWeight.w600, AppColors.ink3)),
          const SizedBox(height: 12),
          AppField(
              label: unit.weight ? unit.input.label(gt('Return qty')) : 'How many go back',
              controller: qty,
              numeric: true,
              maxLength: 9,
              error: err,
              onChanged: (_) => key = null),
          const SizedBox(height: 14),
          AppButton('Make debit note', block: true, loading: busy, onTap: busy ? null : save),
        ]);
      }),
    );
    qty.dispose();
  }

  Widget _stat(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: labelText(17, FontWeight.w900)),
        Text(label, style: labelText(11.5, FontWeight.w700, AppColors.ink3)),
      ]);

  Widget _row(Map x) {
    final pack = '${x['packSize'] ?? ''}', batch = '${x['batchNo'] ?? ''}', by = '${x['by'] ?? ''}', note = '${x['comment'] ?? ''}';
    final at = toIst(DateTime.parse('${x['at']}'));
    final h = at.hour % 12 == 0 ? 12 : at.hour % 12;
    final time = '${pDate(ymd(at))}, $h:${at.minute.toString().padLeft(2, '0')} ${at.hour < 12 ? 'AM' : 'PM'}';
    final unit = LotUnit(weight: x['weighedUnit'] != null, unit: '${x['weighedUnit'] ?? ''}');
    final qty = (x['qty'] as num).toInt();
    int n(String k) => (x[k] as num?)?.toInt() ?? 0;
    final sent = n('returnedQty');
    String count(int q) => unit.weight ? unit.qty(q) : '$q';
    final grey = labelText(12, FontWeight.w600, AppColors.ink3);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${x['name']}${pack.isEmpty ? '' : ' · $pack'}', style: labelText(14, FontWeight.w800)),
          Text(
              '${gt('Batch')}: ${batch.isEmpty ? gt('not entered') : batch} · '
              '${gt('Expiry')}: ${x['expiryDate'] == null ? '-' : pDate('${x['expiryDate']}')}',
              style: labelText(12.5, FontWeight.w700)),
          Text('${removalReasonLabel('${x['reason']}')}${note.isEmpty ? '' : ' · $note'}',
              style: labelText(12.5, FontWeight.w700, const Color(0xFFC2410C))),
          Text('$time · ${gt('By')} ${by.isEmpty ? gt('Automatic') : by}', style: grey),
          if (sent > 0)
            Text('${gt('Sent to supplier')}: ${count(sent)} · ${x['supplierNote']}',
                style: labelText(12.5, FontWeight.w800, AppColors.green)),
          if (sent < qty && x['hasBill'] == true && StateScope.of(context).can('PURCHASES')) ...[
            const SizedBox(height: 6),
            AppButton('Send to supplier',
                size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () => _sendToSupplier(x, qty - sent, unit)),
          ],
        ]),
      ),
      const SizedBox(width: 10),
      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text('−${count(qty)}', style: labelText(15, FontWeight.w900, AppColors.red)),
        Text(x['costKnown'] == false ? gt('Cost unknown') : pRs(n('costPaise') - n('returnedCostPaise')), style: labelText(12.5, FontWeight.w700)),
      ]),
    ]);
  }
}
