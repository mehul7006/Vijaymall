import 'api_service.dart';

/// Other expenses of the shop (rent, electricity, salary...) and their heads.
/// Admin only. An expense is paid from any active money account (cash, bank,
/// UPI, card machine or online gateway) and lowers that account's balance at
/// once; cancelling it puts the money back.
///
/// `GET|POST /admin/expense-heads`, `PUT /admin/expense-heads/{id}`,
/// `GET|POST /admin/expenses`, `POST /admin/expenses/{id}/cancel`.
class ExpenseApi {
  ExpenseApi._();
  static final ExpenseApi instance = ExpenseApi._();

  Future<List<ExpenseHead>> heads({bool activeOnly = false}) async {
    final raw = await Api.instance.client
        .get('/admin/expense-heads', query: {'activeOnly': '$activeOnly'});
    return [for (final x in (raw as List? ?? const [])) ExpenseHead.fromJson(Map<String, dynamic>.from(x as Map))];
  }

  Future<ExpenseHead> createHead(String name) async {
    final raw = await Api.instance.client.post('/admin/expense-heads', body: {'name': name.trim()});
    return ExpenseHead.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  Future<ExpenseHead> updateHead(String id, {String? name, bool? active}) async {
    final raw = await Api.instance.client.put('/admin/expense-heads/$id', body: {
      if (name != null) 'name': name.trim(),
      if (active != null) 'active': active,
    });
    return ExpenseHead.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  /// [from] and [to] are days (yyyy-MM-dd), both included.
  Future<ExpenseListing> list({String? from, String? to, String? headId, String? accountId,
      bool includeCancelled = false, int page = 0, int size = 50}) async {
    final raw = await Api.instance.client.get('/admin/expenses', query: {
      if (from != null) 'from': from,
      if (to != null) 'to': to,
      if (headId != null) 'headId': headId,
      if (accountId != null) 'moneyAccountId': accountId,
      'includeCancelled': '$includeCancelled',
      'page': '$page',
      'size': '$size',
    });
    return ExpenseListing.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  /// Records an expense; [key] makes a repeated tap pay once.
  Future<Expense> add(Map<String, dynamic> body, String key) async {
    final raw = await Api.instance.client.post('/admin/expenses', body: body, headers: {'Idempotency-Key': key});
    return Expense.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  Future<Expense> cancel(String id, String reason) async {
    final raw = await Api.instance.client.post('/admin/expenses/$id/cancel', body: {'reason': reason.trim()});
    return Expense.fromJson(Map<String, dynamic>.from(raw as Map));
  }
}

int _int(dynamic v) => (v as num?)?.toInt() ?? 0;

class ExpenseHead {
  final String id;
  final String name;
  final bool active;

  ExpenseHead.fromJson(Map<String, dynamic> j)
      : id = j['id']?.toString() ?? '',
        name = j['name']?.toString() ?? '',
        active = j['active'] as bool? ?? true;
}

class Expense {
  final String id;
  final String headId;
  final String headName;
  final int amountPaise;
  final String moneyAccountId;
  final String accountName;
  final String accountKind;
  final String paidAt;
  final String paidTo;
  final String reference;
  final String note;
  final String? voidedAt;
  final String? voidReason;

  bool get cancelled => voidedAt != null;

  Expense.fromJson(Map<String, dynamic> j)
      : id = j['id']?.toString() ?? '',
        headId = j['headId']?.toString() ?? '',
        headName = j['headName']?.toString() ?? '',
        amountPaise = _int(j['amountPaise']),
        moneyAccountId = j['moneyAccountId']?.toString() ?? '',
        accountName = j['accountName']?.toString() ?? '',
        accountKind = j['accountKind']?.toString() ?? '',
        paidAt = j['paidAt']?.toString() ?? '',
        paidTo = j['paidTo']?.toString() ?? '',
        reference = j['reference']?.toString() ?? '',
        note = j['note']?.toString() ?? '',
        voidedAt = j['voidedAt']?.toString(),
        voidReason = j['voidReason']?.toString();
}

class ExpenseHeadTotal {
  final String headId;
  final String headName;
  final int totalPaise;
  final int count;

  ExpenseHeadTotal.fromJson(Map<String, dynamic> j)
      : headId = j['headId']?.toString() ?? '',
        headName = j['headName']?.toString() ?? '',
        totalPaise = _int(j['totalPaise']),
        count = _int(j['count']);
}

class ExpenseListing {
  final List<Expense> items;
  final bool hasMore;
  final int totalPaise;
  final List<ExpenseHeadTotal> byHead;

  ExpenseListing.fromJson(Map<String, dynamic> j)
      : items = [
          for (final x in ((j['expenses'] as Map?)?['items'] as List? ?? const []))
            Expense.fromJson(Map<String, dynamic>.from(x as Map))
        ],
        hasMore = (j['expenses'] as Map?)?['hasMore'] as bool? ?? false,
        totalPaise = _int(j['totalPaise']),
        byHead = [
          for (final x in (j['byHead'] as List? ?? const []))
            ExpenseHeadTotal.fromJson(Map<String, dynamic>.from(x as Map))
        ];
}
