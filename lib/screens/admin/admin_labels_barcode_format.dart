import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/buttons.dart';
import '../../widgets/controls.dart';
import '../../widgets/panels.dart';
import '../../widgets/toast.dart';
import 'admin_labels_common.dart';

/// Admin choice of the barcode printed on labels: the product's own code, or a
/// code per batch made from the parts the admin picks (settings
/// `barcode.labelCode` and `barcode.labelCodeParts`). A scan checks the batch
/// codes first and then the product's own barcodes, so old labels still scan.
class BarcodeFormatCard extends StatefulWidget {
  final VoidCallback? onChanged;
  const BarcodeFormatCard({super.key, this.onChanged});

  @override
  State<BarcodeFormatCard> createState() => _BarcodeFormatCardState();
}

const _kMode = 'barcode.labelCode';
const _kParts = 'barcode.labelCodeParts';
const _defaultParts = ['PRODUCT', 'VARIANT', 'BATCH'];
const _partNames = {
  'PRODUCT': 'Product code',
  'VARIANT': 'Variant / pack',
  'BATCH': 'Batch',
  'EXPIRY': 'Expiry date',
  'PACKED': 'Packed on',
  'MRP': 'MRP',
};
const _example = {
  'PRODUCT': '1629',
  'VARIANT': '250G',
  'BATCH': 'VSM2027',
  'EXPIRY': '271101',
  'PACKED': '261102',
  'MRP': '450',
};

class _BarcodeFormatCardState extends State<BarcodeFormatCard> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String _mode = 'PRODUCT';
  List<String> _parts = List.of(_defaultParts);
  String _savedMode = 'PRODUCT';
  List<String> _savedParts = List.of(_defaultParts);

  @override
  void initState() {
    super.initState();
    _load();
  }

  static List<String> _parse(String? text) {
    final out = <String>[];
    for (final w in (text ?? '').split(RegExp(r'[,; ]+'))) {
      final p = w.trim().toUpperCase();
      if (_partNames.containsKey(p) && !out.contains(p)) out.add(p);
    }
    return out.isEmpty ? List.of(_defaultParts) : out;
  }

  Future<void> _load() async {
    try {
      final v = await Api.instance.ops.getConfig();
      if (!mounted) return;
      String? mode, parts;
      for (final g in v.groups) {
        for (final i in g.items) {
          if (i.key == _kMode) mode = i.value;
          if (i.key == _kParts) parts = i.value;
        }
      }
      setState(() {
        _mode = (mode ?? '').toUpperCase() == 'BATCH' ? 'BATCH' : 'PRODUCT';
        _parts = _parse(parts);
        _savedMode = _mode;
        _savedParts = List.of(_parts);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.message : gt('Could not load the barcode setting');
      });
    }
  }

  bool get _dirty =>
      _mode != _savedMode || _parts.join(',') != _savedParts.join(',');

  bool get _batchSpecific =>
      _parts.contains('BATCH') || _parts.contains('EXPIRY') || _parts.contains('PACKED');

  Future<void> _save() async {
    if (_mode == 'BATCH' && !_batchSpecific) {
      showToast(gt('Pick Batch, Expiry date or Packed on, so each batch gets its own code'), 'error');
      return;
    }
    setState(() => _saving = true);
    try {
      await Api.instance.ops.saveConfig({_kMode: _mode, _kParts: _parts.join(',')});
      if (!mounted) return;
      setState(() {
        _saving = false;
        _savedMode = _mode;
        _savedParts = List.of(_parts);
      });
      showToast(gt('Barcode setting saved'));
      widget.onChanged?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(e is ApiException ? e.message : gt('Could not save the barcode setting'), 'error');
    }
  }

  void _toggle(String p) => setState(() {
        if (_parts.contains(p)) {
          if (_parts.length > 1) _parts.remove(p);
        } else {
          _parts.add(p);
        }
      });

  @override
  Widget build(BuildContext context) {
    return CardPanel(
      title: gt('Barcode on labels'),
      child: _loading
          ? const Padding(
              padding: EdgeInsets.all(8),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!, style: labelText(12, FontWeight.w700, AppColors.red)),
                ),
              Wrap(spacing: 8, runSpacing: 8, children: [
                AppChip(gt('Product barcode (same for every batch)'),
                    selected: _mode == 'PRODUCT',
                    onTap: () => setState(() => _mode = 'PRODUCT')),
                AppChip(gt('New barcode per batch'),
                    selected: _mode == 'BATCH',
                    onTap: () => setState(() => _mode = 'BATCH')),
              ]),
              if (_mode == 'BATCH') ...[
                const SizedBox(height: 10),
                const LabelCaption('What goes in the code (tap in the order you want)'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final p in _partNames.keys)
                    AppChip(
                        _parts.contains(p)
                            ? '${_parts.indexOf(p) + 1}. ${gt(_partNames[p]!)}'
                            : gt(_partNames[p]!),
                        small: true,
                        selected: _parts.contains(p),
                        onTap: () => _toggle(p)),
                ]),
                const SizedBox(height: 8),
                Text('${gt('Example')}: ${_parts.map((p) => _example[p]).join('-')}',
                    style: labelText(13.5, FontWeight.w800)),
                const SizedBox(height: 4),
                const Hint(
                    'Product code is the item code, else the product\'s own barcode. Printed as Code 128. Fewer parts make a shorter code that scans better on small labels. A batch without these details keeps the product barcode.'),
              ],
              const SizedBox(height: 6),
              const Hint(
                  'At the counter a scan checks the new batch codes first, then the product\'s own barcodes, so labels printed before still work. A till that is offline knows only the product barcodes.'),
              const SizedBox(height: 10),
              AppButton(_dirty ? gt('Save barcode setting') : gt('Saved'),
                  size: BtnSize.sm,
                  loading: _saving,
                  disabled: !_dirty,
                  onTap: _save),
            ]),
    );
  }
}
