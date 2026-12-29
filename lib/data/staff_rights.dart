/// Names of the cashier rights (server `StaffRight`), in the order shown.
const staffRightGroups = <(String, List<(String, String, String)>)>[
  ('Sales', [
    ('ORDERS', 'Orders', 'See and work the online orders'),
    ('POS', 'POS till and cash drawer shift', 'Make bills, take payments and udhar repayments'),
    ('SALES_RETURN', 'Sales return and refund', 'Take goods back and return the money'),
    ('HOT_SALE', 'Hot sale', ''),
    ('FLASH_SALES', 'Flash sales', ''),
    ('COUPONS', 'Coupons', ''),
    ('COINS', 'Coin rules', ''),
  ]),
  ('Accounts', [
    ('ACCOUNTS', 'Accounts and receive money', 'See balances, open accounts and enter money received'),
    ('PAY_MONEY', 'Pay money', 'Pay suppliers, refund an advance and pay purchase bills'),
    ('ACCOUNT_CORRECT', 'Cancel entries and correct balances', 'Cancel a voucher, enter an old balance, correct a balance'),
    ('CREDIT', 'Credit (udhar) limits', 'Switch udhar on and set the limit of a customer'),
    ('CUSTOMERS', 'Customers', 'Customer list, block a customer, give coins'),
  ]),
  ('Purchases and expenses', [
    ('PURCHASES', 'Purchases and suppliers', 'Enter purchase bills, returns and suppliers'),
    ('PURCHASE_MANAGE', 'Manage suppliers', 'Switch a supplier off, record a supplier refund, remove a bill photo'),
    ('EXPENSES', 'Expenses', 'See and add expenses'),
    ('EXPENSE_MANAGE', 'Cancel expenses and manage heads', ''),
    ('SALARY', 'Staff salary and attendance', 'Also shows salaries in the expense list'),
  ]),
  ('Stock and barcodes', [
    ('INVENTORY', 'Inventory', 'Add and change products and prices'),
    ('PRODUCT_DELETE', 'Delete products', ''),
    ('STOCK', 'Stock in, count and lots', 'Also remove damaged or expired stock and correct batch numbers'),
    ('STOCK_REPORT', 'Stock value, margin and expiry reports', 'Also the destroyed stock report'),
    ('LABELS', 'Barcode labels', 'Print labels'),
    ('LABEL_DESIGN', 'Change label designs', ''),
    ('CATEGORIES', 'Categories and units', ''),
    ('GST_MASTER', 'GST and HSN master', ''),
  ]),
  ('Money and reports', [
    ('BANK', 'Bank, settlements and bank statement', 'Shows all balances, also salary payments'),
    ('REFUNDS', 'Refunds of online payments', ''),
    ('REPORTS', 'Reports, day book, GST and profit', 'Shows sales, profit and salary totals'),
  ]),
  ('Messages', [
    ('PUSH', 'Push notifications', 'Send a message to all customers'),
    ('WHATSAPP', 'WhatsApp bills', 'See and send again bills that did not go out'),
    ('REFERRAL', 'Refer and earn', ''),
  ]),
];
