import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
import '../../data/ist.dart';
import '../../data/stock_text.dart';
import '../../nav/nav.dart';
import '../../provider/state_scope.dart';
import '../../state/gu_strings.dart';
import '../../widgets/buttons.dart';
import '../../theme/app_colors.dart';
import '../../widgets/report_download.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/panels.dart';
import 'admin_labels_common.dart' show labelText;
import 'admin_purchases_common.dart' show pDate, pickYmd, ymd;
import 'admin_stock_lots_common.dart' show editLotBatch;
import 'admin_stock_remove.dart' show removeStockRoute;

/// `#/admin/expiry-report` — stock still on the shelf by expiry day. Quick
/// filters (expired, today, tomorrow, this week, next week, 30 days), one
/// particular day, or any range. Sold stock is not listed: the server counts
/// only what is left of each purchase lot.
class AdminExpiryReportScreen extends StatefulWidget {
  const AdminExpiryReportScreen({super.key});

  @override
  State<AdminExpiryReportScreen> createState() => _AdminExpiryReportScreenState();
}

class _AdminExpiryReportScreenState extends State<AdminExpiryReportScreen> {
  late DateTime _today;
  late String _from;
  late String _to;
  String _quick = 'week';
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;
  String _search = '';

  @override
  void initState() {
    super.initState();
    final n = istNow();
    _today = DateTime(n.year, n.month, n.day);
    _applyQuick('week');
  }

  /// Sets [_from] and [_to] for a quick filter and loads.
  void _applyQuick(String q) {
    final t = _today;
    DateTime f, e;
    switch (q) {
      case 'expired':
        f = DateTime(t.year - 5, t.month, t.day);
        e = t.subtract(const Duration(days: 1));
      case 'today':
        f = t;
        e = t;
      case 'tomorrow':
        f = t.add(const Duration(days: 1));
        e = f;
      case 'week': // today to the end of this week (Sunday)
        f = t;
        e = t.add(Duration(days: 7 - t.weekday));
      case 'nextweek': // next Monday to next Sunday
        f = t.add(Duration(days: 8 - t.weekday));
        e = f.add(const Duration(days: 6));
      case 'month':
        f = t;
        e = t.add(const Duration(days: 30));
      default:
        return;
    }
    _quick = q;
    _from = ymd(f);
    _to = ymd(e);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = await Api.instance.client.get('/admin/reports/expiry', query: {'from': _from, 'to': _to});
      if (!mounted) return;
      setState(() {
        _data = Map<String, dynamic>.from(raw as Map);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.message : gt('Could not load');
      });
    }
  }

  Future<void> _pickDay() async {
    final d = await pickYmd(context, _from);
    if (d == null) return;
    _quick = 'day';
    _from = d;
    _to = d;
    _load();
  }

  Future<void> _pickRange(bool start) async {
    final d = await pickYmd(context, start ? _from : _to);
    if (d == null) return;
    _quick = 'range';
    if (start) {
      _from = d;
      if (_to.compareTo(d) < 0) _to = d;
    } else {
      _to = d;
      if (_from.compareTo(d) > 0) _from = d;
    }
    _load();
  }

  static String _rs(num paise) {
    final r = (paise / 100).round();
    final s = r.abs().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+\d$)'), (m) => '${m[1]},');
    return '${r < 0 ? '-' : ''}₹$s';
  }

  String _left(int d) {
    if (d < 0) return '${gt('Expired')} ${-d} ${gt(d == -1 ? 'day ago' : 'days ago')}';
    if (d == 0) return gt('Expires today');
    if (d == 1) return gt('Expires tomorrow');
    return '$d ${gt('days left')}';
  }

  Color _tone(int d) => d < 0
      ? AppColors.red
      : d <= 3
          ? const Color(0xFFC2410C)
          : d <= 7
              ? const Color(0xFFB7791F)
              : AppColors.green;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
            title: gt('Expiry report'),
            sub: gt('Stock on the shelf by expiry date · sold stock is not listed'),
            bell: false,
            onBack: () => go('/admin/more'),
          ),
          ScreenScroll(
            bottom: 32,
            onRefresh: _load,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CardPanel(
                title: gt('Show'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final q in const [
                      ('expired', 'Already expired'),
                      ('today', 'Today'),
                      ('tomorrow', 'Tomorrow'),
                      ('week', 'This week'),
                      ('nextweek', 'Next week'),
                      ('month', 'Next 30 days'),
                    ])
                      AppChip(gt(q.$2), small: true, selected: _quick == q.$1, onTap: () => _applyQuick(q.$1)),
                    AppChip(gt('One day…'), small: true, selected: _quick == 'day', onTap: _pickDay),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: _dateBox(gt('From'), _from, () => _pickRange(true))),
                    const SizedBox(width: 10),
                    Expanded(child: _dateBox(gt('To'), _to, () => _pickRange(false))),
                  ]),
                  const SizedBox(height: 10),
                  TextField(
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search, size: 18),
                      hintText: gt('Search product, batch or supplier'),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
                  ),
                  const SizedBox(height: 12),
                  ReportDownloadButtons(
                      path: '/admin/reports/expiry/export', query: {'from': _from, 'to': _to}, fileName: 'EXPIRY_${_from}_$_to'),
                ]),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                Text(_error!, style: labelText(13, FontWeight.w700, AppColors.red))
              else if (_data != null)
                ..._body(_data!),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _dateBox(String label, String ymdValue, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            const Icon(Icons.calendar_today, size: 15, color: AppColors.ink3),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: labelText(11, FontWeight.w700, AppColors.ink3)),
                Text(pDate(ymdValue), style: labelText(13.5, FontWeight.w800)),
              ]),
            ),
          ]),
        ),
      );

  bool _match(Map l) {
    if (_search.isEmpty) return true;
    return [l['name'], l['batchNo'], l['supplierName'], l['invoiceNo']].any((v) => '${v ?? ''}'.toLowerCase().contains(_search));
  }

  List<Widget> _body(Map<String, dynamic> d) {
    final days = [
      for (final day in (d['days'] as List? ?? const []))
        () {
          final m = Map<String, dynamic>.from(day as Map);
          m['items'] = [for (final l in (m['items'] as List)) Map<String, dynamic>.from(l as Map)].where(_match).toList();
          return m;
        }(),
    ].where((m) => (m['items'] as List).isNotEmpty).toList();
    var lots = 0, value = 0;
    final qty = StockSum();
    for (final m in days) {
      for (final l in m['items'] as List) {
        lots++;
        qty.addQty((l['qty'] as num).toInt(), l['weighedUnit'] as String?);
        value += (l['valuePaise'] as num).toInt();
      }
    }
    return [
      CardPanel(
        child: Row(children: [
          _stat(gt('Batches'), '$lots'),
          _stat(gt('Units'), qty.text()),
          _stat(gt('Value at cost'), _rs(value)),
          _stat(gt('Days'), '${days.length}'),
        ]),
      ),
      if (d['truncated'] == true)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(gt('Only the first 3000 batches are shown. Choose a shorter range to see all.'),
              style: labelText(12.5, FontWeight.w700, AppColors.red)),
        ),
      const SizedBox(height: 12),
      if (days.isEmpty)
        CardPanel(
          child: Text(gt('No stock expires in these days.'), style: labelText(13.5, FontWeight.w700, AppColors.ink3)),
        )
      else
        for (final m in days) ...[_dayCard(m), const SizedBox(height: 10)],
    ];
  }

  Widget _stat(String label, String value) => Expanded(
        child: Column(children: [
          Text(value, style: labelText(17, FontWeight.w900)),
          const SizedBox(height: 2),
          Text(label, style: labelText(11.5, FontWeight.w700, AppColors.ink3), textAlign: TextAlign.center),
        ]),
      );

  Widget _dayCard(Map<String, dynamic> m) {
    final left = (m['daysLeft'] as num).toInt();
    final items = m['items'] as List;
    final qty = StockSum();
    for (final l in items) {
      qty.addQty(((l as Map)['qty'] as num).toInt(), l['weighedUnit'] as String?);
    }
    final value = items.fold<int>(0, (a, l) => a + ((l as Map)['valuePaise'] as num).toInt());
    final tone = _tone(left);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: tone, width: 5), top: const BorderSide(color: AppColors.line),
            right: const BorderSide(color: AppColors.line), bottom: const BorderSide(color: AppColors.line)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(pDate('${m['date']}'), style: labelText(15, FontWeight.w900)),
              Text(_left(left), style: labelText(12.5, FontWeight.w800, tone)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(qty.grams == 0 ? '${qty.text()} ${gt('units')}' : qty.text(), style: labelText(13, FontWeight.w800)),
            Text(_rs(value), style: labelText(12, FontWeight.w700, AppColors.ink3)),
          ]),
        ]),
        const Divider(height: 14),
        for (final l in items) _lotRow(l as Map, '${m['date']}'),
      ]),
    );
  }

  Widget _lotRow(Map l, String day) {
    final pack = '${l['packSize'] ?? ''}';
    final batch = '${l['batchNo'] ?? ''}';
    final supplier = '${l['supplierName'] ?? ''}';
    final invoice = '${l['invoiceNo'] ?? ''}';
    final bought = l['purchaseDate'] == null ? '' : pDate('${l['purchaseDate']}');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${l['name']}${pack.isEmpty ? '' : ' · $pack'}', style: labelText(13.5, FontWeight.w800)),
            Text('${gt('Batch')}: ${batch.isEmpty ? gt('not entered') : batch}',
                style: labelText(12.5, FontWeight.w800, batch.isEmpty ? const Color(0xFFB7791F) : AppColors.ink)),
            Text(
                [
                  if (bought.isNotEmpty) '${gt('Bought')} $bought',
                  if (supplier.isNotEmpty) supplier,
                  if (invoice.isNotEmpty) '${gt('Inv.')} $invoice',
                ].join(' · '),
                style: labelText(11.5, FontWeight.w600, AppColors.ink3)),
            if (StateScope.of(context).can('STOCK'))
              Wrap(spacing: 18, children: [
                AppLink(batch.isEmpty ? 'Add batch no.' : 'Change batch or expiry', onTap: () async {
                  if (await editLotBatch(context, lotId: '${l['lotId']}', name: '${l['name']}', batchNo: batch, expiryDate: day)) _load();
                }),
                AppLink('Remove damaged or expired stock', onTap: () => go(removeStockRoute('${l['productId']}', '${l['lotId']}'))),
              ]),
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${stockText((l['qty'] as num).toInt(), weighed: l['weighedUnit'] != null, unit: '${l['weighedUnit'] ?? ''}')} ${gt('left')}', style: labelText(13.5, FontWeight.w900)),
          Text(_rs(l['valuePaise'] as num), style: labelText(11.5, FontWeight.w700, AppColors.ink3)),
        ]),
      ]),
    );
  }
}
