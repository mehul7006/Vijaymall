import 'api_service.dart';

/// The pictures of a product (at most two: the main one and a second).
///
/// `GET /products/{id}/images` (public, the shop), `GET /admin/products/{id}/images`,
/// `POST /admin/products/{id}/images/2` (multipart `file`; becomes the main
/// picture when there is none) and `DELETE /admin/products/{id}/images/{1|2}`
/// (removing 1 moves the second picture up). The main picture itself is still
/// uploaded with `POST /admin/products/{id}/image`.
class ProductImagesApi {
  ProductImagesApi._();
  static final ProductImagesApi instance = ProductImagesApi._();

  /// Most pictures a product may have.
  static const max = 2;

  static final Map<String, List<String>> _shopCache = {};

  /// The shop's pictures of a pack (main first). Cached for the session; a
  /// failure answers an empty list so the page just shows the main picture.
  Future<List<String>> shop(String id) async {
    final hit = _shopCache[id];
    if (hit != null) return hit;
    try {
      final raw = await Api.instance.client.get('/products/$id/images', authRequired: false);
      final list = _urls(raw);
      _shopCache[id] = list;
      return list;
    } catch (_) {
      return const [];
    }
  }

  Future<List<String>> admin(String id) async => _urls(await Api.instance.client.get('/admin/products/$id/images'));

  Future<List<String>> uploadSecond(String id, List<int> bytes, String filename) async {
    final raw = await Api.instance.client.postMultipart('/admin/products/$id/images/2',
        fileField: 'file', bytes: bytes, filename: filename);
    _shopCache.clear();
    return _urls(raw);
  }

  Future<List<String>> remove(String id, int slot) async {
    final raw = await Api.instance.client.deleteJson('/admin/products/$id/images/$slot');
    _shopCache.clear();
    return _urls(raw);
  }

  /// Forgets the shop's cached pictures (after the admin changes one).
  static void forget() => _shopCache.clear();

  static List<String> _urls(dynamic raw) {
    final m = raw is Map ? raw : const {};
    return [for (final u in (m['images'] as List? ?? const [])) u.toString()];
  }
}
