import 'api_service.dart';
import 'bank_dto.dart' show MoneyAccount;

int _i(dynamic v) => (v as num?)?.toInt() ?? 0;
String _s(dynamic v) => v?.toString() ?? '';
List<Map<String, dynamic>> _l(dynamic v) =>
    [for (final e in (v as List? ?? const [])) Map<String, dynamic>.from(e as Map)];

/// A customer or supplier account. [balancePaise] above zero: the party has to
/// pay the shop (Debtor); below zero: the shop has to pay the party (Creditor).
class Party {
  final String type, id, name, mobile, address, gstin, standing;
  final bool unregistered;
  final int balancePaise, amountPaise, pendingPaise, advancePaise;

  Party.fromJson(Map<String, dynamic> j)
      : type = _s(j['type']),
        id = _s(j['id']),
        name = _s(j['name']),
        mobile = _s(j['mobile']),
        address = _s(j['address']),
        gstin = _s(j['gstin']),
        standing = _s(j['standing']),
        unregistered = j['unregistered'] == true,
        balancePaise = _i(j['balancePaise']),
        amountPaise = _i(j['amountPaise']),
        pendingPaise = _i(j['pendingPaise']),
        advancePaise = _i(j['advancePaise']);

  bool get customer => type == 'CUSTOMER';
  bool get debtor => balancePaise > 0;
  bool get creditor => balancePaise < 0;
}

class PartyTotals {
  final int debtorPaise, debtors, creditorPaise, creditors;
  PartyTotals.fromJson(Map<String, dynamic> j)
      : debtorPaise = _i(j['debtorPaise']),
        debtors = _i(j['debtors']),
        creditorPaise = _i(j['creditorPaise']),
        creditors = _i(j['creditors']);
}

/// One line of an account: [debitPaise] raises what the party has to pay.
class PartyLedgerRow {
  final String date, kind, refId, refNo, mode, note;
  final int debitPaise, creditPaise, balancePaise;
  PartyLedgerRow.fromJson(Map<String, dynamic> j)
      : date = _s(j['date']),
        kind = _s(j['kind']),
        refId = _s(j['refId']),
        refNo = _s(j['refNo']),
        mode = _s(j['mode']),
        note = _s(j['note']),
        debitPaise = _i(j['debitPaise']),
        creditPaise = _i(j['creditPaise']),
        balancePaise = _i(j['balancePaise']);
}

class PartyLedger {
  final Party party;
  final String from, to;
  final int openingPaise, debitPaise, creditPaise, closingPaise;
  final List<PartyLedgerRow> rows;
  final bool cut;
  PartyLedger.fromJson(Map<String, dynamic> j)
      : party = Party.fromJson(Map<String, dynamic>.from(j['party'] as Map)),
        from = _s(j['from']),
        to = _s(j['to']),
        openingPaise = _i(j['openingPaise']),
        debitPaise = _i(j['debitPaise']),
        creditPaise = _i(j['creditPaise']),
        closingPaise = _i(j['closingPaise']),
        rows = [for (final r in _l(j['rows'])) PartyLedgerRow.fromJson(r)],
        cut = j['cut'] == true;
}

class PartyBill {
  final String partyType, partyId, partyName, partyMobile, billId, billNo, date;
  final String? dueDate;
  final int totalPaise, pendingPaise;
  PartyBill.fromJson(Map<String, dynamic> j)
      : partyType = _s(j['partyType']),
        partyId = _s(j['partyId']),
        partyName = _s(j['partyName']),
        partyMobile = _s(j['partyMobile']),
        billId = _s(j['billId']),
        billNo = _s(j['billNo']),
        date = _s(j['date']),
        dueDate = j['dueDate']?.toString(),
        totalPaise = _i(j['totalPaise']),
        pendingPaise = _i(j['pendingPaise']);
}

/// A receipt (`IN`) or payment (`OUT`) voucher with the bills it paid.
class PartyVoucher {
  final String id, voucherNo, direction, mode, reference, accountName, note, at, cancelledBy, cancelReason, createdBy;
  final int amountPaise, onAccountPaise;
  final bool cancelled, reversal;
  final List<({String billNo, int amountPaise})> bills;
  final Party party;

  factory PartyVoucher.fromJson(Map<String, dynamic> j) =>
      PartyVoucher._(Map<String, dynamic>.from(j['voucher'] as Map), j);

  PartyVoucher._(Map<String, dynamic> v, Map<String, dynamic> j)
      : id = _s(v['id']),
        voucherNo = _s(v['voucherNo']),
        direction = _s(v['direction']),
        mode = _s(v['mode']),
        reference = _s(v['reference']),
        accountName = _s(v['accountName']),
        note = _s(v['note']),
        at = _s(v['at']),
        cancelledBy = _s(v['cancelledBy']),
        cancelReason = _s(v['cancelReason']),
        createdBy = _s(v['createdBy']),
        amountPaise = _i(v['amountPaise']),
        cancelled = v['cancelledAt'] != null,
        reversal = v['reversalOf'] != null,
        onAccountPaise = _i(j['onAccountPaise']),
        bills = [for (final b in _l(j['bills'])) (billNo: _s(b['billNo']), amountPaise: _i(b['amountPaise']))],
        party = Party.fromJson(Map<String, dynamic>.from(j['party'] as Map));

  bool get received => direction == 'IN';
}

class PartyMovement {
  final String at, direction, partyType, partyName, refNo, source, mode, byName;
  final int amountPaise;
  final bool cancelled;
  PartyMovement.fromJson(Map<String, dynamic> j)
      : at = _s(j['at']),
        direction = _s(j['direction']),
        partyType = _s(j['partyType']),
        partyName = _s(j['partyName']),
        refNo = _s(j['refNo']),
        source = _s(j['source']),
        mode = _s(j['mode']),
        byName = _s(j['byName']),
        amountPaise = _i(j['amountPaise']),
        cancelled = j['cancelled'] == true;
}

class PartyDaily {
  final int receivedPaise, paidPaise;
  final List<PartyMovement> rows;
  final List<({String mode, int receivedPaise, int paidPaise})> byMode;
  final bool cut;
  PartyDaily.fromJson(Map<String, dynamic> j)
      : receivedPaise = _i(j['receivedPaise']),
        paidPaise = _i(j['paidPaise']),
        rows = [for (final r in _l(j['rows'])) PartyMovement.fromJson(r)],
        byMode = [
          for (final m in _l(j['byMode']))
            (mode: _s(m['mode']), receivedPaise: _i(m['receivedPaise']), paidPaise: _i(m['paidPaise']))
        ],
        cut = j['cut'] == true;
}

/// The money accounts (without balances) and shop rules counter staff need on
/// the purchase, expense and account forms (`GET /admin/parties/setup`).
class StaffSetup {
  final List<MoneyAccount> accounts;
  final String stateCode, gstMode;
  final bool expiryRequired, sellingPriceRequired, supplierDetailsRequired;
  StaffSetup.fromJson(Map<String, dynamic> j)
      : accounts = [for (final a in _l(j['accounts'])) MoneyAccount.fromJson(a)],
        stateCode = _s(j['stateCode']).trim(),
        gstMode = _s(j['gstMode']).toUpperCase(),
        expiryRequired = j['expiryRequired'] == true,
        sellingPriceRequired = j['sellingPriceRequired'] != false,
        supplierDetailsRequired = j['supplierDetailsRequired'] != false;
}

/// Customer and supplier accounts (`/admin/parties`), for ADMIN and CASHIER.
/// Paying out, opening balances, corrections and cancelling need the admin.
class PartyApi {
  PartyApi._();
  static final PartyApi instance = PartyApi._();

  static const _p = '/admin/parties';

  Future<Map<String, dynamic>> _get(String path, [Map<String, String>? q]) async =>
      Map<String, dynamic>.from(await Api.instance.client.get(path, query: q) as Map);

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body, [String? key]) async =>
      Map<String, dynamic>.from(await Api.instance.client
          .post(path, body: body, headers: key == null ? null : {'Idempotency-Key': key}) as Map);

  Future<StaffSetup> setup() async => StaffSetup.fromJson(await _get('$_p/setup'));

  /// [standing]: DEBTOR, CREDITOR, ADVANCE or null for every account.
  Future<({List<Party> items, bool hasMore})> list(
      {String? type, String? standing, String q = '', int page = 0, int size = 30}) async {
    final j = await _get(_p, {
      if (type != null) 'type': type,
      if (standing != null) 'standing': standing,
      if (q.trim().isNotEmpty) 'q': q.trim(),
      'page': '$page',
      'size': '$size',
    });
    final items = [for (final e in _l(j['items'])) Party.fromJson(e)];
    final more = j['hasMore'] is bool ? j['hasMore'] as bool : (page + 1) * size < _i(j['total']);
    return (items: items, hasMore: more);
  }

  Future<PartyTotals> totals([String? type]) async =>
      PartyTotals.fromJson(await _get('$_p/totals', {if (type != null) 'type': type}));

  Future<Party> get(String type, String id) async => Party.fromJson(await _get('$_p/$type/$id'));

  Future<Party> create(String type, Map<String, dynamic> body, String key) async =>
      Party.fromJson(await _post('$_p/$type', body, key));

  Future<Party> updateCustomer(String id, String name, String address) async => Party.fromJson(
      Map<String, dynamic>.from(await Api.instance.client
          .put('$_p/CUSTOMER/$id', body: {'name': name, 'address': address}) as Map));

  Future<PartyLedger> ledger(String type, String id, {String? from, String? to}) async =>
      PartyLedger.fromJson(await _get('$_p/$type/$id/ledger',
          {if (from != null) 'from': from, if (to != null) 'to': to}));

  /// Pending bills of one party, or of every party when [id] is null.
  Future<List<PartyBill>> pending({String? type, String? id}) async {
    final raw = await Api.instance.client.get(
        id == null ? '$_p/pending-bills' : '$_p/$type/$id/pending-bills',
        query: {if (id == null && type != null) 'type': type});
    return [for (final e in _l(raw)) PartyBill.fromJson(e)];
  }

  Future<PartyDaily> daily(String from, String to) async =>
      PartyDaily.fromJson(await _get('$_p/daily', {'from': from, 'to': to}));

  Future<Party> opening(Party p, int paise, String side) async =>
      Party.fromJson(await _post('$_p/${p.type}/${p.id}/opening', {'amountPaise': paise, 'side': side}));

  Future<Party> adjust(Party p, int paise, String side, String reason, String key) async => Party.fromJson(
      await _post('$_p/${p.type}/${p.id}/adjust', {'amountPaise': paise, 'side': side, 'reason': reason}, key));

  Future<PartyVoucher> record(Map<String, dynamic> body, String key) async =>
      PartyVoucher.fromJson(await _post('$_p/vouchers', body, key));

  Future<PartyVoucher> voucher(String id) async => PartyVoucher.fromJson(await _get('$_p/vouchers/$id'));

  Future<String> voucherText(String id, int width) async =>
      _s((await _get('$_p/vouchers/$id/receipt', {'width': '$width'}))['text']);

  Future<PartyVoucher> cancel(String id, String reason) async =>
      PartyVoucher.fromJson(await _post('$_p/vouchers/$id/cancel', {'reason': reason}));
}
