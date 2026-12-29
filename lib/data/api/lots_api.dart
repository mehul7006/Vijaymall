import 'api_client.dart';
import 'api_service.dart';
import 'lots_dto.dart';
import 'purchase_dto.dart';

/// Stock lots, expiry, valuation and margin (`74-stock-lots-and-pricing.md`,
/// P5). ADMIN only. None of these calls uses an `Idempotency-Key`.
class LotsApi {
  LotsApi(this._client);

  /// Not on the shared [Api] facade (a shared file): built on its client.
  static LotsApi? _inst;
  static LotsApi get instance {
    final c = Api.instance.client;
    final cur = _inst;
    if (cur == null || !identical(cur._client, c)) _inst = LotsApi(c);
    return _inst!;
  }

  final ApiClient _client;

  Map<String, dynamic> _m(dynamic raw) =>
      Map<String, dynamic>.from(raw as Map);

  Future<LotPage> lots(String variantId,
          {bool onlyOpen = false, int page = 0, int size = 20}) async =>
      LotPage.fromJson(_m(
          await _client.get('/admin/variants/$variantId/lots', query: {
        'onlyOpen': '$onlyOpen',
        'page': '$page',
        'size': '$size',
      })));

  Future<LotSettings> settings(String variantId) async => LotSettings.fromJson(
      _m(await _client.get('/admin/variants/$variantId/lot-settings')));

  /// Both flags are always sent.
  Future<LotSettings> saveSettings(String variantId,
          {required bool lotPriced, required bool trackExpiry}) async =>
      LotSettings.fromJson(_m(await _client.put(
          '/admin/variants/$variantId/lot-settings',
          body: {'lotPriced': lotPriced, 'trackExpiry': trackExpiry})));

  /// [days] null = the shop's `inventory.expiryAlertDays`.
  Future<ExpiringResult> expiring({int? days}) async =>
      ExpiringResult.fromJson(_m(await _client.get('/admin/stock/expiring',
          query: {if (days != null) 'days': '$days'})));

  /// `PUT /admin/stock/lots/{id}/price`: the lot's own selling price and MRP
  /// in paise; null clears it (the lot then sells at the product's price).
  Future<void> setLotPrice(String lotId, {int? pricePaise, int? mrpPaise}) async {
    await _client.put('/admin/stock/lots/$lotId/price',
        body: {'pricePaise': pricePaise, 'mrpPaise': mrpPaise});
  }

  /// Removes [qty] units of a batch without a sale. The same [key] on a retry
  /// removes nothing more.
  Future<void> remove(String lotId, {required int qty, required String reason, required String comment, required String key}) async {
    await _client.post('/admin/stock/lots/$lotId/remove',
        body: {'qty': qty, 'reason': reason, 'comment': comment.trim()}, headers: {'Idempotency-Key': key});
  }

  /// Sends [qty] units of a removal to the supplier: a debit note is made and
  /// their cost is no loss any more. The same [key] on a retry repeats nothing.
  Future<PurchaseReturnDto> sendRemovalToSupplier(String removalId, {required int qty, required String key}) async =>
      PurchaseReturnDto.fromJson(_m(await _client.post('/admin/stock/removals/$removalId/supplier-return',
          body: {'qty': qty}, headers: {'Idempotency-Key': key})));

  /// Corrects the batch number and expiry date (`yyyy-mm-dd`, null = none).
  Future<void> setBatch(String lotId, {required String batchNo, String? expiryDate}) async {
    await _client.put('/admin/stock/lots/$lotId/batch', body: {'batchNo': batchNo.trim(), 'expiryDate': expiryDate});
  }

  Future<WriteOffResult> writeOff(String lotId, {String? reason}) async {
    final r = (reason ?? '').trim();
    return WriteOffResult.fromJson(_m(await _client.post(
        '/admin/stock/lots/$lotId/write-off',
        body: r.isEmpty ? null : {'reason': r})));
  }

  Future<Valuation> valuation(
          {String groupBy = 'product', int page = 0, int size = 20}) async =>
      Valuation.fromJson(_m(await _client.get('/admin/stock/valuation',
          query: {'groupBy': groupBy, 'page': '$page', 'size': '$size'})));

  Future<MarginPage> margin(
          {String groupBy = 'product',
          String? from,
          String? to,
          int page = 0,
          int size = 20}) async =>
      MarginPage.fromJson(
          _m(await _client.get('/admin/reports/margin', query: {
        'groupBy': groupBy,
        if (from != null) 'from': from,
        if (to != null) 'to': to,
        'page': '$page',
        'size': '$size',
      })));

  Future<LotCheck> lotCheck() async =>
      LotCheck.fromJson(_m(await _client.get('/admin/stock/lot-check')));
}
