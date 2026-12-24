import '../../widgets/report_download.dart';
import '../../widgets/h_scroll.dart';
import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/sales_register_api.dart';
import '../../data/ist.dart';
import '../../nav/nav.dart';
import '../../state/app_state.dart' show money;
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/panels.dart';
import '../../widgets/sheet.dart';

// ---------------------------------------------------------------------------
// helpers
// ---------------------------------------------------------------------------

/// ₹ with paise, e.g. ₹12,500.50 (a minus sign for negatives).
String _rs(int paise) => money(paise / 100);

String _pct(double? v) => v == null ? '—' : '${v.toStringAsFixed(1)}%';

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _dmy(String ymd) {
  final p = ymd.split('-');
  return p.length == 3 ? '${p[2]}-${p[1]}-${p[0]}' : ymd;
}

String _time(DateTime? t) {
  if (t == null) return '';
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '${t.day.toString().padLeft(2, '0')}-${t.month.toString().padLeft(2, '0')} '
      '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'am' : 'pm'}';
}

/// Pieces, or kg from grams when weighed.
String _qty(int q, bool weighed) {
  if (!weighed) return '$q';
  final kg = q / 1000;
  return '${kg.toStringAsFixed(kg == kg.roundToDouble() ? 0 : 3).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')} kg';
}

DateTime _today() {
  final n = istNow();
  return DateTime(n.year, n.month, n.day);
}

TextStyle _t(double size, FontWeight w, Color c) =>
    TextStyle(fontFamily: AppTheme.uiFont, fontSize: size, fontWeight: w, color: c, height: 1.35);

Color _profitColor(int? p) => p == null ? AppColors.ink3 : (p < 0 ? AppColors.red3 : AppColors.green);

String _sourceLabel(String s) => s == 'POS' ? gt('Counter') : gt('App');

/// Payment columns: cash (and cash on delivery), online (UPI and paid online),
/// card and credit (udhar).
const _cash = {'CASH', 'COD'};
const _online = {'UPI', 'ONLINE'};
const _card = {'CARD'};
const _credit = {'CREDIT'};

DataTable _table(List<DataColumn> columns, List<DataRow> rows) => DataTable(
      headingTextStyle: _t(12, FontWeight.w800, AppColors.ink2),
      dataTextStyle: _t(12.5, FontWeight.w600, AppColors.ink),
      columnSpacing: 12,
      horizontalMargin: 8,
      headingRowHeight: 38,
      dataRowMinHeight: 40,
      dataRowMaxHeight: 54,
      showCheckboxColumn: false,
      columns: columns,
      rows: rows,
    );

DataColumn _col(String label, {bool numeric = true}) => DataColumn(label: Text(gt(label)), numeric: numeric);

DataCell _money(int paise, {Color? color, bool bold = false}) => DataCell(Text(paise == 0 ? '—' : _rs(paise),
    style: _t(12.5, bold ? FontWeight.w800 : FontWeight.w600, color ?? AppColors.ink)));

DataCell _profit(int? p) =>
    DataCell(Text(p == null ? gt('cost unknown') : _rs(p), style: _t(12.5, FontWeight.w800, _profitColor(p))));

DataCell _percent(double? v, int? p) => DataCell(Text(_pct(v), style: _t(12.5, FontWeight.w800, _profitColor(p))));

/// Purchase cost: the amount, "unknown" when none of it is recorded, or the
/// recorded part plus "+ ?" when only some goods have a cost.
String _costText(int paise, bool complete) =>
    complete ? _rs(paise) : (paise == 0 ? gt('unknown') : '${_rs(paise)} + ?');

DataCell _costCell(int paise, bool complete) => DataCell(Text(_costText(paise, complete),
    style: _t(12.5, FontWeight.w600, complete ? AppColors.ink : AppColors.goldInk)));

Widget _scrollX(Widget child) => HScroll(child: child);

// ---------------------------------------------------------------------------
// #/admin/sales-register
// ---------------------------------------------------------------------------

/// `#/admin/sales-register?tab=bills|items&from=yyyy-MM-dd&to=yyyy-MM-dd&source=ALL|POS|ONLINE`
///
/// Bill wise: every bill with its amount, discount, GST, purchase cost,
/// cash / online / card / credit received, profit and profit %; tap a bill to
/// see the same item by item. Item wise: the same sales product by product,
/// grouped by category; tap a product to see the bills it was sold on.
class AdminSalesRegisterScreen extends StatefulWidget {
  final Map<String, String> query;
  const AdminSalesRegisterScreen({super.key, this.query = const {}});

  @override
  State<AdminSalesRegisterScreen> createState() => _AdminSalesRegisterScreenState();
}

class _AdminSalesRegisterScreenState extends State<AdminSalesRegisterScreen> {
  late String _tab;
  late String _from;
  late String _to;
  late String _source;

  SalesRegister? _reg;
  final List<SalesBill> _bills = [];
  SalesItemReport? _items;
  String? _error;
  bool _loading = false;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    final q = widget.query;
    final today = _ymd(_today());
    _tab = q['tab'] == 'items' ? 'items' : 'bills';
    _from = q['from'] ?? today;
    _to = q['to'] ?? _from;
    _source = const {'POS', 'ONLINE'}.contains(q['source']) ? q['source']! : 'ALL';
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_tab == 'bills') {
        final r = await SalesRegisterApi.instance.register(_from, _to, source: _source);
        if (!mounted) return;
        setState(() {
          _reg = r;
          _bills
            ..clear()
            ..addAll(r.bills);
        });
      } else {
        final r = await SalesRegisterApi.instance.items(_from, _to, source: _source);
        if (!mounted) return;
        setState(() => _items = r);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = gt('Could not load the report.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _more() async {
    final r = _reg;
    if (r == null || !r.hasMore || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final next = await SalesRegisterApi.instance.register(_from, _to, source: _source, page: r.page + 1);
      if (!mounted) return;
      setState(() {
        _reg = next;
        _bills.addAll(next.bills);
      });
    } catch (_) {
      // the button stays; the admin can try again
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _set({String? tab, String? from, String? to, String? source}) {
    setState(() {
      _tab = tab ?? _tab;
      _from = from ?? _from;
      _to = to ?? _to;
      _source = source ?? _source;
    });
    _load();
  }

  Future<void> _pickRange() async {
    final t = _today();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(t.year - 5),
      lastDate: t,
      initialDateRange: DateTimeRange(start: DateTime.parse(_from), end: DateTime.parse(_to)),
    );
    if (r == null) return;
    if (r.end.difference(r.start).inDays > 365) {
      if (mounted) {
        showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
                  content: Text(gt('Pick at most one year at a time.')),
                  actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(gt('OK')))],
                ));
      }
      return;
    }
    _set(from: _ymd(r.start), to: _ymd(r.end));
  }

  @override
  Widget build(BuildContext context) {
    final t = _today();
    final today = _ymd(t);
    final yesterday = _ymd(t.subtract(const Duration(days: 1)));
    final monthStart = _ymd(DateTime(t.year, t.month, 1));
    final preset = _from == today && _to == today
        ? 'today'
        : _from == yesterday && _to == yesterday
            ? 'yesterday'
            : _from == monthStart && _to == today
                ? 'month'
                : 'custom';
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
            title: gt('Sales register'),
            sub: gt('Bill wise and item wise sale, purchase cost and profit'),
            bell: false,
            onBack: () => go('/admin/reports'),
          ),
          ScreenScroll(
            onRefresh: _load,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                AppChip(gt('Bill wise'), selected: _tab == 'bills', onTap: () => _set(tab: 'bills')),
                AppChip(gt('Item wise'), selected: _tab == 'items', onTap: () => _set(tab: 'items')),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                AppChip(gt('Today'), small: true, selected: preset == 'today', onTap: () => _set(from: today, to: today)),
                AppChip(gt('Yesterday'), small: true, selected: preset == 'yesterday',
                    onTap: () => _set(from: yesterday, to: yesterday)),
                AppChip(gt('This month'), small: true, selected: preset == 'month',
                    onTap: () => _set(from: monthStart, to: today)),
                AppChip(
                    preset == 'custom'
                        ? (_from == _to ? _dmy(_from) : '${_dmy(_from)} – ${_dmy(_to)}')
                        : gt('Pick dates'),
                    small: true,
                    selected: preset == 'custom',
                    onTap: _pickRange),
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in const [('ALL', 'All sales'), ('POS', 'Counter bills'), ('ONLINE', 'App orders')])
                  AppChip(gt(s.$2), small: true, selected: _source == s.$1, onTap: () => _set(source: s.$1)),
              ]),
              const SizedBox(height: 6),
              Text(_from == _to ? _dmy(_from) : '${_dmy(_from)} – ${_dmy(_to)}',
                  style: _t(12.5, FontWeight.w700, AppColors.ink3)),
              const SizedBox(height: 8),
              ReportDownloadButtons(
                  path: _tab == 'bills' ? '/admin/reports/sales-register/export' : '/admin/reports/item-sales/export',
                  query: {'from': _from, 'to': _to, 'source': _source},
                  fileName: '${_tab == 'bills' ? 'SALES_REGISTER' : 'ITEM_SALES'}_${_from}_$_to'),
              const SizedBox(height: 10),
              if (_error != null)
                ErrorRetry(message: _error!, onRetry: _load)
              else if (_loading && (_tab == 'bills' ? _reg == null : _items == null))
                const SkeletonRows(rows: 6)
              else if (_tab == 'bills')
                _billsView()
              else
                _itemsView(),
              if (_loading) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator(minHeight: 2)),
            ]),
          ),
        ]),
      ),
    );
  }

  // ---------- bill wise ----------
  Widget _billsView() {
    final r = _reg;
    if (r == null) return const SizedBox.shrink();
    final tot = r.totals;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        _tile('ticket', '${tot.bills}', 'Total bills'),
        _tile('bag', '${tot.items}', 'Total items'),
        _tile('coin', _rs(tot.billPaise), 'Bill amount'),
        _tile('coin', _rs(tot.salePaise), 'Sale (no GST)'),
        _tile('box', _rs(tot.costPaise), 'Purchase cost'),
        _tile('chart', _rs(tot.profitPaise), 'Profit', color: _profitColor(tot.profitPaise)),
        _tile('percent', _pct(tot.profitPercent), 'Profit %', color: _profitColor(tot.profitPaise)),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        _tile('cash', _rs(tot.paid(_cash)), 'Cash'),
        _tile('card', _rs(tot.paid(_online)), 'Online'),
        _tile('card', _rs(tot.paid(_card)), 'Card'),
        if (tot.paid(_credit) > 0) _tile('coin', _rs(tot.paid(_credit)), 'Credit (udhar)'),
        _tile('percent', _rs(tot.discountPaise), 'Discount'),
        _tile('ticket', _rs(tot.gstPaise), 'GST'),
        if (tot.returnedPaise > 0) _tile('box', _rs(tot.returnedPaise), 'Returned'),
      ]),
      const SizedBox(height: 8),
      Hint(gt('Sale value and profit are without GST. Profit = sale value - purchase cost. Returns reduce their bill. Tap a bill to see it item by item.')),
      if (tot.billsCostUnknown > 0) ...[
        const SizedBox(height: 6),
        Hint('${tot.billsCostUnknown} ${gt('bills have goods with no purchase cost recorded (e.g. opening stock); their profit is not counted.')}',
            icon: 'info', color: AppColors.goldInk),
      ],
      const SizedBox(height: 10),
      if (_bills.isEmpty)
        EmptyState(icon: 'ticket', title: gt('No bills'), copy: gt('No sale in these days.'))
      else
        CardPanel(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: _scrollX(_table([
            _col('Bill no', numeric: false),
            _col('Time', numeric: false),
            _col('Source', numeric: false),
            _col('Bill amount'),
            _col('Discount'),
            _col('GST'),
            _col('Sale (no GST)'),
            _col('Purchase cost'),
            _col('Cash'),
            _col('Online'),
            _col('Card'),
            _col('Credit'),
            _col('Profit'),
            _col('Profit %'),
          ], [
            for (final b in _bills)
              DataRow(onSelectChanged: (_) => openSalesBill(context, b.source, b.id), cells: [
                DataCell(Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(b.billNo, style: _t(12.5, FontWeight.w800, AppColors.navy)),
                  if (b.returnedPaise > 0)
                    Text('${gt('Returned')} ${_rs(b.returnedPaise)}', style: _t(11, FontWeight.w800, AppColors.red3)),
                ])),
                DataCell(Text(_time(b.at))),
                DataCell(Text(_sourceLabel(b.source))),
                _money(b.billPaise, bold: true),
                _money(b.discountPaise),
                DataCell(Text(b.gstKnown ? (b.gstPaise == 0 ? '—' : _rs(b.gstPaise)) : gt('not recorded'))),
                _money(b.salePaise),
                _costCell(b.costPaise, b.costComplete),
                _money(b.paid(_cash)),
                _money(b.paid(_online)),
                _money(b.paid(_card)),
                _money(b.paid(_credit)),
                _profit(b.profitPaise),
                _percent(b.profitPercent, b.profitPaise),
              ]),
            DataRow(color: WidgetStatePropertyAll(AppColors.navyTint), cells: [
              DataCell(Text(gt('Total'), style: _t(12.5, FontWeight.w900, AppColors.navy))),
              DataCell(Text('${tot.bills} ${gt('bills')}', style: _t(12.5, FontWeight.w800, AppColors.ink))),
              const DataCell(Text('')),
              _money(tot.billPaise, bold: true),
              _money(tot.discountPaise, bold: true),
              _money(tot.gstPaise, bold: true),
              _money(tot.salePaise, bold: true),
              _money(tot.costPaise, bold: true),
              _money(tot.paid(_cash), bold: true),
              _money(tot.paid(_online), bold: true),
              _money(tot.paid(_card), bold: true),
              _money(tot.paid(_credit), bold: true),
              DataCell(Text(_rs(tot.profitPaise), style: _t(12.5, FontWeight.w900, _profitColor(tot.profitPaise)))),
              _percent(tot.profitPercent, tot.profitPaise),
            ]),
          ])),
        ),
        if (r.hasMore)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(gt('The Total row is for all bills of these days, also those not shown yet.'),
                style: _t(11.5, FontWeight.w600, AppColors.ink3)),
          ),
      if (r.hasMore) ...[
        const SizedBox(height: 10),
        AppButton(_loadingMore ? gt('Loading…') : gt('Show more bills'), variant: BtnVariant.secondary, onTap: _more),
      ],
    ]);
  }

  // ---------- item wise ----------
  Widget _itemsView() {
    final r = _items;
    if (r == null) return const SizedBox.shrink();
    final groups = <String, List<SalesItemRow>>{};
    for (final i in r.items) {
      groups.putIfAbsent(i.category.isEmpty ? gt('Other') : i.category, () => []).add(i);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        _tile('bag', '${r.items.length}', 'Products sold'),
        _tile('coin', _rs(r.valuePaise), 'Sale amount'),
        _tile('coin', _rs(r.salePaise), 'Sale (no GST)'),
        _tile('box', _rs(r.costPaise), 'Purchase cost'),
        _tile('chart', _rs(r.profitPaise), 'Profit', color: _profitColor(r.profitPaise)),
        _tile('percent', _pct(r.profitPercent), 'Profit %', color: _profitColor(r.profitPaise)),
      ]),
      const SizedBox(height: 8),
      Hint(gt('Grouped by category, best selling first. Profit is without GST. Tap a product to see the bills it was sold on.')),
      if (r.productsCostUnknown > 0) ...[
        const SizedBox(height: 6),
        Hint('${r.productsCostUnknown} ${gt('products have sales with no purchase cost recorded (e.g. opening stock); their profit is not counted.')}',
            icon: 'info', color: AppColors.goldInk),
      ],
      const SizedBox(height: 10),
      if (r.items.isEmpty)
        EmptyState(icon: 'box', title: gt('Nothing sold'), copy: gt('No sale in these days.'))
      else
        for (final g in groups.entries) ...[
          _categoryPanel(g.key, g.value),
          const SizedBox(height: 10),
        ],
    ]);
  }

  Widget _categoryPanel(String category, List<SalesItemRow> rows) {
    int sum(int Function(SalesItemRow) f) => rows.fold<int>(0, (a, x) => a + f(x));
    final known = rows.where((x) => x.profitPaise != null);
    final profit = known.fold<int>(0, (a, x) => a + x.profitPaise!);
    final saleKnown = known.fold<int>(0, (a, x) => a + x.salePaise);
    final pct = saleKnown > 0 ? (profit * 1000 / saleKnown).round() / 10 : null;
    return CardPanel(
      title: category,
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      child: _scrollX(_table([
        _col('Product', numeric: false),
        _col('Qty'),
        _col('Bills'),
        _col('Discount'),
        _col('Amount'),
        _col('GST'),
        _col('Sale (no GST)'),
        _col('Purchase cost'),
        _col('Profit'),
        _col('Profit %'),
      ], [
        for (final x in rows)
          DataRow(onSelectChanged: (_) => _openItem(x), cells: [
            DataCell(ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Text(x.name, style: _t(12.5, FontWeight.w800, AppColors.navy), overflow: TextOverflow.ellipsis))),
            DataCell(Text(_qty(x.qty, x.weighed))),
            DataCell(Text('${x.bills}')),
            _money(x.discountPaise),
            _money(x.valuePaise, bold: true),
            _money(x.gstPaise),
            _money(x.salePaise),
            _costCell(x.costPaise, x.costComplete),
            _profit(x.profitPaise),
            _percent(x.profitPercent, x.profitPaise),
          ]),
        DataRow(color: WidgetStatePropertyAll(AppColors.navyTint), cells: [
          DataCell(Text('${gt('Total')} · ${rows.length}', style: _t(12.5, FontWeight.w900, AppColors.navy))),
          const DataCell(Text('')),
          const DataCell(Text('')),
          _money(sum((x) => x.discountPaise), bold: true),
          _money(sum((x) => x.valuePaise), bold: true),
          _money(sum((x) => x.gstPaise), bold: true),
          _money(sum((x) => x.salePaise), bold: true),
          _money(sum((x) => x.costPaise), bold: true),
          DataCell(Text(_rs(profit), style: _t(12.5, FontWeight.w900, _profitColor(profit)))),
          _percent(pct, profit),
        ]),
      ])),
    );
  }

  Future<void> _openItem(SalesItemRow x) async {
    await showAppSheet<void>(
      context: context,
      title: x.name,
      sub: '${_from == _to ? _dmy(_from) : '${_dmy(_from)} – ${_dmy(_to)}'} · ${_qty(x.qty, x.weighed)} · ${x.bills} ${gt('bills')}',
      maxWidth: 1180,
      builder: (_) => _ItemBillsBody(productId: x.productId, from: _from, to: _to, source: _source),
    );
  }

  Widget _tile(String icon, String value, String label, {Color? color}) =>
      _SummaryTile(icon: icon, value: value, label: label, color: color);
}

/// A summary number. (The shared StatTile is an Expanded and only fits in a
/// Row; these tiles sit in a Wrap, so they keep their own width.)
class _SummaryTile extends StatelessWidget {
  final String icon;
  final String value;
  final String label;
  final Color? color;
  const _SummaryTile({required this.icon, required this.value, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 150,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        AppIcon(icon, size: 16, color: AppColors.navy, sw: 1.9),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, maxLines: 1, style: _t(15, FontWeight.w800, color ?? AppColors.ink)),
        ),
        Text(gt(label),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _t(10.5, FontWeight.w700, AppColors.ink3)),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// one bill, item by item
// ---------------------------------------------------------------------------

/// Opens a bill of the register item by item.
Future<void> openSalesBill(BuildContext context, String source, String id) {
  return showAppSheet<void>(
    context: context,
    title: gt('Bill item wise'),
    maxWidth: 1180,
    builder: (_) => _BillBody(source: source, id: id),
  );
}

class _BillBody extends StatefulWidget {
  final String source;
  final String id;
  const _BillBody({required this.source, required this.id});

  @override
  State<_BillBody> createState() => _BillBodyState();
}

class _BillBodyState extends State<_BillBody> {
  SalesBillDetail? _d;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await SalesRegisterApi.instance.bill(widget.source, widget.id);
      if (mounted) setState(() => _d = d);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = gt('Could not load the bill.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (_error != null) return Padding(padding: const EdgeInsets.all(16), child: ErrorRetry(message: _error!, onRetry: _load));
    if (d == null) return const Padding(padding: EdgeInsets.all(16), child: SkeletonRows(rows: 4));
    final b = d.bill;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('${b.billNo} · ${_sourceLabel(b.source)} · ${_time(b.at)}${b.customer.isEmpty ? '' : ' · ${b.customer}'}',
            style: _t(14, FontWeight.w800, AppColors.ink)),
        if (b.returnedPaise > 0)
          Text('${gt('Returned')} ${_rs(b.returnedPaise)}', style: _t(12.5, FontWeight.w800, AppColors.red3)),
        const SizedBox(height: 8),
        Wrap(spacing: 14, runSpacing: 4, children: [
          _kv('Bill amount', _rs(b.billPaise)),
          _kv('Discount', _rs(b.discountPaise)),
          _kv('GST', b.gstKnown ? _rs(b.gstPaise) : gt('not recorded')),
          _kv('Sale (no GST)', _rs(b.salePaise)),
          _kv('Purchase cost', _costText(b.costPaise, b.costComplete)),
          _kv('Profit', b.profitPaise == null ? gt('cost unknown') : '${_rs(b.profitPaise!)} (${_pct(b.profitPercent)})',
              color: _profitColor(b.profitPaise)),
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: 14, runSpacing: 4, children: [
          for (final p in b.payments) _kv(_modeLabel(p.mode), _rs(p.amountPaise)),
        ]),
        const SizedBox(height: 10),
        _scrollX(_table([
          _col('Item', numeric: false),
          _col('Qty'),
          _col('Rate'),
          _col('Discount'),
          _col('Amount'),
          _col('GST'),
          _col('Sale (no GST)'),
          _col('Purchase cost'),
          _col('Profit'),
          _col('Profit %'),
        ], [
          for (final x in d.lines)
            DataRow(cells: [
              DataCell(Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200),
                    child: Text(x.name, style: _t(12.5, FontWeight.w800, AppColors.ink), overflow: TextOverflow.ellipsis)),
                if (x.returnedQty > 0)
                  Text('${gt('Returned')} ${_qty(x.returnedQty, x.weighed)}', style: _t(11, FontWeight.w800, AppColors.red3)),
              ])),
              DataCell(Text(_qty(x.qty, x.weighed))),
              DataCell(Text(_rs(x.ratePaise) + (x.weighed ? '/kg' : ''))),
              _money(x.discountPaise),
              _money(x.valuePaise, bold: true),
              _money(x.gstPaise),
              _money(x.salePaise),
              DataCell(Text(x.costPaise == null ? gt('unknown') : _rs(x.costPaise!))),
              _profit(x.profitPaise),
              _percent(x.profitPercent, x.profitPaise),
            ]),
        ])),
      ]),
    );
  }
}

String _modeLabel(String m) => switch (m) {
      'CASH' => gt('Cash'),
      'UPI' => 'UPI',
      'CARD' => gt('Card'),
      'CREDIT' => gt('Credit (udhar)'),
      'ADVANCE' => gt('Paid from advance'),
      'COD' => gt('Cash on delivery'),
      'ONLINE' => gt('Paid online'),
      _ => m,
    };

Widget _kv(String k, String v, {Color? color}) => RichText(
      text: TextSpan(children: [
        TextSpan(text: '${gt(k)}: ', style: _t(12.5, FontWeight.w600, AppColors.ink3)),
        TextSpan(text: v, style: _t(12.5, FontWeight.w800, color ?? AppColors.ink)),
      ]),
    );

// ---------------------------------------------------------------------------
// one product: the bills it was sold on
// ---------------------------------------------------------------------------

class _ItemBillsBody extends StatefulWidget {
  final String productId;
  final String from;
  final String to;
  final String source;
  const _ItemBillsBody({required this.productId, required this.from, required this.to, required this.source});

  @override
  State<_ItemBillsBody> createState() => _ItemBillsBodyState();
}

class _ItemBillsBodyState extends State<_ItemBillsBody> {
  SalesItemBills? _d;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await SalesRegisterApi.instance.itemBills(widget.productId, widget.from, widget.to, source: widget.source);
      if (mounted) setState(() => _d = d);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = gt('Could not load the report.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (_error != null) return Padding(padding: const EdgeInsets.all(16), child: ErrorRetry(message: _error!, onRetry: _load));
    if (d == null) return const Padding(padding: EdgeInsets.all(16), child: SkeletonRows(rows: 4));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
      child: _scrollX(_table([
        _col('Bill no', numeric: false),
        _col('Time', numeric: false),
        _col('Source', numeric: false),
        _col('Qty'),
        _col('Amount'),
        _col('Sale (no GST)'),
        _col('Purchase cost'),
        _col('Profit'),
        _col('Profit %'),
      ], [
        for (final b in d.bills)
          DataRow(onSelectChanged: (_) => openSalesBill(context, b.source, b.billId), cells: [
            DataCell(Text(b.billNo, style: _t(12.5, FontWeight.w800, AppColors.navy))),
            DataCell(Text(_time(b.at))),
            DataCell(Text(_sourceLabel(b.source))),
            DataCell(Text(_qty(b.qty, b.weighed))),
            _money(b.valuePaise, bold: true),
            _money(b.salePaise),
            DataCell(Text(b.costPaise == null ? gt('unknown') : _rs(b.costPaise!))),
            _profit(b.profitPaise),
            _percent(b.profitPercent, b.profitPaise),
          ]),
      ])),
    );
  }
}
