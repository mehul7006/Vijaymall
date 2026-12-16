import 'dart:async';
import 'dart:convert';

import 'api/dto.dart' show ReceiptDto;
import 'bill_doc.dart';
import 'bill_logo.dart';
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

  static const _dark = 'print.darkness';

  /// How dark bills are printed on this PC: NORMAL, DARK or EXTRA.
  static String get darkness => LocalStore.get(_dark) ?? 'DARK';
  static set darkness(String v) => _put(_dark, v);

  /// Extra thickness of letters and lines, in mm.
  static double get ink => switch (darkness) { 'NORMAL' => 0, 'EXTRA' => .2, _ => .1 };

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

/// Prints a receipt from the server: a counter bill in its full layout (shop
/// head, MRP, savings, GST table, logo), any other slip as plain text.
Future<bool> printReceiptDto(ReceiptDto r,
    {required int width, String title = 'Receipt', bool auto = false}) async {
  final bill = r.bill;
  if (bill == null) {
    return printReceipt(r.text, width: width, title: title, auto: auto);
  }
  BillLogo? pic;
  try {
    pic = await BillLogo.load();
  } catch (_) {
    // a bill without its picture is better than no bill
  }
  final doc = BillDoc.of(bill, columns: width, logo: pic);
  final logo = pic?.base64 ?? '';
  if (PrinterChoice.direct) {
    try {
      await desktopRequest('printBill', {
        'printer': PrinterChoice.receipt,
        'bill': {...doc.toJson(), 'ink': PrinterChoice.ink},
        'logo': logo,
        'title': title,
      });
      return true;
    } on TimeoutException {
      // it may still be printing: a second copy would be worse than none
      return false;
    } catch (_) {
      // an older Windows program, or the printer is gone: the print window
      // still gets the bill out
    }
  }
  return printBillInPage(doc.toSvg(logo, ink: PrinterChoice.ink),
      paperMm: doc.paperMm,
      widthMm: doc.widthMm,
      heightMm: doc.heightMm,
      title: title);
}

/// Prints label pictures (`mode: WINDOWS` from the server) on the label
/// printer through its Windows driver, each on a page exactly the size of the
/// sticker row, so Windows cannot turn them sideways or spread them.
Future<void> printLabelPictures(Map<String, dynamic> job) =>
    desktopRequest('printLabels', {
      'printer': PrinterChoice.label,
      'job': job,
    });

/// Sends label commands (TSPL, ZPL, ESC/POS) unchanged to the label printer.
/// Throws with the reason when Windows refuses.
Future<void> printLabelCommands(List<int> bytes) =>
    desktopRequest('printRaw', {
      'printer': PrinterChoice.label,
      'data': base64Encode(bytes),
      'title': 'Labels',
    });
