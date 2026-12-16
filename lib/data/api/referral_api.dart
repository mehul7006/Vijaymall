import 'api_client.dart';

/// Refer and earn (`/referral`, `/admin/referral/*`).
class ReferralApi {
  ReferralApi(this._client);

  final ApiClient _client;

  /// The customer's own code, rewards and referrals; `enabled` false = hidden.
  Future<Map<String, dynamic>> mine() async =>
      Map<String, dynamic>.from(await _client.get('/referral') as Map);

  /// Enters a friend's code.
  /// Enters a friend's code; [source] LINK (from the install link) or CODE (typed).
  Future<Map<String, dynamic>> apply(String code, {String source = 'CODE'}) async =>
      Map<String, dynamic>.from(await _client.post('/referral/apply', body: {'code': code, 'source': source}) as Map);

  /// The admin's settings.
  Future<Map<String, dynamic>> settings() async =>
      Map<String, dynamic>.from(await _client.get('/admin/referral/settings') as Map);

  /// Saves the admin's settings.
  Future<Map<String, dynamic>> save(Map<String, dynamic> s) async =>
      Map<String, dynamic>.from(await _client.put('/admin/referral/settings', body: s) as Map);

  /// The newest 200 referrals.
  Future<List<Map<String, dynamic>>> list() async => [
        for (final r in (await _client.get('/admin/referral/list') as List)) Map<String, dynamic>.from(r as Map),
      ];
}
