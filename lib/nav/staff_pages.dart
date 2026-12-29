import 'admin_menu.dart' show payMoneyRoute;

/// The right (server `StaffRight`) a cashier needs for each admin page, by the
/// route part after `/admin/`; '' = every cashier. A page that is not listed is
/// for the admin only. The admin ticks the rights on `#/admin/staff-rights`.
const _pageRights = {
  'profile': '', 'printers': '', 'more': '', 'favourites': '', //
  'orders': 'ORDERS', 'order': 'ORDERS', 'pos': 'POS', 'shift': 'POS',
  'hot-sale': 'HOT_SALE', 'flash-sales': 'FLASH_SALES', 'coupons': 'COUPONS', 'coins': 'COINS',
  'accounts': 'ACCOUNTS', 'credit': 'CREDIT', 'customers': 'CUSTOMERS',
  'purchases': 'PURCHASES', 'expenses': 'EXPENSES', 'staff': 'SALARY', 'salary': 'SALARY',
  'inventory': 'INVENTORY', 'product': 'INVENTORY', 'stock-ops': 'STOCK', 'stock-lots': 'STOCK',
  'expiry-report': 'STOCK_REPORT', 'destroyed-stock': 'STOCK_REPORT', 'stock-report': 'STOCK_REPORT',
  'labels': 'LABELS', 'categories': 'CATEGORIES', 'units': 'CATEGORIES', 'gst-master': 'GST_MASTER',
  'bank': 'BANK', 'bank-statement': 'BANK',
  'reports': 'REPORTS', 'sales-register': 'REPORTS', 'day-book': 'REPORTS', 'gst-report': 'REPORTS', 'financials': 'REPORTS',
  'push': 'PUSH', 'whatsapp-bills': 'WHATSAPP', 'referral': 'REFERRAL',
};

/// The right needed to open [route] (`/admin/pos?x=1`); '' = none, null = admin
/// only.
String? rightForRoute(String route) {
  if (route == payMoneyRoute) return 'PAY_MONEY';
  if (route == '/admin/system?tab=refunds') return 'REFUNDS';
  final p = route.split('?').first.split('/');
  return p.length > 2 && p[1] == 'admin' ? _pageRights[p[2]] : null;
}
