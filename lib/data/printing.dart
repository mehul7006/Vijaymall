import 'dart:convert';

import 'desktop_bridge.dart';
import 'local_store.dart';
import 'print_text.dart';

/// Which printer this PC uses. Kept on the device, because every counter has
/// its own printers. Empty = not chosen: the browser's print window is used.
class PrinterChoice {
  PrinterChoice._();

  static const _receipt = 'print.receiptPrinter';
  static const _label = 'print.labelPrinter';

  static String get receipt => LocalStore.get(_receipt) ?? '';
  static set receipt(String v) => _put(_receipt, v);

  static String get label => LocalStore.get(_label) ?? '';
  static set label(String v) => _put(_label, v);

  static void _put(String k, String v) =>
      v.isEmpty ? LocalStore.remove(k) : LocalStore.set(k, v);

  /// Receipts go straight to the printer, without the print window.
  static bool get direct => desktopAvailable && receipt.isNotEmpty;
}

/// Prints a receipt: straight to the chosen printer inside the Windows
/// program, else through the browser's print window ([auto] = no click
/// started it). False when neither worked.
Future<bool> printReceipt(String text,
    {required int width, String title = 'Receipt', bool auto = false}) async {
  if (!PrinterChoice.direct) {
    // before any await: browsers open a window only straight from the click
    return auto
        ? printTextInPage(text, width: width, title: title)
        : printText(text, width: width, title: title);
  }
  try {
    await desktopRequest('printText', {
      'printer': PrinterChoice.receipt,
      'text': text,
      'columns': width,
      'title': title,
    });
    return true;
  } catch (_) {
    // printer removed or renamed: the print window still gets the bill out
    return printTextInPage(text, width: width, title: title);
  }
}

/// Sends label commands (TSPL, ZPL, ESC/POS) unchanged to the label printer.
/// Throws with the reason when Windows refuses.
Future<void> printLabelCommands(List<int> bytes) =>
    desktopRequest('printRaw', {
      'printer': PrinterChoice.label,
      'data': base64Encode(bytes),
      'title': 'Labels',
    });
