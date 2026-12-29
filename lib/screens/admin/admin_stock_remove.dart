import 'package:flutter/material.dart';

import '../../data/purchase_store.dart';
import '../../data/stock_text.dart';
import '../../data/api/api_client.dart' show newIdempotencyKey;
import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
import '../../data/api/dto.dart' show AdminProductDto;
import '../../data/api/lots_api.dart';
import '../../data/api/lots_dto.dart';
import '../../nav/nav.dart';
import '../../provider/state_scope.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/buttons.dart';
import '../../widgets/controls.dart';
import '../../widgets/fields.dart';
import '../../widgets/panels.dart';
import '../../widgets/toast.dart';
import 'admin_stock_lots_common.dart';

/// Why stock is removed without a sale: the server's name and the text shown.
const removalReasons = [
  ('DAMAGED', 'Damaged'),
  ('EXPIRED', 'Expired'),
  ('STOLEN', 'Stolen or lost'),
  ('OWN_USE', 'Used in the shop'),
  ('OTHER', 'Other'),
];

String removalReasonLabel(String code) =>
    gt(removalReasons.firstWhere((r) => r.$1 == code, orElse: () => (code, code)).$2);

/// The page that removes stock, with [variantId] and [lotId] already picked.
String removeStockRoute([String? variantId, String? lotId]) =>
    '/admin/stock-ops?tab=remove${variantId == null ? '' : '&variant=$variantId'}${lotId == null ? '' : '&lot=$lotId'}';

/// "Damaged / expired" tab of `#/admin/stock-ops`: product, batch, quantity,
/// reason and comment (`POST /admin/stock/lots/{id}/remove`). Not a sale.
class StockRemoveTab extends StatefulWidget {
  final String? variantId, lotId;
  const StockRemoveTab({super.key, this.variantId, this.lotId});

  @override
  State<StockRemoveTab> createState() => _StockRemoveTabState();
}

class _StockRemoveTabState extends State<StockRemoveTab> {
  final _find = TextEditingController(), _qty = TextEditingController(), _comment = TextEditingController();
  List<AdminProductDto>? _hits;
  String? _variant, _name;
  List<LotRow> _lots = const [];
  LotRow? _lot;
  String _reason = 'DAMAGED';
  bool _loading = false, _busy = false;
  String? _error, _qtyErr, _commentErr, _done, _key;

  @override
  void initState() {
    super.initState();
    if (widget.variantId != null) _open(widget.variantId!, null, lotId: widget.lotId);
  }

  @override
  void dispose() {
    _find.dispose();
    _qty.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _find.text.trim();
    if (q.isEmpty) return;
    try {
      final page = await Api.instance.admin.listProducts(q: q, size: 20);
      if (mounted) setState(() => _hits = page.items);
    } catch (e) {
      if (mounted) showToast(lotsError(e), 'error');
    }
  }

  Future<void> _open(String id, String? name, {String? lotId}) async {
    setState(() {
      _variant = id;
      _name = name;
      _hits = null;
      _lots = const [];
      _lot = null;
      _error = null;
      _loading = true;
      _key = null;
    });
    try {
      await PurchaseStore.instance.ensurePacks([id]);
      if (PurchaseStore.instance.packOf(id) == null) throw StateError('unit unknown');
      final all = <LotRow>[];
      for (var p = 0; p < 10; p++) {
        final page = await LotsApi.instance.lots(id, onlyOpen: true, page: p, size: 50);
        all.addAll(page.items);
        if (page.items.length < 50) break;
      }
      if (!mounted || _variant != id) return;
      setState(() {
        _lots = all;
        _name ??= all.isEmpty ? null : all.first.productName;
        _lot = all.length == 1 ? all.first : all.where((l) => l.id == lotId).firstOrNull;
        if (_lot != null && lExpired(_lot!.expiryDate)) _reason = 'EXPIRED';
        _loading = false;
      });
    } catch (e) {
      if (!mounted || _variant != id) return;
      setState(() {
        _loading = false;
        _error = lotsError(e);
      });
    }
  }

  /// Known before the batches are shown (see [_open]).
  LotUnit get _unit {
    final p = PurchaseStore.instance.packOf(_variant ?? '');
    return p == null ? const LotUnit() : LotUnit(weight: p.weighed, pack: p.packSize.isEmpty ? p.unit : p.packSize, unit: p.unit);
  }

  int? get _n => _unit.input.parse(_qty.text);

  String _cost(LotRow l, int n) => l.costKnown ? lRs((l.unitCost * n).round()) : gt('Cost unknown');

  Future<void> _save(LotUnit unit) async {
    final lot = _lot;
    if (lot == null || _busy) return;
    final n = _n;
    setState(() {
      _error = null;
      _qtyErr = n == null || n < 1
          ? gt('Enter how many to remove')
          : n > lot.qtyRemaining
              ? '${gt('Only this much is left in this batch:')} ${unit.qty(lot.qtyRemaining)}'
              : null;
      _commentErr = _reason == 'OTHER' && _comment.text.trim().isEmpty ? gt('Write the reason') : null;
    });
    if (_qtyErr != null || _commentErr != null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(gt('Remove this stock?')),
        content: Text('${lot.productName}\n'
            '${gt('Batch')}: ${lot.batchNo.isEmpty ? gt('not entered') : lot.batchNo}\n'
            '${gt('Remove')}: ${unit.qty(n!)} (${removalReasonLabel(_reason)})\n'
            '${gt('Left in this batch')}: ${unit.qty(lot.qtyRemaining)} → ${unit.qty(lot.qtyRemaining - n)}\n'
            '${gt('Loss at cost')}: ${_cost(lot, n)}\n\n'
            '${gt('This is not a sale. It cannot be undone.')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(gt('Keep stock'))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(gt('Remove stock'), style: const TextStyle(color: AppColors.red))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      _key ??= newIdempotencyKey();
      await LotsApi.instance.remove(lot.id, qty: n!, reason: _reason, comment: _comment.text, key: _key!);
      _key = null;
      if (!mounted) return;
      final text = '${lot.productName}: ${unit.qty(n)} ${gt('removed')} · ${removalReasonLabel(_reason)} · ${gt('Loss at cost')} ${_cost(lot, n)}';
      showToast(gt('Stock removed'));
      StateScope.of(context, listen: false).loadStockMovements();
      _qty.clear();
      _comment.clear();
      setState(() {
        _done = text;
        _busy = false;
      });
      await _open(_variant!, _name, lotId: lot.id);
    } on ApiException catch (e) {
      // the server answered: the next try is a new request
      if (e.statusCode >= 400 && e.statusCode < 500) _key = null;
      if (!mounted) return;
      setState(() {
        _busy = false;
        _qtyErr = ApiException.fieldError(e.fields, ['qty']);
        _commentErr = ApiException.fieldError(e.fields, ['comment']);
        if (_qtyErr == null && _commentErr == null) _error = e.messageWithRef;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = lotsError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final unit = _unit;
    final lot = _lot;
    final n = _n;
    final report = state.mayOpen('/admin/destroyed-stock');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_done != null) ...[
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.greenTint, borderRadius: BorderRadius.circular(12)),
          child: Text(_done!, style: lHead.copyWith(color: AppColors.green)),
        ),
        const SizedBox(height: 12),
      ],
      CardPanel(
        title: gt('Remove damaged or expired stock'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Hint(gt('For broken, expired, stolen or used goods. Stock goes down and the cost shows as a loss. It is not a sale: no bill, no GST and no change in cash or bank.')),
          const SizedBox(height: 12),
          Text('1. ${gt('Product')}', style: lHead),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: AppField(
                  controller: _find,
                  placeholder: gt('Type a name, press Enter'),
                  textInputAction: TextInputAction.search,
                  onEditingComplete: _search),
            ),
            const SizedBox(width: 8),
            AppButton('Find', onTap: _search),
          ]),
          if (_hits != null) ...[
            const SizedBox(height: 10),
            if (_hits!.isEmpty) Text(gt('No product found'), style: lBody),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in _hits!)
                if (p.id != null)
                  AppChip(
                      '${p.nameEn ?? 'Item'}${(p.packSize ?? '').isEmpty ? '' : ' · ${p.packSize}'} · ${p.stockLabel} ${gt('in stock')}',
                      small: true,
                      selected: false,
                      onTap: () {
                        _find.clear();
                        _done = null;
                        _reason = 'DAMAGED';
                        _open(p.id!, p.nameEn);
                      }),
            ]),
          ],
          if (_variant != null) ...[
            const SizedBox(height: 10),
            Text(_name ?? '', style: lHead.copyWith(fontSize: 16)),
            const SizedBox(height: 14),
            Text('2. ${gt('Batch')}', style: lHead),
            const SizedBox(height: 6),
            if (_loading)
              const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
            else if (_lots.isEmpty && _error == null)
              Text(gt('This product has no stock left.'), style: lBody)
            else
              for (final l in _lots) _lotRow(l, unit),
          ],
          if (lot != null) ...[
            const SizedBox(height: 10),
            Text('3. ${gt('How many and why')}', style: lHead),
            const SizedBox(height: 6),
            AppField(
                label: unit.input.label(gt('Quantity to remove')),
                controller: _qty,
                numeric: true,
                maxLength: 9,
                error: _qtyErr,
                onChanged: (_) => setState(() {
                      _qtyErr = null;
                      _key = null;
                    })),
            if (n != null && n > 0 && n <= lot.qtyRemaining)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    '${gt('Left in this batch')}: ${unit.qty(lot.qtyRemaining)} → ${unit.qty(lot.qtyRemaining - n)} · ${gt('Loss at cost')} ${_cost(lot, n)}',
                    style: lBody),
              ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final r in removalReasons)
                AppChip(gt(r.$2),
                    small: true,
                    selected: _reason == r.$1,
                    onTap: () => setState(() {
                          _reason = r.$1;
                          _commentErr = null;
                          _key = null;
                        })),
            ]),
            const SizedBox(height: 10),
            AppField(
                label: _reason == 'OTHER' ? 'Comment (required)' : 'Comment (optional)',
                controller: _comment,
                maxLength: 200,
                placeholder: gt('For example: 3 packets broken'),
                error: _commentErr,
                onChanged: (_) => _key = null),
          ],
          if (_error != null) LotsNote(_error!, error: true),
          if (lot != null) ...[
            const SizedBox(height: 14),
            AppButton('Remove stock',
                variant: BtnVariant.danger, block: true, loading: _busy, onTap: _busy ? null : () => _save(unit)),
          ],
          if (report) ...[
            const SizedBox(height: 10),
            AppButton('Destroyed stock report',
                variant: BtnVariant.secondary, block: true, onTap: () => go('/admin/destroyed-stock')),
          ],
        ]),
      ),
    ]);
  }

  Widget _lotRow(LotRow l, LotUnit unit) {
    final on = _lot?.id == l.id;
    final expired = lExpired(l.expiryDate);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() {
          _lot = l;
          _qtyErr = null;
          _key = null;
          if (expired && _reason == 'DAMAGED') _reason = 'EXPIRED';
        }),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: on ? AppColors.navyTint : AppColors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? AppColors.navy : AppColors.line, width: on ? 2 : 1),
          ),
          child: Row(children: [
            Icon(on ? Icons.radio_button_checked : Icons.radio_button_off,
                size: 20, color: on ? AppColors.navy : AppColors.ink3),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${gt('Batch')}: ${l.batchNo.isEmpty ? gt('not entered') : l.batchNo}', style: lHead),
                Text(
                    '${gt('Expiry')}: ${l.expiryDate == null ? '-' : lDate(l.expiryDate)}${expired ? ' (${gt('expired')})' : ''} · '
                    '${gt('Received')} ${lDate(l.receivedAt)}',
                    style: lSub.copyWith(color: expired ? AppColors.red : null)),
              ]),
            ),
            const SizedBox(width: 8),
            Text('${unit.qty(l.qtyRemaining)} ${gt('left')}', style: lHead),
          ]),
        ),
      ),
    );
  }
}
