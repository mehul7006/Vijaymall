import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'api_config.dart';
import 'api_exception.dart';
import 'session_store.dart';

/// The monthly GST computation for the CA
/// (`/admin/reports/gst-computation`): figures, Excel file and e-mail.
class GstReportApi {
  GstReportApi(this._client);

  final ApiClient _client;

  /// `{month, computation{month, shopName, from, to, inward, outward,
  /// credited}, caEmail, autoSend}`; [month] like `2026-11`, null = last month.
  Future<Map<String, dynamic>> view({String? month}) async =>
      Map<String, dynamic>.from(await _client.get('/admin/reports/gst-computation',
          query: {if (month != null) 'month': month}) as Map);

  /// E-mails the month to the CA now; returns the address it went to.
  Future<String> send(String month) async {
    final r = await _client.post('/admin/reports/gst-computation/send', query: {'month': month});
    return '${(r as Map)['sentTo'] ?? ''}';
  }

  /// The Excel file (.xlsx) of the month.
  Future<List<int>> excel(String month) async {
    final uri = Uri.parse(
            '${ApiConfig.baseUrl}${ApiConfig.path('/admin/reports/gst-computation/excel')}')
        .replace(queryParameters: {'month': month});
    Future<http.Response> fetch() => http.get(uri, headers: {
          'Authorization': 'Bearer ${SessionStore.instance.accessToken ?? ''}',
        }).timeout(ApiConfig.receiveTimeout);
    http.Response r;
    try {
      r = await fetch();
      if (r.statusCode == 401) {
        // any authenticated call refreshes an expired token first
        await view(month: month);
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
