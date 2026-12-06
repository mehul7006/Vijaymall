import 'api_service.dart';
import '../ist.dart';

/// Sales register (bill by bill with purchase cost, payments and profit) and
/// the same sales product by product. Admin only; all numbers come from the
/// server.
///
/// `GET /admin/reports/sales-register?from&to&source&page&size`,
/// `GET /admin/reports/sales-register/{POS|ONLINE}/{id}`,
/// `GET /admin/reports/item-sales?from&to&source`,
/// `GET /admin/reports/item-sales/{productId}?from&to&source`.
///
/// Dates are yyyy-MM-dd (shop time, both included, at most 366 days).
/// [source] is ALL, POS (counter bills) or ONLINE (app orders). Sale value is
/// without GST; profit = sale value - purchase cost (FIFO). Returns reduce the
/// bill they were made against.
class SalesRegisterApi {
  SalesRegisterApi._();
  static final SalesRegisterApi instance = SalesRegisterApi._();

  static const _p = '/admin/reports';

  Future<SalesRegister> register(String from, String to, {String source = 'ALL', int page = 0, int size = 100}) async =>
      SalesRegister.fromJson(_map(await Api.instance.client
          .get('$_p/sales-register?from=$from&to=$to&source=$source&page=$page&size=$size')));

  Future<SalesBillDetail> bill(String source, String id) async =>
      SalesBillDetail.fromJson(_map(await Api.instance.client.get('$_p/sales-register/$source/$id')));

  Future<SalesItemReport> items(String from, String to, {String source = 'ALL'}) async =>
      SalesItemReport.fromJson(_map(await Api.instance.client.get('$_p/item-sales?from=$from&to=$to&source=$source')));

  Future<SalesItemBills> itemBills(String productId, String from, String to, {String source = 'ALL'}) async =>
      SalesItemBills.fromJson(
          _map(await Api.instance.client.get('$_p/item-sales/$productId?from=$from&to=$to&source=$source')));
}

Map<String, dynamic> _map(dynamic raw) => Map<String, dynamic>.from(raw as Map);
int _int(dynamic v) => (v as num?)?.toInt() ?? 0;
int? _intN(dynamic v) => (v as num?)?.toInt();
double? _dbl(dynamic v) => (v as num?)?.toDouble();
String _s(dynamic v) => v?.toString() ?? '';
bool _b(dynamic v) => v == true;
List<Map<String, dynamic>> _list(dynamic v) =>
    [for (final x in (v as List? ?? const [])) Map<String, dynamic>.from(x as Map)];

/// Amount received one way: CASH, UPI, CARD, CREDIT (counter) or COD / ONLINE (app).
class SalesPay {
  final String mode;
  final int amountPaise;
  SalesPay.fromJson(Map<String, dynamic> j)
      : mode = _s(j['mode']),
        amountPaise = _int(j['amountPaise']);
}

class SalesBill {
  final String source;
  final String id;
  final String billNo;
  final DateTime? at;
  final String customer;
  final String status;
  final int items;
  final int billPaise;
  final int returnedPaise;
  final int discountPaise;
  final int gstPaise;
  final int salePaise;
  final int costPaise;
  final bool costComplete;
  final bool gstKnown;
  final int? profitPaise;
  final double? profitPercent;
  final List<SalesPay> payments;

  SalesBill.fromJson(Map<String, dynamic> j)
      : source = _s(j['source']),
        id = _s(j['id']),
        billNo = _s(j['billNo']),
        at = parseIst(_s(j['at'])),
        customer = _s(j['customer']),
        status = _s(j['status']),
        items = _int(j['items']),
        billPaise = _int(j['billPaise']),
        returnedPaise = _int(j['returnedPaise']),
        discountPaise = _int(j['discountPaise']),
        gstPaise = _int(j['gstPaise']),
        salePaise = _int(j['salePaise']),
        costPaise = _int(j['costPaise']),
        costComplete = _b(j['costComplete']),
        gstKnown = j['gstKnown'] != false,
        profitPaise = _intN(j['profitPaise']),
        profitPercent = _dbl(j['profitPercent']),
        payments = [for (final x in _list(j['payments'])) SalesPay.fromJson(x)];

  /// Amount received in [modes] (e.g. CASH; UPI and ONLINE for "online").
  int paid(Set<String> modes) => payments.where((p) => modes.contains(p.mode)).fold(0, (a, p) => a + p.amountPaise);
}

class SalesTotals {
  final int bills;
  /// Item lines on these bills.
  final int items;
  final int billPaise;
  final int returnedPaise;
  final int discountPaise;
  final int gstPaise;
  final int salePaise;
  final int costPaise;
  final int profitPaise;
  final double? profitPercent;
  final int billsCostUnknown;
  final List<SalesPay> byMode;

  SalesTotals.fromJson(Map<String, dynamic> j)
      : bills = _int(j['bills']),
        items = _int(j['items']),
        billPaise = _int(j['billPaise']),
        returnedPaise = _int(j['returnedPaise']),
        discountPaise = _int(j['discountPaise']),
        gstPaise = _int(j['gstPaise']),
        salePaise = _int(j['salePaise']),
        costPaise = _int(j['costPaise']),
        profitPaise = _int(j['profitPaise']),
        profitPercent = _dbl(j['profitPercent']),
        billsCostUnknown = _int(j['billsCostUnknown']),
        byMode = [for (final x in _list(j['byMode'])) SalesPay.fromJson(x)];

  int paid(Set<String> modes) => byMode.where((p) => modes.contains(p.mode)).fold(0, (a, p) => a + p.amountPaise);
}

class SalesRegister {
  final String from;
  final String to;
  final SalesTotals totals;
  final List<SalesBill> bills;
  final int page;
  final bool hasMore;

  SalesRegister.fromJson(Map<String, dynamic> j)
      : from = _s(j['from']),
        to = _s(j['to']),
        totals = SalesTotals.fromJson(_map(j['totals'])),
        bills = [for (final x in _list(j['bills'])) SalesBill.fromJson(x)],
        page = _int(j['page']),
        hasMore = _b(j['hasMore']);
}

/// One item of a bill after returns. [qty] is pieces, or grams / ml when [weighed].
class SalesLine {
  final String productId;
  final String name;
  final String category;
  final int qty;
  final int returnedQty;
  final bool weighed;
  final int ratePaise;
  final int discountPaise;
  final int valuePaise;
  final int gstPaise;
  final int salePaise;
  final int? costPaise;
  final int? profitPaise;
  final double? profitPercent;

  SalesLine.fromJson(Map<String, dynamic> j)
      : productId = _s(j['productId']),
        name = _s(j['name']),
        category = _s(j['category']),
        qty = _int(j['qty']),
        returnedQty = _int(j['returnedQty']),
        weighed = _b(j['weighed']),
        ratePaise = _int(j['ratePaise']),
        discountPaise = _int(j['discountPaise']),
        valuePaise = _int(j['valuePaise']),
        gstPaise = _int(j['gstPaise']),
        salePaise = _int(j['salePaise']),
        costPaise = _intN(j['costPaise']),
        profitPaise = _intN(j['profitPaise']),
        profitPercent = _dbl(j['profitPercent']);
}

class SalesBillDetail {
  final SalesBill bill;
  final List<SalesLine> lines;
  SalesBillDetail.fromJson(Map<String, dynamic> j)
      : bill = SalesBill.fromJson(_map(j['bill'])),
        lines = [for (final x in _list(j['lines'])) SalesLine.fromJson(x)];
}

class SalesItemRow {
  final String productId;
  final String name;
  final String category;
  final int qty;
  final bool weighed;
  final int bills;
  final int discountPaise;
  final int valuePaise;
  final int gstPaise;
  final int salePaise;
  final int costPaise;
  final bool costComplete;
  final int? profitPaise;
  final double? profitPercent;

  SalesItemRow.fromJson(Map<String, dynamic> j)
      : productId = _s(j['productId']),
        name = _s(j['name']),
        category = _s(j['category']),
        qty = _int(j['qty']),
        weighed = _b(j['weighed']),
        bills = _int(j['bills']),
        discountPaise = _int(j['discountPaise']),
        valuePaise = _int(j['valuePaise']),
        gstPaise = _int(j['gstPaise']),
        salePaise = _int(j['salePaise']),
        costPaise = _int(j['costPaise']),
        costComplete = _b(j['costComplete']),
        profitPaise = _intN(j['profitPaise']),
        profitPercent = _dbl(j['profitPercent']);
}

class SalesItemReport {
  final String from;
  final String to;
  final int valuePaise;
  final int salePaise;
  final int costPaise;
  final int profitPaise;
  final double? profitPercent;
  final int productsCostUnknown;
  final List<SalesItemRow> items;

  SalesItemReport.fromJson(Map<String, dynamic> j)
      : from = _s(j['from']),
        to = _s(j['to']),
        valuePaise = _int(j['valuePaise']),
        salePaise = _int(j['salePaise']),
        costPaise = _int(j['costPaise']),
        profitPaise = _int(j['profitPaise']),
        profitPercent = _dbl(j['profitPercent']),
        productsCostUnknown = _int(j['productsCostUnknown']),
        items = [for (final x in _list(j['items'])) SalesItemRow.fromJson(x)];
}

class SalesItemBill {
  final String source;
  final String billId;
  final String billNo;
  final DateTime? at;
  final int qty;
  final bool weighed;
  final int valuePaise;
  final int salePaise;
  final int? costPaise;
  final int? profitPaise;
  final double? profitPercent;

  SalesItemBill.fromJson(Map<String, dynamic> j)
      : source = _s(j['source']),
        billId = _s(j['billId']),
        billNo = _s(j['billNo']),
        at = parseIst(_s(j['at'])),
        qty = _int(j['qty']),
        weighed = _b(j['weighed']),
        valuePaise = _int(j['valuePaise']),
        salePaise = _int(j['salePaise']),
        costPaise = _intN(j['costPaise']),
        profitPaise = _intN(j['profitPaise']),
        profitPercent = _dbl(j['profitPercent']);
}

class SalesItemBills {
  final String productId;
  final String name;
  final List<SalesItemBill> bills;
  SalesItemBills.fromJson(Map<String, dynamic> j)
      : productId = _s(j['productId']),
        name = _s(j['name']),
        bills = [for (final x in _list(j['bills'])) SalesItemBill.fromJson(x)];
}
