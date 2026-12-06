import 'api_client.dart';
import 'gst_dto.dart';

/// GST and HSN master (`GET /gst/suggest`, `/gst/hsn`, `/gst/hsn/{hsn}`,
/// `/gst/rates`). ADMIN and CASHIER may read. The app bundles no GST data.
class GstApi {
  GstApi(this._client);

  final ApiClient _client;

  Map<String, dynamic> _m(dynamic raw) =>
      Map<String, dynamic>.from(raw as Map);

  /// Best HSN and rate for a product name. [price] is in rupees; [packed]
  /// true = packed and labelled, false = loose, null = let the server choose.
  Future<GstSuggestion?> suggest(
    String name, {
    String? category,
    double? price,
    bool? packed,
    int limit = 5,
  }) async {
    final body = _m(await _client.get('/gst/suggest', query: {
      'name': name,
      if (category != null && category.trim().isNotEmpty)
        'category': category.trim(),
      if (price != null && price > 0 && price <= 10000000)
        'price': price == price.roundToDouble()
            ? '${price.round()}'
            : price.toStringAsFixed(2),
      if (packed != null) 'packed': '$packed',
      'limit': '$limit',
    }));
    return GstSuggestion.fromResponse(body);
  }

  Future<GstHsnPage> hsn({
    String? q,
    String? verification,
    String? taxType,
    int page = 0,
    int size = 20,
  }) async =>
      GstHsnPage.fromJson(_m(await _client.get('/gst/hsn', query: {
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
        if (verification != null && verification.isNotEmpty)
          'verification': verification,
        if (taxType != null && taxType.isNotEmpty) 'taxType': taxType,
        'page': '$page',
        'size': '$size',
      })));

  /// All rows of one 4, 6 or 8 digit HSN code; 404 when unknown.
  Future<List<GstHsnRow>> hsnRows(String hsn) async {
    final raw = await _client.get('/gst/hsn/${Uri.encodeComponent(hsn)}');
    final list = raw is List
        ? raw
        : (raw is Map && raw['items'] is List ? raw['items'] as List : const []);
    return [
      for (final e in list)
        if (e is Map) GstHsnRow.fromJson(Map<String, dynamic>.from(e))
    ];
  }

  Future<List<GstRateOption>> rates() async {
    final raw = await _client.get('/gst/rates');
    final list = raw is List
        ? raw
        : (raw is Map && raw['items'] is List ? raw['items'] as List : const []);
    return [
      for (final e in list)
        if (e is Map) GstRateOption.fromJson(Map<String, dynamic>.from(e))
    ];
  }

  // ---- admin: edit the master (ADMIN only) ----------------------------------

  /// `POST /admin/gst-master/rows` with a `GstRowBody`.
  Future<GstHsnRow> createRow(Map<String, dynamic> body) async =>
      GstHsnRow.fromJson(_m(await _client.post('/admin/gst-master/rows', body: body)));

  /// `PUT /admin/gst-master/rows/{rowId}` (also switches the row back on).
  Future<GstHsnRow> updateRow(String rowId, Map<String, dynamic> body) async =>
      GstHsnRow.fromJson(_m(await _client.put(
          '/admin/gst-master/rows/${Uri.encodeComponent(rowId)}',
          body: body)));

  /// `DELETE /admin/gst-master/rows/{rowId}` - switches the row off; 409
  /// `GST_HSN_IN_USE` when item names would be left without an active row.
  Future<void> deactivateRow(String rowId) =>
      _client.delete('/admin/gst-master/rows/${Uri.encodeComponent(rowId)}');

  /// `POST /admin/gst-master/import?apply=` - the official master CSV
  /// (multipart `file`). [apply] false = preview only.
  Future<GstImportResult> importCsv(List<int> bytes, String filename,
          {required bool apply}) async =>
      GstImportResult.fromJson(_m(await _client.postMultipart(
          '/admin/gst-master/import',
          fileField: 'file',
          bytes: bytes,
          filename: filename,
          query: {'apply': '$apply'})));

  /// `GET /admin/gst-master/product-impact?hsn=` - products whose stored rate
  /// may need the master's; [hsn] empty = every product that differs.
  Future<List<GstProductImpact>> productImpact({List<String> hsn = const []}) async {
    final raw = _m(await _client.get('/admin/gst-master/product-impact', query: {
      if (hsn.isNotEmpty) 'hsn': hsn.join(','),
    }));
    return [
      for (final e in (raw['items'] as List? ?? const []))
        if (e is Map) GstProductImpact.fromJson(Map<String, dynamic>.from(e))
    ];
  }

  /// `POST /admin/gst-master/apply-to-products` -> how many were updated.
  Future<int> applyToProducts(List<({String productId, double gstPercent})> items) async {
    final raw = await _client.post('/admin/gst-master/apply-to-products', body: {
      'items': [
        for (final i in items) {'productId': i.productId, 'gstPercent': i.gstPercent}
      ],
    });
    return raw is Map ? ((raw['updated'] as num?)?.toInt() ?? 0) : 0;
  }
}

double? _d(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

/// One added or changed row of an import preview.
class GstImportRow {
  final String hsn;
  final String condition;
  final String description;
  final double? oldGstPercent;
  final double newGstPercent;
  final double? oldCessRate;
  final double newCessRate;
  final String effectiveFrom;

  GstImportRow.fromJson(Map<String, dynamic> j)
      : hsn = j['hsn']?.toString() ?? '',
        condition = j['condition']?.toString() ?? '',
        description = j['description']?.toString() ?? '',
        oldGstPercent = _d(j['oldGstPercent']),
        newGstPercent = _d(j['newGstPercent']) ?? 0,
        oldCessRate = _d(j['oldCessRate']),
        newCessRate = _d(j['newCessRate']) ?? 0,
        effectiveFrom = j['effectiveFrom']?.toString() ?? '';
}

class GstImportResult {
  final int rows;
  final List<GstImportRow> added;
  final List<GstImportRow> changed;
  final int unchanged;
  final List<({int line, String message})> errors;
  final bool applied;

  GstImportResult.fromJson(Map<String, dynamic> j)
      : rows = (j['rows'] as num?)?.toInt() ?? 0,
        added = [
          for (final e in (j['added'] as List? ?? const []))
            if (e is Map) GstImportRow.fromJson(Map<String, dynamic>.from(e))
        ],
        changed = [
          for (final e in (j['changed'] as List? ?? const []))
            if (e is Map) GstImportRow.fromJson(Map<String, dynamic>.from(e))
        ],
        unchanged = (j['unchanged'] as num?)?.toInt() ?? 0,
        errors = [
          for (final e in (j['errors'] as List? ?? const []))
            if (e is Map)
              (line: (e['line'] as num?)?.toInt() ?? 0, message: e['message']?.toString() ?? '')
        ],
        applied = j['applied'] as bool? ?? false;

  /// The HSN codes this import adds or changes (for the product update).
  List<String> get touchedHsn =>
      {for (final r in [...added, ...changed]) if (r.hsn.isNotEmpty) r.hsn}.toList();
}

/// A rate the master offers for a product's HSN (one per condition).
class GstImpactOption {
  final String condition;
  final String conditionLabel;
  final double gstPercent;
  final double cessRate;

  GstImpactOption.fromJson(Map<String, dynamic> j)
      : condition = j['condition']?.toString() ?? '',
        conditionLabel = j['conditionLabel']?.toString() ?? '',
        gstPercent = _d(j['gstPercent']) ?? 0,
        cessRate = _d(j['cessRate']) ?? 0;
}

class GstProductImpact {
  final String productId;
  final String productName;
  final String hsn;
  final double? currentGstPercent;
  final List<GstImpactOption> options;

  GstProductImpact.fromJson(Map<String, dynamic> j)
      : productId = j['productId']?.toString() ?? '',
        productName = j['productName']?.toString() ?? '',
        hsn = j['hsn']?.toString() ?? '',
        currentGstPercent = _d(j['currentGstPercent']),
        options = [
          for (final e in (j['options'] as List? ?? const []))
            if (e is Map) GstImpactOption.fromJson(Map<String, dynamic>.from(e))
        ];
}
