import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'api_config.dart';
import 'api_exception.dart';
import 'session_store.dart';

/// Profit and loss account, cost check and balance sheet
/// (`/admin/reports/financials`): figures, Excel file and e-mail to the CA.
class FinancialsApi {
  FinancialsApi(this._client);

  final ApiClient _client;

  Map<String, String> _q(String from, String to) => {'from': from, 'to': to};

  /// `{shopName, from, to, netProfitPaise, netProfitByStockPaise,
  /// profitAndLoss, costCheck, balanceSheet}`; each statement is
  /// `{title, period, sections[{title, lines[{label, amountPaise, kind}]}], notes[]}`.
  Future<Map<String, dynamic>> view(String from, String to) async =>
      Map<String, dynamic>.from(await _client.get('/admin/reports/financials', query: _q(from, to)) as Map);

  /// E-mails the Excel file to the CA; returns the address it went to.
  Future<String> send(String from, String to) async {
    final r = await _client.post('/admin/reports/financials/send', query: _q(from, to));
    return '${(r as Map)['sentTo'] ?? ''}';
  }

  /// The Excel file (.xlsx).
  Future<List<int>> excel(String from, String to) => _xlsx('/admin/reports/financials/excel', from, to);

  /// The day book (rojmel) of `from`..`to`: `{shopName, from, to, receipts[], payments[], receiptsByKind[], suppliers[], expenses[],
  /// totals}`; a line is `{at, kind, ref, party, head, how, cashPaise, bankPaise, udharPaise}`, a group `{name, count, cashPaise,
  /// bankPaise, totalPaise}`.
  Future<Map<String, dynamic>> dayBook(String from, String to) async =>
      Map<String, dynamic>.from(await _client.get('/admin/reports/day-book', query: _q(from, to)) as Map);

  /// The day book as an Excel file.
  Future<List<int>> dayBookExcel(String from, String to) => _xlsx('/admin/reports/day-book/excel', from, to);

  Future<List<int>> _xlsx(String path, String from, String to) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.path(path)}')
        .replace(queryParameters: _q(from, to));
    Future<http.Response> fetch() => http.get(uri, headers: {
          'Authorization': 'Bearer ${SessionStore.instance.accessToken ?? ''}',
        }).timeout(ApiConfig.receiveTimeout);
    http.Response r;
    try {
      r = await fetch();
      if (r.statusCode == 401) {
        await _client.get('/admin/reports/day-book', query: _q(to, to)); // refreshes an expired token first
        r = await fetch();
      }
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException(0, 'Could not reach the server. Check your connection.');
    }
    if (r.statusCode != 200) {
      var msg = 'Could not download the file (${r.statusCode}).';
      try {
        final j = jsonDecode(utf8.decode(r.bodyBytes));
        if (j is Map && j['message'] != null) msg = '${j['message']}';
      } catch (_) {}
      throw ApiException(r.statusCode, msg);
    }
    return r.bodyBytes;
  }
}
