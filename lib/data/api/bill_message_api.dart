import 'api_service.dart';

/// WhatsApp bill messages of counter sales, ADMIN side:
/// `GET /admin/bill-messages?status=PROBLEM|FAILED|PENDING|SENT`,
/// `POST /admin/bill-messages/resend`.
///
/// `PROBLEM` (the default) = FAILED plus PENDING that already carry an error.
class BillMessageApi {
  BillMessageApi._();
  static final BillMessageApi instance = BillMessageApi._();

  Future<BillMessagePage> list(
      {String status = 'PROBLEM', int page = 0, int size = 50}) async {
    final raw = await Api.instance.client.get('/admin/bill-messages', query: {
      'status': status,
      'page': '$page',
      'size': '$size',
    });
    return BillMessagePage.fromJson(
        raw is Map ? Map<String, dynamic>.from(raw) : const {});
  }

  /// Queues the bills of [saleIds] to be sent again; returns how many were
  /// queued.
  Future<int> resend(List<String> saleIds) async {
    final raw = await Api.instance.client
        .post('/admin/bill-messages/resend', body: {'saleIds': saleIds});
    return raw is Map ? ((raw['queued'] as num?)?.toInt() ?? 0) : 0;
  }
}

class BillMessage {
  final String saleId;
  final String invoiceNo;
  final String mobile;

  /// PENDING | SENT | FAILED
  final String status;
  final int attempts;
  final String? error;
  final String? createdAt;
  final String? sentAt;
  final String? nextTryAt;
  final int totalPaise;

  BillMessage.fromJson(Map<String, dynamic> j)
      : saleId = j['saleId']?.toString() ?? '',
        invoiceNo = j['invoiceNo']?.toString() ?? '',
        mobile = j['mobile']?.toString() ?? '',
        status = (j['status']?.toString() ?? '').toUpperCase(),
        attempts = (j['attempts'] as num?)?.toInt() ?? 0,
        error = (j['error']?.toString() ?? '').trim().isEmpty
            ? null
            : j['error'].toString().trim(),
        createdAt = j['createdAt']?.toString(),
        sentAt = j['sentAt']?.toString(),
        nextTryAt = j['nextTryAt']?.toString(),
        totalPaise = (j['totalPaise'] as num?)?.toInt() ?? 0;
}

class BillMessagePage {
  final List<BillMessage> items;
  final bool hasMore;

  BillMessagePage.fromJson(Map<String, dynamic> j)
      : items = [
          for (final x in (j['items'] as List? ?? const []))
            if (x is Map) BillMessage.fromJson(Map<String, dynamic>.from(x))
        ],
        hasMore = j['hasMore'] as bool? ?? false;
}
