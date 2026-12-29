/// Every page of the admin app in one place: the sidebar, the favourite menu
/// and the shortcut keys all use these lists.
library;

class MenuItem {
  final String icon;
  final String label;
  final String labelGu;
  final String target;

  const MenuItem(this.icon, this.label, this.labelGu, this.target);
}

class MenuGroup {
  final String key;
  final String label;
  final String labelGu;
  final List<MenuItem> items;

  const MenuGroup(this.key, this.label, this.labelGu, this.items);
}

/// Every page, grouped the way the owner thinks about the shop. A cashier sees
/// the ones they have the right for.
const List<MenuGroup> adminMenu = [
  MenuGroup('overview', 'Overview', 'ઝલક', [
    MenuItem('home', 'Dashboard', 'ડેશબોર્ડ', '/admin'),
  ]),
  MenuGroup('sales', 'Sales', 'વેચાણ', [
    MenuItem('cart', 'Orders', 'ઓર્ડર', '/admin/orders'),
    MenuItem('bolt', 'POS till', 'પીઓએસ', '/admin/pos'),
    MenuItem('flame', 'Hot sale', 'હૉટ સેલ', '/admin/hot-sale'),
    MenuItem('bolt', 'Flash sales', 'ફ્લેશ સેલ', '/admin/flash-sales'),
    MenuItem('ticket', 'Coupons', 'કૂપન', '/admin/coupons'),
    MenuItem('coin', 'Coin rules', 'કોઈન નિયમ', '/admin/coins'),
  ]),
  MenuGroup('stock', 'Catalog and stock', 'કેટલોગ અને સ્ટોક', [
    MenuItem('box', 'Inventory', 'ઇન્વેન્ટરી', '/admin/inventory'),
    MenuItem('grid', 'Categories', 'કેટેગરી', '/admin/categories'),
    MenuItem('grid', 'Units', 'એકમ', '/admin/units'),
    MenuItem('box', 'Stock in, count, damaged and expired', 'સ્ટોક ઇન, ગણતરી, બગડેલો અને એક્સપાયર્ડ',
        '/admin/stock-ops'),
    MenuItem('trash', 'Remove damaged or expired stock', 'બગડેલો કે એક્સપાયર્ડ સ્ટોક કાઢો',
        '/admin/stock-ops?tab=remove'),
    MenuItem('filter', 'Destroyed stock report', 'નાશ કરેલા સ્ટોકનો રિપોર્ટ', '/admin/destroyed-stock'),
    MenuItem('ticket', 'Barcode labels', 'બારકોડ લેબલ', '/admin/labels'),
    MenuItem('box', 'GST and HSN master', 'GST અને HSN માસ્ટર', '/admin/gst-master'),
    MenuItem('box', 'Stock lots and expiry', 'સ્ટોક લૉટ અને એક્સપાયરી',
        '/admin/stock-lots'),
    MenuItem('clock', 'Expiry report', 'એક્સપાયરી રિપોર્ટ', '/admin/expiry-report'),
    MenuItem('refresh', 'Stock movement', 'સ્ટોક હિલચાલ',
        '/admin/stock-report'),
    MenuItem('box', 'Low stock', 'ઓછો સ્ટોક', '/admin/counter?tab=low'),
  ]),
  MenuGroup('money', 'Purchasing and money', 'ખરીદી અને નાણાં', [
    MenuItem('users', 'Accounts (customers, suppliers)', 'ખાતાં (ગ્રાહક, સપ્લાયર)', '/admin/accounts'),
    MenuItem('box', 'Purchases and suppliers', 'ખરીદી અને સપ્લાયર',
        '/admin/purchases'),
    MenuItem('card', 'Bank and settlements', 'બેંક અને સેટલમેન્ટ',
        '/admin/bank'),
    MenuItem('wallet', 'Bank statement', 'બેંક સ્ટેટમેન્ટ', '/admin/bank-statement'),
    MenuItem('coin', 'Expenses', 'ખર્ચ', '/admin/expenses'),
    MenuItem('card', 'Payment methods', 'ચુકવણી પદ્ધતિ', '/admin/payments'),
    MenuItem('coin', 'Credit (udhar)', 'ઉધાર', '/admin/credit'),
    MenuItem('coin', 'Refunds', 'રિફંડ', '/admin/system?tab=refunds'),
  ]),
  MenuGroup('people', 'People', 'લોકો', [
    MenuItem('users', 'Customers', 'ગ્રાહકો', '/admin/customers'),
    MenuItem('users', 'Staff', 'સ્ટાફ', '/admin/staff'),
    MenuItem('users', 'Cashier rights', 'કેશિયરના અધિકાર', '/admin/staff-rights'),
    MenuItem('bell', 'Push notifications', 'પુશ નોટિફિકેશન', '/admin/push'),
  ]),
  MenuGroup('reports', 'Reports and counter', 'રિપોર્ટ અને કાઉન્ટર', [
    MenuItem('chart', 'Reports', 'રિપોર્ટ', '/admin/reports'),
    MenuItem('ticket', 'Sales register', 'વેચાણ રજિસ્ટર', '/admin/sales-register'),
    MenuItem('wallet', 'Day book (rojmel)', 'રોજમેળ', '/admin/day-book'),
    MenuItem('chart', 'GST monthly computation', 'GST માસિક ગણતરી', '/admin/gst-report'),
    MenuItem('wallet', 'Profit and loss, balance sheet', 'નફો-નુકસાન, સરવૈયું', '/admin/financials'),
    MenuItem('gift', 'Refer and earn', 'રેફર કરો અને કમાઓ', '/admin/referral'),
    MenuItem('clock', 'Cash drawer shift (this counter)', 'કેશ ડ્રોઅર શિફ્ટ (આ કાઉન્ટર)', '/admin/shift'),
    MenuItem('clock', 'Cash drawer shifts', 'કેશ ડ્રોઅર શિફ્ટ',
        '/admin/counter?tab=shifts'),
    MenuItem('filter', 'Audit log', 'ઑડિટ લૉગ', '/admin/counter?tab=audit'),
    MenuItem('card', 'Payment problems', 'ચુકવણી સમસ્યા',
        '/admin/counter?tab=anomalies'),
    MenuItem('settings', 'Till sync and PIN', 'ટિલ સિંક અને પિન',
        '/admin/counter?tab=sync'),
  ]),
  MenuGroup('settings', 'Settings', 'સેટિંગ્સ', [
    MenuItem('store', 'Shop settings', 'દુકાન સેટિંગ્સ',
        '/admin/shop-settings'),
    MenuItem('store', 'Shop profile and hours', 'દુકાન પ્રોફાઇલ',
        '/admin/system?tab=profile'),
    MenuItem('filter', 'Configuration', 'કન્ફિગરેશન',
        '/admin/system?tab=config'),
    MenuItem('whatsapp', 'WhatsApp messages', 'વોટ્સએપ સંદેશા', '/admin/whatsapp'),
    MenuItem('ticket', 'Printers', 'પ્રિન્ટર', '/admin/printers'),
    MenuItem('star', 'Favourite menu', 'મનપસંદ મેનુ', '/admin/favourites'),
    MenuItem('grid', 'Shortcut keys', 'શોર્ટકટ કી', '/admin/shortcuts'),
    MenuItem('refresh', 'Version and updates', 'વર્ઝન અને અપડેટ', '/admin/updates'),
    MenuItem('whatsapp', 'WhatsApp bills', 'વોટ્સએપ બિલ',
        '/admin/whatsapp-bills'),
    MenuItem('box', 'Caches and logs', 'કેશ અને લૉગ',
        '/admin/system?tab=caches'),
    MenuItem('user', 'My profile', 'મારી પ્રોફાઇલ', '/admin/profile'),
  ]),
];

/// Things to do that open a page with its form ready. Not in the sidebar; they
/// can be picked for the favourite menu and have shortcut keys.
const MenuGroup quickMenu = MenuGroup('quick', 'Do something quickly', 'ઝડપી કામ', [
  MenuItem('box', 'New purchase', 'નવી ખરીદી', '/admin/purchases?new=1'),
  MenuItem('wallet', 'Receive money', 'પૈસા મળ્યા', '/admin/accounts?do=receive'),
  MenuItem('wallet', 'Pay money', 'પૈસા ચૂકવો', payMoneyRoute),
  MenuItem('users', 'New customer or supplier account', 'નવું ગ્રાહક અથવા સપ્લાયર ખાતું', '/admin/accounts?do=new'),
  MenuItem('coin', 'Add expense', 'ખર્ચ ઉમેરો', '/admin/expenses?add=1'),
  MenuItem('box', 'New product', 'નવી પ્રોડક્ટ', '/admin/product/new'),
  MenuItem('clock', 'Pending bills', 'બાકી બિલ', '/admin/accounts?tab=pending'),
]);

const payMoneyRoute = '/admin/accounts?do=pay';

/// [groups] with only the pages this person [may] open; empty groups are left out.
List<MenuGroup> openGroups(List<MenuGroup> groups, bool Function(String route) may) => [
      for (final g in groups)
        if (g.items.any((i) => may(i.target)))
          MenuGroup(g.key, g.label, g.labelGu, [for (final i in g.items) if (may(i.target)) i]),
    ];

/// Everything this person can pick for the favourite menu, the quick forms first.
List<MenuGroup> menuFor(bool Function(String route) may) => openGroups([quickMenu, ...adminMenu], may);

/// The entry that opens [target], or null when there is no such page.
MenuItem? menuItemOf(String target) {
  for (final g in [quickMenu, ...adminMenu]) {
    for (final i in g.items) {
      if (i.target == target) return i;
    }
  }
  return null;
}

/// English to Gujarati names of all pages, for `gt`.
final Map<String, String> menuGu = {
  for (final g in [quickMenu, ...adminMenu]) ...{
    g.label: g.labelGu,
    for (final i in g.items) i.label: i.labelGu,
  },
};
