import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../data/models.dart' show Variant;
import '../../data/stock_text.dart';
import '../../data/api/api_exception.dart';
import '../../data/api/label_dto.dart';
import '../../data/api/lots_api.dart';
import '../../data/api/lots_dto.dart';
import '../../data/desktop_bridge.dart';
import '../../data/label_store.dart';
import '../../data/printing.dart';
import '../../data/purchase_file_view.dart';
import '../../data/validators.dart';
import '../../nav/nav.dart';
import 'admin_labels_templates.dart';
import '../../provider/state_scope.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/buttons.dart';
import '../../widgets/sheet.dart';
import 'admin_stock_lots_common.dart' show LotUnit, lDate, lRs;
import '../../widgets/controls.dart';
import '../../widgets/fields.dart';
import '../../widgets/panels.dart';
import '../../widgets/toast.dart';
import 'admin_labels_barcode_format.dart';
import 'admin_labels_common.dart';
import 'label_preview.dart';

/// A pack that can be printed: the backend variant id, its display name and
/// the stock for "one per unit in stock".
class _Pick {
  final String id;
  final String name;
  final String pack;
  final int stock;
  final int pricePaise;
  final Variant v;
  const _Pick(this.id, this.name, this.pack, this.stock, this.pricePaise, this.v);
  LotUnit get lotUnit => LotUnit(weight: v.weighed, unit: v.unit);
  String get full => pack.isEmpty ? name : '$name $pack';
}

/// Print tab: template, packs and copies, sheet start cell, optional dates and
/// batch, output mode, then the result (PDF in a new tab, printer commands to
/// copy, JSON preview).
class LabelPrintTab extends StatefulWidget {
  /// Variant (backend id) to start with, from the inventory shortcut.
  final String? variantId;
  const LabelPrintTab({super.key, this.variantId});

  @override
  State<LabelPrintTab> createState() => _LabelPrintTabState();
}

class _LabelPrintTabState extends State<LabelPrintTab> {
  final _store = LabelStore.instance;
  final List<LabelPrintItem> _items = [];
  final Map<String, String> _copyText = {};
  final Map<String, String> _marks = {}; // variantId -> VEG / NON_VEG
  String? _templateId;
  String _mode = 'PDF';
  String _search = '';
  int _start = 1;
  DateTime? _packedOn;
  DateTime? _bestBefore;
  String _batch = '';
  bool _busy = false;
  bool _tried = false;
  String? _banner;
  Map<String, String> _fe = {};
  LabelPrintResult? _result;
  bool _seeded = false;

  @override
  void initState() {
    super.initState();
    _mode = _store.lastMode ?? _direct;
    // a roll printed through a PDF comes out sideways and over two stickers in
    // the Windows program; outside it there is no exact-size printing
    if (desktopAvailable && _mode == 'PDF') _mode = 'WINDOWS';
    if (!desktopAvailable && _mode == 'WINDOWS') _mode = 'PDF';
    _store.addListener(_changed);
    _store.load().then((_) => _pickDefaultTemplate());
  }

  @override
  void dispose() {
    _store.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _pickDefaultTemplate() {
    if (!mounted || _store.templates.isEmpty) return;
    final last = _store.byId(_templateId ?? _store.lastTemplateId);
    _templateId = (last ?? _store.byId(LabelStore.roll3420) ?? _store.templates.first).id;
    _fixMode();
    setState(() {});
  }

  LabelTemplate? get _tpl => _store.byId(_templateId);

  /// Rolls go straight to the label printer inside the Windows program.
  static String get _direct => desktopAvailable ? 'WINDOWS' : 'PDF';

  bool get _commands => _mode == 'TSPL' || _mode == 'ZPL' || _mode == 'ESCPOS';

  void _choose(LabelTemplate t) => setState(() {
        final wasSheet = _tpl?.isSheet ?? false;
        _templateId = t.id;
        _store.lastTemplateId = t.id;
        _start = 1;
        _result = null;
        // back from an A4 sheet (always PDF) to a roll
        if (wasSheet && !t.isSheet) {
          _mode = _store.lastMode ?? _direct;
          if (!desktopAvailable && _mode == 'WINDOWS') _mode = 'PDF';
        }
        _fixMode();
      });

  void _fixMode() {
    final t = _tpl;
    if (t != null && t.isMultiAcross && _mode == 'ESCPOS') _mode = 'TSPL';
    if (t != null && t.isSheet && _mode != 'PDF' && _mode != 'JSON') {
      _mode = 'PDF';
    }
  }

  List<_Pick> _allPicks(BuildContext context) {
    final out = <_Pick>[];
    for (final p in StateScope.read(context).products) {
      for (final v in p.variants) {
        final id = v.backendId;
        if (id == null) continue;
        out.add(_Pick(id, p.name, p.variants.length > 1 ? v.label : v.label,
            v.stock, (v.price * 100).round(), v));
      }
    }
    return out;
  }

  void _seed(BuildContext context) {
    if (_seeded) return;
    final id = widget.variantId;
    if (id == null || id.isEmpty) return;
    for (final p in _allPicks(context)) {
      // right after a page refresh the products are not there yet
      if (p.id == id) {
        _seeded = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _choosePrice(p));
        return;
      }
    }
  }

  /// Adds [p]: when its stock was bought at more than one price (or the price
  /// in Inventory differs), the admin first picks the purchase to print for.
  Future<void> _choosePrice(_Pick p) async {
    if (_choosing) return;
    setState(() => _choosing = true);
    var lots = const <LotRow>[];
    try {
      lots = (await LotsApi.instance.lots(p.id, onlyOpen: true, size: 50)).items;
    } catch (e) {
      if (mounted) {
        setState(() => _choosing = false);
        showToast(labelError(e), 'error');
      }
      return;
    }
    if (!mounted) return;
    setState(() => _choosing = false);
    int priceOf(LotRow l) => l.pricePaise ?? p.pricePaise;
    if (lots.isEmpty) {
      _addItem(p, null, null);
      return;
    }
    if (lots.length == 1 && priceOf(lots.first) == p.pricePaise) {
      _addItem(p, lots.first, priceOf(lots.first));
      return;
    }
    final pick = await showAppSheet<(LotRow?,)>(
      context: context,
      title: p.full,
      sub: gt('Choose the price to print. Scanning that barcode bills this price.'),
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
        children: [
          for (final l in lots)
            _priceRow(ctx, p, l,
                added: _items.any((i) => i.key == '${p.id}|${l.id}'), price: priceOf(l)),
          if (lots.every((l) => priceOf(l) != p.pricePaise))
            _priceRow(ctx, p, null, added: _items.any((i) => i.key == '${p.id}|'), price: p.pricePaise),
        ],
      ),
    );
    if (pick == null || !mounted) return;
    _addItem(p, pick.$1, pick.$1 == null ? p.pricePaise : priceOf(pick.$1!));
  }

  bool _choosing = false;

  /// One price to choose: selling price, what it was bought for, when, and
  /// how many are left. [lot] null is the price now in Inventory.
  Widget _priceRow(BuildContext ctx, _Pick p, LotRow? lot, {required int price, required bool added}) => InkWell(
        onTap: added ? null : () => Navigator.of(ctx).pop((lot,)),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.line)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${gt('Selling price')} ${lRs(price)}', style: labelText(15, FontWeight.w800)),
                const SizedBox(height: 3),
                Text(
                    lot == null
                        ? gt('The price now in Inventory, with the normal barcode of the item')
                        : [
                            '${gt('Purchase price')} ${lot.costKnown ? p.lotUnit.cost(lot.unitCost) : gt('not known')}',
                            if (lot.mrpPaise != null) 'MRP ${lRs(lot.mrpPaise!)}',
                            if (lot.batchNo.isNotEmpty) '${gt('Batch')} ${lot.batchNo}',
                            '${gt('Received')} ${lDate(lot.receivedAt)}',
                          ].join(' · '),
                    style: labelText(12.5, FontWeight.w600, AppColors.ink2)),
              ]),
            ),
            const SizedBox(width: 8),
            Text(added ? gt('Added') : lot == null ? '' : '${p.v.qtyText(lot.qtyRemaining)} ${gt('in stock')}',
                style: labelText(12, FontWeight.w700, AppColors.ink3)),
          ]),
        ),
      );

  void _addItem(_Pick p, LotRow? lot, int? price) {
    final item = LabelPrintItem(p.id, p.full,
        // grams are no number of labels: no "one per unit" for loose goods
        stock: p.v.weighed ? 0 : lot?.qtyRemaining ?? p.stock,
        lotId: lot?.id,
        priceText: price == null
            ? null
            : [
                '${gt('Selling price')} ${lRs(price)}',
                if (lot != null && lot.costKnown) '${gt('Purchase price')} ${p.lotUnit.cost(lot.unitCost)}',
              ].join(' · '));
    if (_items.any((i) => i.key == item.key)) return;
    setState(() {
      _items.add(item);
      _copyText[item.key] = '1';
      _result = null;
    });
    _loadMark(p.id);
  }

  Future<void> _loadMark(String id) async {
    try {
      final m = await _store.api.marks([id]);
      if (!mounted) return;
      setState(() {
        if (m[id] != null) _marks[id] = m[id]!;
      });
    } catch (_) {
      // the mark stays unknown; printing still works
    }
  }

  Future<void> _setMark(String id, String mark) async {
    final before = _marks[id];
    setState(() {
      if (mark == 'NONE') {
        _marks.remove(id);
      } else {
        _marks[id] = mark;
      }
      _result = null;
    });
    try {
      await _store.api.setMark(id, mark);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (before == null) {
          _marks.remove(id);
        } else {
          _marks[id] = before;
        }
      });
      showToast(gt('Could not save the veg mark'), 'error');
    }
  }

  // ---- validation -----------------------------------------------------------

  int _copiesOf(LabelPrintItem i) {
    if (i.fromStock) return i.stock > 500 ? 500 : i.stock;
    return int.tryParse(_copyText[i.key] ?? '') ?? 0;
  }

  String? _copyError(LabelPrintItem i) {
    if (i.fromStock) {
      return i.stock <= 0 ? gt('Stock is 0, nothing to print') : null;
    }
    return Validators.whole(_copyText[i.key],
        label: 'Copies', required: true, min: 1, max: 500);
  }

  int get _total => _items.fold(0, (s, i) => s + _copiesOf(i));

  String? _datesError() {
    final p = _packedOn, b = _bestBefore;
    if (p != null && b != null && b.isBefore(p)) {
      return gt('Best before cannot be before packed on');
    }
    return null;
  }

  String? _formError() {
    if (_tpl == null) return gt('Pick a template');
    if (_items.isEmpty) return gt('Add at least one product');
    if (_items.length > 200) return gt('At most 200 products per print');
    for (final i in _items) {
      if (_copyError(i) != null) return gt('Fix the copies marked in red');
    }
    if (_total > 2000) {
      return gt('At most 2000 labels per print. Now: ') + '$_total';
    }
    if (_datesError() != null) return _datesError();
    final t = _tpl!;
    if (t.isSheet && (_start < 1 || _start > t.perPage)) {
      return gt('Start cell must be inside the sheet');
    }
    return null;
  }

  // ---- print ------------------------------------------------------------------

  Future<void> _print() async {
    if (_busy) return;
    setState(() {
      _tried = true;
      _banner = null;
      _fe = {};
      _result = null;
    });
    final err = _formError();
    if (err != null) {
      setState(() => _banner = err);
      return;
    }
    final t = _tpl!;
    final f = t.fields;
    final direct = desktopAvailable && (_commands || _mode == 'WINDOWS');
    if (direct && PrinterChoice.label.isEmpty) {
      showToast(gt('Choose the label printer'), 'error');
      go('/admin/printers');
      return;
    }
    _store.lastTemplateId = t.id;
    if (!t.isSheet) _store.lastMode = _mode;
    final body = <String, dynamic>{
      'templateId': t.id,
      'mode': _mode,
      if (t.isSheet) 'startPosition': _start,
      if (_mode == 'TSPL' || _mode == 'ZPL' || _mode == 'WINDOWS') ...{
        'offsetXMm': _store.moveX,
        'offsetYMm': _store.moveY,
      },
      if (_packedOn != null && f.packedOn) 'packedOn': labelDate(_packedOn!),
      if (_bestBefore != null && f.bestBefore)
        'bestBefore': labelDate(_bestBefore!),
      if (_batch.trim().isNotEmpty && f.batchNo) 'batchNo': _batch.trim(),
      'items': [
        for (final i in _items)
          {
            'variantId': i.variantId,
            if (i.lotId != null) 'lotId': i.lotId,
            'copies': i.fromStock ? 'fromStock' : _copiesOf(i),
          }
      ],
    };
    setState(() => _busy = true);
    try {
      final r = await _store.api.print(body);
      if (!mounted) return;
      setState(() {
        _result = r;
        _busy = false;
      });
      if (_mode == 'PDF') _openPdf(r);
      if (direct) await _sendToPrinter(r);
    } on ApiException catch (e) {
      if (!mounted) return;
      var msg = e.messageWithRef;
      final m = e.message;
      if (m.contains('Gujarati')) {
        msg = '$m\n${gt('Use PDF or "Draw in app (JSON)" for Gujarati names.')}';
      }
      setState(() {
        _busy = false;
        _fe = e.fields;
        _banner = e.fields.isEmpty || m.contains('Gujarati') ? msg : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _banner = labelError(e);
      });
    }
  }

  void _openPdf(LabelPrintResult r) {
    if (!openBytesInTab(r.bytes, 'application/pdf')) {
      showToast('Could not open the PDF in a new tab', 'error');
    }
  }

  Future<void> _pickDate(bool packed) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: (packed ? _packedOn : _bestBefore) ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 6),
    );
    if (d == null) return;
    setState(() {
      if (packed) {
        _packedOn = d;
      } else {
        _bestBefore = d;
      }
    });
  }

  // ---- UI ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    _seed(context);
    final t = _tpl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _templateCard(),
        const SizedBox(height: 12),
        _itemsCard(context),
        const SizedBox(height: 12),
        if (StateScope.of(context).adminPagesAllowed) BarcodeFormatCard(onChanged: () => setState(() => _result = null)),
        if (t != null && t.isSheet) ...[
          const SizedBox(height: 12),
          _sheetCard(t),
        ],
        if (t != null &&
            (t.fields.packedOn || t.fields.bestBefore || t.fields.batchNo)) ...[
          const SizedBox(height: 12),
          _extrasCard(t),
        ],
        const SizedBox(height: 12),
        _outputCard(t),
        const SizedBox(height: 14),
        if (_banner != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(_banner!,
                style: labelText(13, FontWeight.w700, AppColors.red)),
          ),
        if (_fe['templateId'] != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(_fe['templateId']!,
                style: labelText(13, FontWeight.w700, AppColors.red)),
          ),
        if (_fe['items'] != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(_fe['items']!,
                style: labelText(13, FontWeight.w700, AppColors.red)),
          ),
        AppButton(
            _total > 0
                ? '${gt('Print')} $_total ${gt('labels')}'
                : 'Print labels',
            block: true,
            loading: _busy,
            onTap: _busy ? null : _print),
        if (_result != null) ...[
          const SizedBox(height: 14),
          _resultCard(_result!),
        ],
      ],
    );
  }

  Widget _templateCard() {
    // the two rolls used in the shop come first, then as the server sorts them
    const first = [LabelStore.roll3420, LabelStore.roll10050];
    final list = [
      for (final id in first)
        if (_store.byId(id) case final t?) t,
      ..._store.templates.where((t) => !first.contains(t.id)),
    ];
    return CardPanel(
      title: gt('Roll / sheet size'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_store.loading && list.isEmpty)
            const SkeletonRows(rows: 2)
          else if (_store.error != null && list.isEmpty)
            Row(children: [
              Expanded(
                  child: Text(_store.error!,
                      style: labelText(13, FontWeight.w700, AppColors.red))),
              AppButton('Try again',
                  size: BtnSize.sm,
                  variant: BtnVariant.secondary,
                  onTap: () => _store.load(force: true).then((_) => _pickDefaultTemplate())),
            ])
          else
            for (final (title, some) in [
              ('Label roll', list.where((t) => !t.isSheet).toList()),
              ('A4 sticker sheet', list.where((t) => t.isSheet).toList()),
            ])
              if (some.isNotEmpty) ...[
                Text(gt(title), style: labelText(12.5, FontWeight.w800, AppColors.ink2)),
                const SizedBox(height: 8),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  for (final t in some)
                    _SizeOption(
                        template: t,
                        selected: t.id == _templateId,
                        onTap: () => _choose(t)),
                ]),
                const SizedBox(height: 14),
              ],
          if (_tpl != null) Hint(_paperHint(_tpl!)),
          if (_tpl != null && StateScope.of(context).can('LABEL_DESIGN')) ...[
            const SizedBox(height: 10),
            Text('${gt('Prints')}: ${_printsText(_tpl!)}', style: labelText(12.5, FontWeight.w600, AppColors.ink2)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              AppButton(gt('Edit what to print'),
                  size: BtnSize.sm,
                  variant: BtnVariant.secondary,
                  onTap: () => go('/admin/labels?tab=templates&edit=${_tpl!.id}&from=print')),
              if (_tpl!.builtIn && _tpl!.customized)
                AppButton(gt('Reset to default'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () async {
                  if (await resetLabelTemplate(context, _tpl!)) await _store.load(force: true);
                }),
            ]),
          ],
        ],
      ),
    );
  }

  /// What the chosen size prints, in words.
  String _printsText(LabelTemplate t) {
    final f = t.fields;
    return [
      if (f.shopName) 'Shop',
      if (f.productName != 'NONE') 'Name',
      if (f.packSize) 'Pack',
      if (f.mrp) 'MRP',
      if (f.price) 'Price',
      if (f.pricePerUnit) 'Per unit',
      if (f.packedOn) 'Packed',
      if (f.bestBefore) 'Best before',
      if (f.batchNo) 'Batch',
      if (f.foodMark) 'Veg mark',
      if (f.repackedBy) 'Repacked by',
      if (f.mobile) 'Mobile',
      if (f.fssai) 'FSSAI',
      if (f.logo) 'Logo',
    ].map(gt).join(' / ');
  }

  /// What the chosen size means for the paper in the printer.
  String _paperHint(LabelTemplate t) {
    String mm(double v) => LabelTemplate.mm(v);
    if (t.isSheet) {
      return gt('Print at 100 percent on A4 paper, no "fit to page".');
    }
    final w = t.widthMm * t.columns + t.gapXMm * (t.columns - 1) + 2 * t.marginLeftMm;
    final size = '${mm(w)} x ${mm(t.heightMm)} mm';
    final left = t.columns > 1 && _total > 0 ? (t.columns - _total % t.columns) % t.columns : 0;
    return [
      if (_commands || _mode == 'WINDOWS')
        '${gt('The printer is set to this size by itself')}: $size.'
      else
        '${gt('In the print window choose the label printer and the paper size')} $size, ${gt('scale 100 percent.')}',
      if (left > 0) '$left ${gt('stickers of the last row stay empty.')}',
    ].join(' ');
  }

  Widget _move(String label, double value, ValueChanged<double> set) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(gt(label), style: labelText(13, FontWeight.w700, AppColors.ink2)),
          IconButton(
              tooltip: '-0.5 mm',
              icon: const Icon(Icons.remove_circle_outline, size: 22),
              onPressed: value <= -10 ? null : () => setState(() => set(value - .5))),
          SizedBox(
              width: 62,
              child: Text('${value > 0 ? '+' : ''}${LabelTemplate.mm(value)} mm',
                  textAlign: TextAlign.center, style: labelText(13, FontWeight.w800))),
          IconButton(
              tooltip: '+0.5 mm',
              icon: const Icon(Icons.add_circle_outline, size: 22),
              onPressed: value >= 10 ? null : () => setState(() => set(value + .5))),
        ],
      );

  Widget _itemsCard(BuildContext context) {
    final q = _search.trim().toLowerCase();
    final picks = q.length < 2
        ? const <_Pick>[]
        : _allPicks(context)
            .where((p) => p.full.toLowerCase().contains(q))
            .take(8)
            .toList();
    return CardPanel(
      title: gt('Products and copies'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppField(
            label: 'Find a product',
            value: _search,
            placeholder: 'Type 2 or more letters',
            onChanged: (v) => setState(() => _search = v),
          ),
          if (q.length >= 2 && picks.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(gt('No matching product'),
                  style: labelText(12.5, FontWeight.w600, AppColors.ink3)),
            ),
          for (final p in picks)
            InkWell(
              onTap: () {
                setState(() => _search = '');
                _choosePrice(p);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(children: [
                  Expanded(
                      child: Text(p.full,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: labelText(13.5, FontWeight.w700))),
                  Text('${p.v.qtyText(p.stock)} ${gt('in stock')}',
                      style: labelText(12, FontWeight.w600, AppColors.ink3)),
                  const SizedBox(width: 8),
                  Text(gt('Add'),
                      style: labelText(13, FontWeight.w800, AppColors.red)),
                ]),
              ),
            ),
          if (_items.isNotEmpty) const SizedBox(height: 10),
          for (var n = 0; n < _items.length; n++) _itemRow(n),
          if (_items.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Hint('Search and add each pack you want labels for (up to 200).'),
            ),
          if (_items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('${gt('Total labels')}: $_total / 2000',
                  style: labelText(12.5, FontWeight.w800,
                      _total > 2000 ? AppColors.red : AppColors.ink2)),
            ),
        ],
      ),
    );
  }

  Widget _itemRow(int n) {
    final i = _items[n];
    final err = _tried ? _copyError(i) : null;
    final serverErr =
        _fe['items[$n].copies'] ?? _fe['items[$n].lotId'] ?? _fe['items[$n].variantId'] ?? _fe['items[$n]'];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
                child: Text(i.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: labelText(13.5, FontWeight.w800))),
            IconButton(
              tooltip: gt('Remove'),
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 18, color: AppColors.ink3),
              onPressed: () => setState(() {
                _items.removeAt(n);
                _copyText.remove(i.key);
                _result = null;
              }),
            ),
          ]),
          if (i.priceText != null)
            Text(i.priceText!, style: labelText(12.5, FontWeight.w700, AppColors.navy)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 110,
                child: AppField(
                  key: ValueKey('copies-${i.key}'),
                  label: 'Copies',
                  value: i.fromStock ? '${_copiesOf(i)}' : (_copyText[i.key] ?? ''),
                  readOnly: i.fromStock,
                  numeric: true,
                  keyboardType: TextInputType.number,
                  maxLength: 3,
                  error: err,
                  onChanged: (v) => setState(() {
                    _copyText[i.key] = v;
                    _result = null;
                  }),
                ),
              ),
              if (i.stock > 0)
                AppChip(
                    '${gt('One per unit in stock')} (${i.stock})',
                    small: true,
                    selected: i.fromStock,
                    onTap: () => setState(() {
                          i.fromStock = !i.fromStock;
                          _result = null;
                        })),
              for (final m in const [('VEG', 'Pure veg'), ('NON_VEG', 'Non veg')])
                AppChip(gt(m.$2),
                    small: true,
                    selected: _marks[i.variantId] == m.$1,
                    onTap: () => _setMark(i.variantId,
                        _marks[i.variantId] == m.$1 ? 'NONE' : m.$1)),
            ],
          ),
          if (i.fromStock && i.stock > 500)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(gt('Stock is above 500: capped at 500 labels'),
                  style: labelText(12, FontWeight.w700, AppColors.goldInk)),
            ),
          if (serverErr != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(serverErr,
                  style: labelText(12, FontWeight.w700, AppColors.red)),
            ),
          // 72 s2 step 4: "Printed before" for this pack (reprints visible).
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: AppLink(gt('Printed before'),
                size: 12,
                onTap: () => go('/admin/labels?tab=history&variant=${i.variantId}')),
          ),
        ],
      ),
    );
  }

  Widget _sheetCard(LabelTemplate t) {
    return CardPanel(
      title: gt('First free cell on the sheet'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Hint('Tap the first unused label cell of a partly used sheet (top left is 1, counted row by row).'),
          const SizedBox(height: 10),
          for (var r = 0; r < t.rows; r++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(children: [
                for (var c = 0; c < t.columns; c++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: _cell(r * t.columns + c + 1),
                    ),
                  ),
              ]),
            ),
          if (_fe['startPosition'] != null)
            Text(_fe['startPosition']!,
                style: labelText(12, FontWeight.w700, AppColors.red)),
          Text('${gt('Starts at cell')} $_start / ${t.perPage}',
              style: labelText(12.5, FontWeight.w800, AppColors.ink2)),
        ],
      ),
    );
  }

  Widget _cell(int n) {
    final used = n < _start;
    final sel = n == _start;
    return GestureDetector(
      onTap: () => setState(() => _start = n),
      child: Container(
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: sel
              ? AppColors.redTint
              : used
                  ? AppColors.line
                  : AppColors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: sel ? AppColors.red : AppColors.line),
        ),
        child: Text('$n',
            style: labelText(11, FontWeight.w800,
                sel ? AppColors.red : AppColors.ink3)),
      ),
    );
  }

  Widget _extrasCard(LabelTemplate t) {
    String d(DateTime? v) => v == null ? gt('Pick a date') : labelDate(v);
    return CardPanel(
      title: gt('Printed on every label'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (t.fields.packedOn || t.fields.bestBefore) ...[
            FieldRow(children: [
              if (t.fields.packedOn)
                SelectField(
                    label: 'Packed on',
                    value: _packedOn == null ? '' : d(_packedOn),
                    placeholder: 'Pick a date',
                    onTap: () => _pickDate(true)),
              if (t.fields.bestBefore)
                SelectField(
                    label: 'Best before',
                    value: _bestBefore == null ? '' : d(_bestBefore),
                    placeholder: 'Pick a date',
                    onTap: () => _pickDate(false)),
              if (!(t.fields.packedOn && t.fields.bestBefore))
                const SizedBox.shrink(),
            ]),
            if (t.fields.bestBefore &&
                (_datesError() != null || _fe['bestBefore'] != null))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_fe['bestBefore'] ?? _datesError()!,
                    style: labelText(12, FontWeight.w700, AppColors.red)),
              ),
            const SizedBox(height: 10),
          ],
          if (t.fields.batchNo)
            AppField(
              label: 'Batch number',
              value: _batch,
              maxLength: 40,
              error: _fe['batchNo'],
              onChanged: (v) => _batch = v,
            ),
        ],
      ),
    );
  }

  Widget _outputCard(LabelTemplate? t) {
    final sheet = t?.isSheet ?? false;
    return CardPanel(
      title: gt('Output'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in labelModes)
              if ((!sheet || m == 'PDF' || m == 'JSON') &&
                  (m != 'WINDOWS' || desktopAvailable) &&
                  !(m == 'ESCPOS' && (t?.isMultiAcross ?? false)))
                AppChip(labelModeName(m), selected: _mode == m, onTap: () {
                  setState(() {
                    _mode = m;
                    _result = null;
                  });
                }),
          ]),
          const SizedBox(height: 8),
          Hint(switch (_mode) {
            'WINDOWS' => 'Prints on the label printer at the exact sticker size (for example 100 x 50 mm), the right way round. Works with every label printer that has a Windows driver.',
            'PDF' => 'PDF opens in a new tab. Print it at 100 percent, no "fit to page".',
            'TSPL' => desktopAvailable
                ? 'Prints straight on the label printer (TSC, TVS, Godex and most others). Nothing comes out, or only text? Try ZPL.'
                : 'TSC and most label printers. Commands are shown below to copy or save.',
            'ZPL' => desktopAvailable
                ? 'Prints straight on the label printer (Zebra and compatible).'
                : 'Zebra and compatible printers. Commands are shown below to copy or save.',
            'ESCPOS' => 'Receipt-width printers (58 or 80 mm). Binary: save the file and send it unchanged.',
            _ => 'A preview of the label drawing, for printers driven by an app.',
          }),
          if (!sheet && desktopAvailable && _mode == 'PDF')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  gt('For a roll choose "Label printer (exact size)". With PDF, Windows uses its own paper size, can turn the label sideways and spread one label over two stickers.'),
                  style: labelText(12.5, FontWeight.w700, AppColors.red)),
            ),
          if (_mode == 'TSPL' || _mode == 'ZPL' || _mode == 'WINDOWS') ...[
            const SizedBox(height: 10),
            Text(gt('Print not in the middle of the sticker? Move it (this PC):'),
                style: labelText(12.5, FontWeight.w700, AppColors.ink2)),
            Wrap(spacing: 18, children: [
              _move('Right / left', _store.moveX, (v) => _store.moveX = v),
              _move('Down / up', _store.moveY, (v) => _store.moveY = v),
            ]),
          ],
          if (t != null && t.isMultiAcross)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Hint('${t.columns} ${gt('labels across: each row of the roll prints together, filled left to right.')}'),
            ),
          if (sheet)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Hint('A sheet template prints only as PDF or JSON.'),
            ),
          if (_fe['mode'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_fe['mode']!,
                  style: labelText(12.5, FontWeight.w700, AppColors.red)),
            ),
        ],
      ),
    );
  }

  // ---- result ---------------------------------------------------------------

  Widget _resultCard(LabelPrintResult r) {
    final n = r.count, p = r.pages;
    final head = '${n ?? '-'} ${gt('labels')}'
        '${p != null ? ' / $p ${gt('pages')}' : ''}';
    final children = <Widget>[
      Text(head, style: labelText(15, FontWeight.w800)),
      const SizedBox(height: 10),
    ];
    switch (r.mode) {
      case 'PDF':
        children.addAll([
          const Hint('The PDF opened in a new tab. If nothing opened, allow pop-ups for this site.'),
          const SizedBox(height: 8),
          AppButton('Open PDF again',
              variant: BtnVariant.secondary,
              block: true,
              onTap: () => _openPdf(r)),
        ]);
      case 'WINDOWS':
        children.addAll([
          Hint(gt('Sent to the label printer at the exact sticker size.')),
          const SizedBox(height: 8),
          AppButton(gt('Print again'),
              variant: BtnVariant.secondary,
              block: true,
              onTap: () => _sendToPrinter(r)),
        ]);
      case 'JSON':
        children.addAll(_jsonResult(r));
      case 'ESCPOS':
        children.addAll(_binaryResult(r));
      default:
        children.addAll(_textResult(r));
    }
    return CardPanel(
      title: gt('Result'),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  Widget _mono(String text) => Container(
        constraints: const BoxConstraints(maxHeight: 280),
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.line),
        ),
        child: SingleChildScrollView(
          child: SelectableText(text,
              style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  color: AppColors.ink)),
        ),
      );

  /// Inside the Windows program: sends the commands to the label printer.
  Future<void> _sendToPrinter(LabelPrintResult r) async {
    if (PrinterChoice.label.isEmpty) {
      showToast(gt('Choose the label printer'), 'error');
      go('/admin/printers');
      return;
    }
    try {
      if (r.mode == 'WINDOWS') {
        await printLabelPictures(Map<String, dynamic>.from(
            jsonDecode(utf8.decode(r.bytes)) as Map));
      } else {
        await printLabelCommands(r.bytes);
      }
      showToast(gt('Sent to the printer'));
    } catch (e) {
      if ('$e'.contains('Unknown request')) {
        showToast(gt('Update the Vijay Super Mall program on this PC (close and open it again), then print.'), 'error');
        return;
      }
      showToast('${gt('Could not print')}: $e', 'error');
    }
  }

  Widget _printerButton(LabelPrintResult r) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppButton('Print on the label printer',
            block: true, onTap: () => _sendToPrinter(r)),
      );

  List<Widget> _textResult(LabelPrintResult r) {
    // TSPL is ISO-8859-1 (may hold bitmap bytes); ZPL is ASCII.
    final text = latin1.decode(r.bytes, allowInvalid: true);
    return [
      const Hint('Printer commands. If the roll gap differs, change the GAP line before sending. Raw bitmap bytes (Gujarati) survive only in the saved file.'),
      const SizedBox(height: 8),
      if (desktopAvailable) _printerButton(r),
      _mono(text),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        AppButton('Copy commands',
            size: BtnSize.sm,
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: text));
              showToast('Copied');
            }),
        AppButton('Save file',
            size: BtnSize.sm,
            variant: BtnVariant.secondary,
            onTap: () => openBytesInTab(r.bytes, 'application/octet-stream')),
      ]),
    ];
  }

  List<Widget> _binaryResult(LabelPrintResult r) {
    final shown = r.bytes.take(192).toList();
    final hex = shown
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join(' ');
    final b64 = base64Encode(r.bytes);
    return [
      Text('${r.bytes.length} bytes. ${gt('First bytes')}:',
          style: labelText(12.5, FontWeight.w700, AppColors.ink2)),
      const SizedBox(height: 6),
      _mono(hex),
      const SizedBox(height: 10),
      if (desktopAvailable) _printerButton(r),
      Wrap(spacing: 8, runSpacing: 8, children: [
        AppButton('Save file',
            size: BtnSize.sm,
            onTap: () => openBytesInTab(r.bytes, 'application/octet-stream')),
        AppButton('Copy as base64',
            size: BtnSize.sm,
            variant: BtnVariant.secondary,
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: b64));
              showToast('Copied');
            }),
      ]),
    ];
  }

  List<Widget> _jsonResult(LabelPrintResult r) {
    Map<String, dynamic>? j;
    String pretty;
    try {
      j = Map<String, dynamic>.from(jsonDecode(utf8.decode(r.bytes)) as Map);
      pretty = const JsonEncoder.withIndent('  ').convert(j);
    } catch (_) {
      pretty = utf8.decode(r.bytes, allowMalformed: true);
    }
    Widget? preview;
    final items = j?['items'];
    if (items is List && items.isNotEmpty && items.first is Map) {
      final first = Map<String, dynamic>.from(items.first as Map);
      final tpl = j?['template'];
      final w = tpl is Map ? (tpl['widthMm'] as num?)?.toDouble() : null;
      final h = tpl is Map ? (tpl['heightMm'] as num?)?.toDouble() : null;
      if (w != null && h != null) preview = LabelPreview(w, h, first);
    }
    return [
      if (preview != null) ...[
        Text(gt('Preview of the first label'),
            style: labelText(12.5, FontWeight.w800, AppColors.ink2)),
        const SizedBox(height: 6),
        Center(child: preview),
        const SizedBox(height: 10),
      ],
      _mono(pretty),
      const SizedBox(height: 10),
      AppButton('Copy JSON',
          size: BtnSize.sm,
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: pretty));
            showToast('Copied');
          }),
    ];
  }
}

/// One size to choose: a round button, the short name the shop knows
/// ("3420", "4 x 21 = 84") and a small drawing of the stickers.
class _SizeOption extends StatelessWidget {
  const _SizeOption({required this.template, required this.selected, required this.onTap});
  final LabelTemplate template;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = template;
    String mm(double v) => LabelTemplate.mm(v);
    final short = t.isSheet
        ? '${t.columns} x ${t.rows} = ${t.perPage}'
        : '${t.widthMm.round()}${t.heightMm.round()}';
    final size = '${mm(t.widthMm)} x ${mm(t.heightMm)} mm'
        '${t.isSheet ? '' : ' · ${t.columns} ${gt('across')}'}';
    return Semantics(
      button: true,
      selected: selected,
      label: '$short, $size',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 168,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: selected ? AppColors.redTint : AppColors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: selected ? AppColors.red : AppColors.line, width: selected ? 2 : 1.5),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off,
                  size: 20, color: selected ? AppColors.red : AppColors.ink3),
              const SizedBox(width: 6),
              Expanded(
                  child: Text(short,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: labelText(15, FontWeight.w800))),
            ]),
            const SizedBox(height: 8),
            SizedBox(
                height: 58,
                width: double.infinity,
                child: CustomPaint(painter: _GridPainter(t))),
            const SizedBox(height: 6),
            Text(size, style: labelText(11.5, FontWeight.w700, AppColors.ink2)),
            Text(t.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelText(11, FontWeight.w600, AppColors.ink3)),
          ]),
        ),
      ),
    );
  }
}

/// The stickers as they lie on the sheet, or two rows of the roll.
class _GridPainter extends CustomPainter {
  _GridPainter(this.t);
  final LabelTemplate t;

  @override
  void paint(Canvas canvas, Size size) {
    final rows = t.isSheet ? t.rows : 2;
    final line = Paint()
      ..color = AppColors.ink3
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    final gap = t.isSheet ? 1.0 : 3.0;
    var w = (size.width - gap * (t.columns - 1)) / t.columns;
    var h = (size.height - gap * (rows - 1)) / rows;
    if (!t.isSheet) {
      final s = [w / t.widthMm, h / t.heightMm].reduce((a, b) => a < b ? a : b);
      w = t.widthMm * s;
      h = t.heightMm * s;
    }
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < t.columns; c++) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(c * (w + gap), r * (h + gap), w, h),
                Radius.circular(t.isSheet ? 1 : 2)),
            line);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => old.t.id != t.id;
}
