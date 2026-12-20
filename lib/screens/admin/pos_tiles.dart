import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
import '../../data/api/dto.dart' show PosProductDto;
import '../../provider/state_scope.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/buttons.dart';
import '../../widgets/fields.dart';
import '../../widgets/panels.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';

/// Admin, on the till: how many product tiles the till shows before a search,
/// and which items are fixed at the front (in order). Saved as the settings
/// `pos.tileCount` and `pos.pinnedProducts`; true when saved.
Future<bool> showPosTilesSheet(BuildContext context) async {
  final saved = await showAppSheet<bool>(
    context: context,
    title: gt('Set tiles'),
    sub: gt('How many tiles the till shows, and the items fixed at the front'),
    builder: (_) => const _TilesBody(),
  );
  return saved ?? false;
}

class _TilesBody extends StatefulWidget {
  const _TilesBody();

  @override
  State<_TilesBody> createState() => _TilesBodyState();
}

class _TilesBodyState extends State<_TilesBody> {
  final _count = TextEditingController();
  final _find = TextEditingController();
  List<String> _pins = [];
  String? _err;
  bool _busy = false;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    final shop = StateScope.read(context).posShop;
    _count.text = '${shop?.tileCount ?? 20}';
    _pins = [...?shop?.pinnedProducts];
    _ready = true;
  }

  @override
  void dispose() {
    _count.dispose();
    _find.dispose();
    super.dispose();
  }

  String _name(PosProductDto p) {
    final d = (p.displayName ?? '').trim();
    return d.isNotEmpty ? d : (p.name ?? '-');
  }

  void _move(int i, int by) {
    final j = i + by;
    if (j < 0 || j >= _pins.length) return;
    setState(() {
      final x = _pins.removeAt(i);
      _pins.insert(j, x);
    });
  }

  Future<void> _save() async {
    final n = int.tryParse(_count.text.trim());
    if (n == null || n < 4 || n > 500) {
      setState(() => _err = gt('Enter a number from 4 to 500'));
      return;
    }
    setState(() {
      _err = null;
      _busy = true;
    });
    final st = StateScope.read(context);
    final nav = Navigator.of(context);
    try {
      await Api.instance.ops.saveConfig({'pos.tileCount': '$n', 'pos.pinnedProducts': _pins.join(',')});
      await st.posLoadShop();
      showToast(gt('Till tiles saved'), 'success');
      nav.pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _busy = false);
      showToast(e.message, 'error');
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      showToast(gt('Could not save. Try again.'), 'error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = StateScope.of(context).posProducts;
    final byId = {for (final p in all) p.productId: p};
    final q = _find.text.trim().toLowerCase();
    final hits = q.isEmpty
        ? const <PosProductDto>[]
        : all
            .where((p) =>
                !_pins.contains(p.productId) &&
                (_name(p).toLowerCase().contains(q) ||
                    (p.nameGu ?? '').toLowerCase().contains(q) ||
                    p.barcodes.any((b) => b.contains(q))))
            .take(20)
            .toList();
    const sub = TextStyle(fontFamily: AppTheme.uiFont, fontSize: 13, color: AppColors.ink2);
    const h = TextStyle(fontFamily: AppTheme.uiFont, fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.ink);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppField(
          label: gt('Number of tiles on the till'),
          controller: _count,
          keyboardType: TextInputType.number,
          error: _err,
          placeholder: '20',
        ),
        const SizedBox(height: 6),
        Hint(gt('Shown before the cashier searches. Fixed items come first, then the rest. A search still shows every match.')),
        const SizedBox(height: 16),
        Text('${gt('Fixed items')} (${_pins.length})', style: h),
        const SizedBox(height: 6),
        if (_pins.isEmpty)
          Hint(gt('No fixed items yet. Search below and tap Fix to keep an item at the front of the till.'))
        else
          for (var i = 0; i < _pins.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.line))),
              child: Row(children: [
                SizedBox(width: 28, child: Text('${i + 1}.', style: sub)),
                Expanded(
                  child: Text(byId[_pins[i]] == null ? gt('Item no longer on the till') : _name(byId[_pins[i]]!), style: h),
                ),
                IconButton(
                  tooltip: gt('Move up'),
                  icon: const Icon(Icons.arrow_upward, size: 18),
                  onPressed: i == 0 ? null : () => _move(i, -1),
                ),
                IconButton(
                  tooltip: gt('Move down'),
                  icon: const Icon(Icons.arrow_downward, size: 18),
                  onPressed: i == _pins.length - 1 ? null : () => _move(i, 1),
                ),
                IconButton(
                  tooltip: gt('Remove'),
                  icon: const Icon(Icons.close, size: 18, color: AppColors.red),
                  onPressed: () => setState(() => _pins.removeAt(i)),
                ),
              ]),
            ),
        const SizedBox(height: 16),
        AppField(
          label: gt('Find an item to fix'),
          controller: _find,
          placeholder: gt('Name or barcode'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 6),
        for (final p in hits)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.line))),
            child: Row(children: [
              Expanded(child: Text(_name(p), style: h)),
              AppButton(gt('Fix'), icon: 'plus', size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () {
                final id = p.productId;
                if (id == null) return;
                setState(() {
                  _pins.add(id);
                  _find.clear();
                });
              }),
            ]),
          ),
        if (q.isNotEmpty && hits.isEmpty) Hint(gt('No item found.')),
        const SizedBox(height: 18),
        AppButton(_busy ? gt('Saving…') : gt('Save'), onTap: _busy ? null : _save),
      ],
    );
  }
}
