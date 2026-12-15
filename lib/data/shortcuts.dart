import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'local_store.dart';

/// Something a shortcut key can do. [key] is the built-in key ('' = none) and
/// [route] the page it opens (null for what happens on the POS page).
class KeyAction {
  const KeyAction(this.id, this.label, this.key, [this.route]);
  final String id, label, key;
  final String? route;
}

/// What the keys do on the POS page.
const posKeys = [
  KeyAction('pos.cash', 'Cash payment', 'F1'),
  KeyAction('pos.upi', 'UPI payment', 'F2'),
  KeyAction('pos.card', 'Card payment (POS machine)', 'F3'),
  KeyAction('pos.credit', 'Udhar (credit)', 'F4'),
  KeyAction('pos.charge', 'Charge: finish the bill', 'F9'),
  KeyAction('pos.machine', 'Send the amount to the card machine', 'Alt+M'),
  KeyAction('pos.upiQr', 'Show the UPI QR on this screen', 'Alt+U'),
  KeyAction('pos.split', 'Split this payment', 'Alt+S'),
  KeyAction('pos.search', 'Go to the scan and search box', 'F6'),
  KeyAction('pos.mobile', 'Go to the customer mobile box', 'F7'),
  KeyAction('pos.coupon', 'Go to the coupon box', 'Alt+C'),
  KeyAction('pos.qty', 'Type the quantity of the last item', 'Alt+Q'),
  KeyAction('pos.plus', 'Last item: one more', 'Alt+Up'),
  KeyAction('pos.minus', 'Last item: one less', 'Alt+Down'),
  KeyAction('pos.remove', 'Remove the last item', 'Alt+Delete'),
  KeyAction('pos.discount', 'Give a discount', 'Alt+D'),
  KeyAction('pos.hold', 'Hold this bill', 'F8'),
  KeyAction('pos.holds', 'Show held bills', 'F10'),
  KeyAction('pos.clear', 'Clear the bill', 'Alt+X'),
  KeyAction('pos.print', 'Receipt of the last bill: view and print', 'Ctrl+P'),
  KeyAction('pos.next', 'Start next sale', 'Alt+N'),
  KeyAction('pos.find', 'Find old bill / Return', 'Alt+R'),
  KeyAction('pos.repay', 'Take credit repayment', 'Alt+P'),
  KeyAction('pos.day', 'Today’s totals', 'Alt+T'),
  KeyAction('pos.keys', 'Show all shortcut keys', 'Alt+K'),
];

/// Pages that open with a key from any admin page.
const pageKeys = [
  KeyAction('page.pos', 'POS till', 'Alt+1', '/admin/pos'),
  KeyAction('page.orders', 'Orders', 'Alt+2', '/admin/orders'),
  KeyAction('page.inventory', 'Inventory', 'Alt+3', '/admin/inventory'),
  KeyAction('page.labels', 'Barcode labels', 'Alt+4', '/admin/labels'),
  KeyAction('page.purchases', 'Purchases and suppliers', 'Alt+5', '/admin/purchases'),
  KeyAction('page.reports', 'Reports', 'Alt+6', '/admin/reports'),
  KeyAction('page.register', 'Sales register', 'Alt+7', '/admin/sales-register'),
  KeyAction('page.customers', 'Customers', 'Alt+8', '/admin/customers'),
  KeyAction('page.shift', 'Cash drawer shift', 'Alt+9', '/admin/shift'),
  KeyAction('page.dashboard', 'Dashboard', 'Alt+0', '/admin'),
  KeyAction('page.stockIn', 'Stock in and count', '', '/admin/stock-ops'),
  KeyAction('page.expenses', 'Expenses', '', '/admin/expenses'),
  KeyAction('page.bank', 'Bank and settlements', '', '/admin/bank'),
  KeyAction('page.credit', 'Credit (udhar)', '', '/admin/credit'),
  KeyAction('page.staff', 'Staff', '', '/admin/staff'),
  KeyAction('page.printers', 'Printers', '', '/admin/printers'),
  KeyAction('page.shop', 'Shop settings', '', '/admin/shop-settings'),
];

const allKeys = [...posKeys, ...pageKeys];

/// The shop's shortcut keys. They are saved on the server (setting
/// `pos.shortcuts`, only what differs from the built-in keys) so every counter
/// has the same ones; a copy on the PC works before the server answered.
class ShopKeys extends ChangeNotifier {
  ShopKeys._() {
    _own = decode(LocalStore.get(_store));
  }
  static final instance = ShopKeys._();
  static const _store = 'vsm.shortcuts';

  Map<String, String> _own = const {};

  /// Action id -> key, for every action ('' = no key).
  Map<String, String> get all => withOwn(_own);

  String keyOf(String id) => all[id] ?? '';

  /// What [combo] does, or null.
  KeyAction? actionOf(String combo) {
    final now = all;
    for (final a in allKeys) {
      if (now[a.id] == combo) return a;
    }
    return null;
  }

  /// Takes over what the server has ([raw] as saved; null = not told).
  void apply(String? raw) {
    if (raw == null) return;
    final next = decode(raw);
    if (mapEquals(next, _own)) return;
    _own = next;
    LocalStore.set(_store, raw);
    notifyListeners();
  }

  /// The built-in keys with the shop's own over them. A key the shop gave to
  /// one action is never also left on the action that had it built in.
  static Map<String, String> withOwn(Map<String, String> own) {
    final taken = own.values.where((k) => k.isNotEmpty).toSet();
    return {
      for (final a in allKeys) a.id: own[a.id] ?? (taken.contains(a.key) ? '' : a.key),
    };
  }

  static Map<String, String> decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return {};
    try {
      final m = jsonDecode(raw) as Map;
      final known = {for (final a in allKeys) a.id};
      return {
        for (final e in m.entries)
          if (known.contains(e.key) && e.value is String) '${e.key}': e.value as String,
      };
    } catch (_) {
      return {};
    }
  }

  /// [keys] as saved on the server; '' when all are the built-in ones.
  static String encode(Map<String, String> keys) {
    final own = {
      for (final a in allKeys)
        if ((keys[a.id] ?? a.key) != a.key) a.id: keys[a.id],
    };
    return own.isEmpty ? '' : jsonEncode(own);
  }

  static const _named = {
    'ArrowUp': 'Up', 'ArrowDown': 'Down', 'Delete': 'Delete',
  };

  /// The name of a pressed key, such as `F1`, `Ctrl+H` or `Alt+Shift+2`; null
  /// while only Ctrl, Alt or Shift is down. [code] is the physical key, so the
  /// keys stay the same when Windows is set to Gujarati typing.
  static String? comboOf(String key, String code,
      {bool ctrl = false, bool alt = false, bool shift = false}) {
    if (const ['Control', 'Alt', 'AltGraph', 'Shift', 'Meta', 'CapsLock', 'Unidentified', 'Process', ''].contains(key) &&
        !RegExp(r'^(Key|Digit)').hasMatch(code)) {
      return null;
    }
    final m = RegExp(r'^(?:Key([A-Z])|(?:Digit|Numpad)([0-9])|(F[0-9]{1,2}))$').firstMatch(code);
    final name = m?.group(1) ?? m?.group(2) ?? m?.group(3) ?? _named[code] ?? key;
    return '${ctrl ? 'Ctrl+' : ''}${alt ? 'Alt+' : ''}${shift ? 'Shift+' : ''}$name';
  }

  /// Why [combo] cannot be a shortcut key, or null when it can.
  static String? problem(String combo) {
    if (combo.startsWith('Ctrl+Alt+')) {
      return 'Ctrl and Alt together type letters on some keyboards. Use only one of them.';
    }
    if (!RegExp(r'^((Shift\+)?F([1-9]|1[0-2])|(Ctrl|Alt)\+(Shift\+)?(F([1-9]|1[0-2])|[A-Z0-9]|Up|Down|Delete))$')
        .hasMatch(combo)) {
      return 'Use F1 to F12, or hold Ctrl or Alt and press a letter or a number.';
    }
    if (RegExp(r'^Ctrl\+(Shift\+)?[NTW]$|^(Alt|Ctrl)\+(Shift\+)?F4$|^Ctrl\+Shift\+Delete$').hasMatch(combo)) {
      return 'Windows or the browser keeps this key for itself. Choose another one.';
    }
    if (RegExp(r'^Ctrl\+(Shift\+)?[ACVXYZ]$|^Ctrl\+Delete$').hasMatch(combo)) {
      return 'This key is needed for typing (copy, paste, undo). Choose another one.';
    }
    if (RegExp(r'^Ctrl\+(Shift\+)?[JM]$').hasMatch(combo)) {
      return 'Some barcode scanners send this key after a code. Choose another one.';
    }
    return null;
  }
}
