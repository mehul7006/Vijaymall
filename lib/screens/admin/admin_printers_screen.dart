import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/api/dto.dart' show ReceiptDto;
import '../../data/bill_doc.dart';
import '../../data/desktop_bridge.dart';
import '../../data/local_store.dart';
import '../../data/printing.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/panels.dart';
import '../../widgets/toast.dart';
import 'pos_extras.dart' show posReceiptWidth;

/// `#/admin/printers` - the receipt and label printer of **this PC** (admin
/// and cashier). Inside the Windows program bills print straight to the chosen
/// printer; in a browser the print window is used.
class AdminPrintersScreen extends StatefulWidget {
  const AdminPrintersScreen({super.key});

  @override
  State<AdminPrintersScreen> createState() => _AdminPrintersScreenState();
}

class _AdminPrintersScreenState extends State<AdminPrintersScreen> {
  List<String>? _printers;
  String? _error;
  bool _busy = false;
  int _width = posReceiptWidth();

  @override
  void initState() {
    super.initState();
    if (desktopAvailable) _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await desktopRequest('info');
      if (mounted) {
        setState(() =>
            _printers = [for (final p in (r['printers'] as List? ?? const [])) '$p']);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = gt(
            'The Windows program did not answer. Install the newest version on this PC.'));
      }
    }
  }

  void _setWidth(int w) {
    LocalStore.set('pos.receiptWidth', '$w');
    setState(() => _width = w);
  }

  Future<void> _test() async {
    setState(() => _busy = true);
    final direct = PrinterChoice.direct;
    final ok = await printReceiptDto(ReceiptDto(width: _width, bill: sampleBill),
        width: _width, title: 'Printer test');
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      showToast(
          gt('The test bill could not be printed. Check the printer and try again.'), 'error');
    } else if (direct) {
      showToast(gt('Sent to the printer'));
    }
  }

  Widget _pick(String label, String value, String none, ValueChanged<String> set) {
    final all = _printers ?? const [];
    final gone = value.isNotEmpty && !all.contains(value);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      DropdownButtonFormField<String>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          DropdownMenuItem(value: '', child: Text(none)),
          if (gone)
            DropdownMenuItem(value: value, child: Text('$value (${gt('not found')})')),
          for (final p in all) DropdownMenuItem(value: p, child: Text(p)),
        ],
        onChanged: (v) => setState(() => set(v ?? '')),
      ),
      if (gone)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
              gt('This printer is no longer installed in Windows. Choose another one.'),
              style: const TextStyle(
                  fontFamily: AppTheme.uiFont,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.red)),
        ),
    ]);
  }

  List<Widget> _body() {
    if (!kIsWeb) {
      return [
        CardPanel(
            child: Hint(gt(
                'The phone app cannot print. Print bills and labels from a shop PC.'))),
      ];
    }
    return [
      CardPanel(
        title: gt('Receipt printer'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (!desktopAvailable)
            Hint(gt(
                'You are using a browser: Windows shows its print window for every bill, and you choose the printer there. Open the shop in the Vijay Super Mall Windows program to print without that window.'))
          else if (_error != null)
            ErrorRetry(message: _error!, onRetry: _load)
          else if (_printers == null)
            const SkeletonRows(rows: 1)
          else
            _pick(gt('Printer for bills'), PrinterChoice.receipt,
                gt('Ask every time (print window)'), (v) => PrinterChoice.receipt = v),
          const SizedBox(height: 14),
          Text(gt('Paper width'),
              style: const TextStyle(
                  fontFamily: AppTheme.uiFont,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink2)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            AppChip('58 mm', selected: _width == 32, onTap: () => _setWidth(32)),
            AppChip('80 mm', selected: _width == 48, onTap: () => _setWidth(48)),
          ]),
          const SizedBox(height: 14),
          Text(gt('How dark the bill prints'),
              style: const TextStyle(
                  fontFamily: AppTheme.uiFont,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink2)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            for (final (v, l) in const [('NORMAL', 'Normal'), ('DARK', 'Dark'), ('EXTRA', 'Extra dark')])
              AppChip(gt(l),
                  selected: PrinterChoice.darkness == v,
                  onTap: () => setState(() => PrinterChoice.darkness = v)),
          ]),
          const SizedBox(height: 6),
          Hint(gt('Still pale with Extra dark? Raise the density in the printer\'s own settings in Windows, or check that the paper roll is not old.')),
          const SizedBox(height: 14),
          AppButton(gt('Print a test receipt'), loading: _busy, onTap: _busy ? null : _test),
        ]),
      ),
      if (desktopAvailable && _printers != null) ...[
        const SizedBox(height: 12),
        CardPanel(
          title: gt('Label printer'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _pick(gt('Printer for barcode labels'), PrinterChoice.label, gt('Not chosen'),
                (v) => PrinterChoice.label = v),
            const SizedBox(height: 10),
            Hint(gt(
                'Barcode labels print straight on this printer. Choose the roll size (3420, 10050, ...) on the Barcode labels page.')),
          ]),
        ),
      ],
      const SizedBox(height: 12),
      Hint(gt('These choices belong to this PC only. Set them once on every counter.')),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(children: [
            AdminHead(
                title: gt('Printers'),
                sub: gt('Receipt and label printer of this PC'),
                bell: false),
            ScreenScroll(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch, children: _body()),
                ),
              ),
            ),
          ]),
        ),
      );
}
