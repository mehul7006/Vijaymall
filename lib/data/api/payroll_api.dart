import 'api_service.dart';

/// Staff salary and attendance. Admin only.
///
/// `GET|POST /admin/payroll/staff`, `GET|PUT /admin/payroll/staff/{id}`,
/// `POST /admin/payroll/staff/{id}/salary`,
/// `GET /admin/payroll/staff/{id}/attendance?month=yyyy-MM`,
/// `POST /admin/payroll/staff/{id}/absences` and `/present`,
/// `GET /admin/payroll/register?month=yyyy-MM`.
///
/// Salary itself is paid on the Expenses page under a salary head with the
/// worker picked; what a worker is owed is the salary of the finished months
/// (less absences) minus those payments. Negative = paid in advance.
class PayrollApi {
  PayrollApi._();
  static final PayrollApi instance = PayrollApi._();

  static const _p = '/admin/payroll';

  /// `GET /admin/payroll/logins` — worker id → the cashier login (user id) they sign in with.
  Future<Map<String, String>> logins() async {
    final raw = await Api.instance.client.get('$_p/logins');
    return {
      for (final x in (raw as List? ?? const []))
        if (x is Map && x['staffId'] != null && x['userId'] != null) x['staffId'].toString(): x['userId'].toString(),
    };
  }

  /// `PUT /admin/payroll/staff/{id}/login` — links the worker to a cashier login, or unlinks with null. Salary is not touched.
  Future<void> setLogin(String staffId, String? userId) async {
    await Api.instance.client.put('$_p/staff/$staffId/login', body: {'userId': userId});
  }

  Future<PayrollListing> list() async {
    final raw = await Api.instance.client.get('$_p/staff');
    return PayrollListing.fromJson(_map(raw));
  }

  Future<PayrollDetail> detail(String id) async =>
      PayrollDetail.fromJson(_map(await Api.instance.client.get('$_p/staff/$id')));

  /// [joinedOn] is yyyy-MM-dd; the salary counts from that day.
  Future<PayrollDetail> create({
    required String name,
    String mobile = '',
    String role = '',
    required String joinedOn,
    required int monthlySalaryPaise,
    String note = '',
  }) async {
    final raw = await Api.instance.client.post('$_p/staff', body: {
      'name': name.trim(),
      'mobile': mobile.trim(),
      'role': role.trim(),
      'joinedOn': joinedOn,
      'monthlySalaryPaise': monthlySalaryPaise,
      'note': note.trim(),
    });
    return PayrollDetail.fromJson(_map(raw));
  }

  /// Replaces the worker's details. [leftOn] set = left on that day (switched
  /// off); null = still working.
  Future<PayrollDetail> update(
    String id, {
    required String name,
    String mobile = '',
    String role = '',
    required String joinedOn,
    String? leftOn,
    String note = '',
  }) async {
    final raw = await Api.instance.client.put('$_p/staff/$id', body: {
      'name': name.trim(),
      'mobile': mobile.trim(),
      'role': role.trim(),
      'joinedOn': joinedOn,
      'leftOn': leftOn,
      'note': note.trim(),
    });
    return PayrollDetail.fromJson(_map(raw));
  }

  /// A new monthly salary from [effectiveFrom] (yyyy-MM-dd) on.
  Future<PayrollDetail> setSalary(String id, int monthlySalaryPaise, String effectiveFrom) async {
    final raw = await Api.instance.client.post('$_p/staff/$id/salary',
        body: {'monthlySalaryPaise': monthlySalaryPaise, 'effectiveFrom': effectiveFrom});
    return PayrollDetail.fromJson(_map(raw));
  }

  /// [month] is yyyy-MM; null = this month.
  Future<PayrollCalendar> attendance(String id, {String? month}) async {
    final raw = await Api.instance.client
        .get('$_p/staff/$id/attendance', query: {if (month != null) 'month': month});
    return PayrollCalendar.fromJson(_map(raw));
  }

  /// Marks [from]..[to] (both included; [to] null = one day) ABSENT or
  /// HALF_DAY. Returns the calendar of the month of [from].
  Future<PayrollCalendar> markAbsent(String id,
      {required String from, String? to, String kind = 'ABSENT', String note = ''}) async {
    final raw = await Api.instance.client.post('$_p/staff/$id/absences', body: {
      'from': from,
      if (to != null) 'to': to,
      'kind': kind,
      if (note.trim().isNotEmpty) 'note': note.trim(),
    });
    return PayrollCalendar.fromJson(_map(raw));
  }

  /// Clears the marks of [from]..[to]: present again.
  Future<PayrollCalendar> markPresent(String id, {required String from, String? to}) async {
    final raw = await Api.instance.client
        .post('$_p/staff/$id/present', body: {'from': from, if (to != null) 'to': to});
    return PayrollCalendar.fromJson(_map(raw));
  }

  /// [month] is yyyy-MM; null = this month.
  Future<PayrollRegister> register({String? month}) async {
    final raw = await Api.instance.client
        .get('$_p/register', query: {if (month != null) 'month': month});
    return PayrollRegister.fromJson(_map(raw));
  }
}

Map<String, dynamic> _map(dynamic raw) => Map<String, dynamic>.from(raw as Map);
int _int(dynamic v) => (v as num?)?.toInt() ?? 0;
String _s(dynamic v) => v?.toString() ?? '';
List<Map<String, dynamic>> _list(dynamic v) =>
    [for (final x in (v as List? ?? const [])) Map<String, dynamic>.from(x as Map)];

/// One month of a worker. [credited] = the month's salary is owed (month over
/// or the worker left); otherwise [earnedPaise] is this month's estimate.
class PayrollMonth {
  final String month;
  final int daysInMonth;
  final int employedDays;
  final int presentDays;
  final int absentDays;
  final int halfDays;
  final int earnedPaise;
  final bool credited;
  final int paidPaise;
  final int balancePaise;

  PayrollMonth.fromJson(Map<String, dynamic> j)
      : month = _s(j['month']),
        daysInMonth = _int(j['daysInMonth']),
        employedDays = _int(j['employedDays']),
        presentDays = _int(j['presentDays']),
        absentDays = _int(j['absentDays']),
        halfDays = _int(j['halfDays']),
        earnedPaise = _int(j['earnedPaise']),
        credited = j['credited'] as bool? ?? false,
        paidPaise = _int(j['paidPaise']),
        balancePaise = _int(j['balancePaise']);
}

/// A worker with what they are owed: [payablePaise] > 0 to pay, < 0 paid in
/// advance (used up by the next months).
class PayrollStaff {
  final String id;
  final String name;
  final String mobile;
  final String role;
  final String joinedOn;
  final String? leftOn;
  final bool active;
  final String note;
  final int monthlySalaryPaise;
  final int creditedPaise;
  final int paidPaise;
  final int payablePaise;
  final PayrollMonth? thisMonth;

  PayrollStaff.fromJson(Map<String, dynamic> j)
      : id = _s(j['id']),
        name = _s(j['name']),
        mobile = _s(j['mobile']),
        role = _s(j['role']),
        joinedOn = _s(j['joinedOn']),
        leftOn = j['leftOn']?.toString(),
        active = j['active'] as bool? ?? true,
        note = _s(j['note']),
        monthlySalaryPaise = _int(j['monthlySalaryPaise']),
        creditedPaise = _int(j['creditedPaise']),
        paidPaise = _int(j['paidPaise']),
        payablePaise = _int(j['payablePaise']),
        thisMonth = j['thisMonth'] is Map ? PayrollMonth.fromJson(_map(j['thisMonth'])) : null;
}

class PayrollListing {
  final List<PayrollStaff> staff;
  final int activeCount;
  final int totalMonthlyPaise;
  final int totalPayablePaise;

  PayrollListing.fromJson(Map<String, dynamic> j)
      : staff = [for (final x in _list(j['staff'])) PayrollStaff.fromJson(x)],
        activeCount = _int(j['activeCount']),
        totalMonthlyPaise = _int(j['totalMonthlyPaise']),
        totalPayablePaise = _int(j['totalPayablePaise']);
}

class PayrollSalary {
  final int monthlyPaise;
  final String effectiveFrom;

  PayrollSalary.fromJson(Map<String, dynamic> j)
      : monthlyPaise = _int(j['monthlyPaise']),
        effectiveFrom = _s(j['effectiveFrom']);
}

/// A salary payment (an expense); [voidedAt] set = cancelled.
class PayrollPayment {
  final String expenseId;
  final String paidAt;
  final int amountPaise;
  final String accountName;
  final String accountKind;
  final String reference;
  final String note;
  final String? voidedAt;

  bool get cancelled => voidedAt != null;

  PayrollPayment.fromJson(Map<String, dynamic> j)
      : expenseId = _s(j['expenseId']),
        paidAt = _s(j['paidAt']),
        amountPaise = _int(j['amountPaise']),
        accountName = _s(j['accountName']),
        accountKind = _s(j['accountKind']),
        reference = _s(j['reference']),
        note = _s(j['note']),
        voidedAt = j['voidedAt']?.toString();
}

/// A worker with salary history, months newest first and payments newest
/// first.
class PayrollDetail {
  final PayrollStaff staff;
  final List<PayrollSalary> salaries;
  final List<PayrollMonth> months;
  final List<PayrollPayment> payments;

  PayrollDetail.fromJson(Map<String, dynamic> j)
      : staff = PayrollStaff.fromJson(_map(j['staff'])),
        salaries = [for (final x in _list(j['salaries'])) PayrollSalary.fromJson(x)],
        months = [for (final x in _list(j['months'])) PayrollMonth.fromJson(x)],
        payments = [for (final x in _list(j['payments'])) PayrollPayment.fromJson(x)];
}

/// One day: PRESENT, ABSENT, HALF_DAY or NOT_EMPLOYED.
class PayrollDay {
  final String day;
  final String status;
  final String note;

  PayrollDay.fromJson(Map<String, dynamic> j)
      : day = _s(j['day']),
        status = _s(j['status']),
        note = _s(j['note']);
}

class PayrollCalendar {
  final String month;
  final String today;
  final List<PayrollDay> days;
  final PayrollMonth summary;

  PayrollCalendar.fromJson(Map<String, dynamic> j)
      : month = _s(j['month']),
        today = _s(j['today']),
        days = [for (final x in _list(j['days'])) PayrollDay.fromJson(x)],
        summary = PayrollMonth.fromJson(_map(j['summary']));
}

/// One worker's line in the register: a code per day — P present, A absent,
/// H half day, - not employed that day.
class PayrollRegisterRow {
  final String staffId;
  final String name;
  final String role;
  final bool active;
  final List<String> days;
  final int presentDays;
  final int absentDays;
  final int halfDays;
  final int earnedPaise;

  PayrollRegisterRow.fromJson(Map<String, dynamic> j)
      : staffId = _s(j['staffId']),
        name = _s(j['name']),
        role = _s(j['role']),
        active = j['active'] as bool? ?? true,
        days = [for (final x in (j['days'] as List? ?? const [])) x.toString()],
        presentDays = _int(j['presentDays']),
        absentDays = _int(j['absentDays']),
        halfDays = _int(j['halfDays']),
        earnedPaise = _int(j['earnedPaise']);
}

class PayrollRegister {
  final String month;
  final int daysInMonth;
  final String today;
  final List<PayrollRegisterRow> rows;
  final int presentDays;
  final int absentDays;
  final int halfDays;
  final int earnedPaise;

  PayrollRegister.fromJson(Map<String, dynamic> j)
      : month = _s(j['month']),
        daysInMonth = _int(j['daysInMonth']),
        today = _s(j['today']),
        rows = [for (final x in _list(j['rows'])) PayrollRegisterRow.fromJson(x)],
        presentDays = _int(j['presentDays']),
        absentDays = _int(j['absentDays']),
        halfDays = _int(j['halfDays']),
        earnedPaise = _int(j['earnedPaise']);
}
