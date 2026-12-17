import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
import '../../data/api/financials_api.dart';
import '../../data/ist.dart';
import '../../data/purchase_file_view.dart' show downloadBytes;
import '../../nav/nav.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/panels.dart';
import '../../widgets/toast.dart';
import 'admin_labels_common.dart' show labelText;
import 'admin_purchases_common.dart' show pDate, pickYmd, ymd;

/// `#/admin/financials` — profit and loss account, balance sheet and the
/// stock-method cost check for the CA, for any period; Excel and e-mail.
class AdminFinancialsScreen extends StatefulWidget {
  const AdminFinancialsScreen({super.key});

  @override
  State<AdminFinancialsScreen> createState() => _AdminFinancialsScreenState();
}

class _AdminFinancialsScreenState extends State<AdminFinancialsScreen> {
  final _api = FinancialsApi(Api.instance.client);
  late DateTime _today;
  late String _from;
  late String _to;
  String _quick = 'fy';
  String _tab = 'pnl';
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;
  bool _downloading = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final n = istNow();
    _today = DateTime(n.year, n.month, n.day);
    _applyQuick('fy');
  }

  DateTime _fyStart(DateTime d) => DateTime(d.month >= 4 ? d.year : d.year - 1, 4, 1);

  void _applyQuick(String q) {
    final t = _today;
    DateTime f, e;
    switch (q) {
      case 'month':
        f = DateTime(t.year, t.month, 1);
        e = t;
      case 'lastmonth':
        f = DateTime(t.year, t.month - 1, 1);
        e = DateTime(t.year, t.month, 0);
      case 'quarter':
        // financial-year quarters start in Apr, Jul, Oct and Jan
        final qm = 4 + ((t.month - 4) % 12) ~/ 3 * 3;
        f = DateTime(t.year, qm > 12 ? qm - 12 : qm, 1);
        e = t;
      case 'fy':
        f = _fyStart(t);
        e = t;
      case 'lastfy':
        f = DateTime(_fyStart(t).year - 1, 4, 1);
        e = DateTime(_fyStart(t).year, 3, 31);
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
      final d = await _api.view(_from, _to);
      if (!mounted) return;
      setState(() {
        _data = d;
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

  Future<void> _pick(bool start) async {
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

  Future<void> _download() async {
    setState(() => _downloading = true);
    try {
      final bytes = await _api.excel(_from, _to);
      final ok = downloadBytes(bytes, 'PROFIT_LOSS_BALANCE_SHEET_${_from}_$_to.xlsx',
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
      showToast(ok ? gt('Excel file downloaded') : gt('Could not download the file here.'), ok ? 'success' : 'error');
    } catch (e) {
      showToast(e is ApiException ? e.message : gt('Could not download the file'), 'error');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      final to = await _api.send(_from, _to);
      showToast('${gt('Sent to')} $to');
    } catch (e) {
      showToast(e is ApiException ? e.message : gt('The e-mail could not be sent'), 'error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  static String _rs(num paise) {
    final neg = paise < 0;
    final r = (paise.abs() / 100).round();
    final s = r.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+\d$)'), (m) => '${m[1]},');
    return '${neg ? '- ' : ''}₹$s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
            title: gt('Profit and loss, balance sheet'),
            sub: gt('From your purchases, sales and expenses'),
            bell: false,
            onBack: () => go('/admin/more'),
          ),
          ScreenScroll(
            bottom: 32,
            onRefresh: _load,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CardPanel(
                title: gt('Period'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final q in const [
                      ('month', 'This month'),
                      ('lastmonth', 'Last month'),
                      ('quarter', 'This quarter'),
                      ('fy', 'This financial year'),
                      ('lastfy', 'Last financial year'),
                    ])
                      AppChip(gt(q.$2), small: true, selected: _quick == q.$1, onTap: () => _applyQuick(q.$1)),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: _dateBox(gt('From'), _from, () => _pick(true))),
                    const SizedBox(width: 10),
                    Expanded(child: _dateBox(gt('To'), _to, () => _pick(false))),
                  ]),
                  const SizedBox(height: 12),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    AppButton(gt('Download Excel'), icon: 'download', loading: _downloading, onTap: _download),
                    AppButton(gt('E-mail to CA now'), variant: BtnVariant.secondary, loading: _sending, onTap: _send),
                  ]),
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

  Widget _dateBox(String label, String v, VoidCallback onTap) => InkWell(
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
                Text(pDate(v), style: labelText(13.5, FontWeight.w800)),
              ]),
            ),
          ]),
        ),
      );

  List<Widget> _body(Map<String, dynamic> d) {
    final profit = (d['netProfitPaise'] as num?) ?? 0;
    final byStock = (d['netProfitByStockPaise'] as num?) ?? 0;
    Widget stat(String label, num v) => Expanded(
          child: Column(children: [
            Text(_rs(v), style: labelText(17, FontWeight.w900, v < 0 ? AppColors.red : AppColors.green)),
            const SizedBox(height: 2),
            Text(label, textAlign: TextAlign.center, style: labelText(11.5, FontWeight.w700, AppColors.ink3)),
          ]),
        );
    final key = switch (_tab) { 'bs' => 'balanceSheet', 'check' => 'costCheck', _ => 'profitAndLoss' };
    return [
      CardPanel(
        child: Row(children: [
          stat(gt('Net profit (actual cost)'), profit),
          stat(gt('Net profit (stock method)'), byStock),
        ]),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        AppChip(gt('Profit and loss'), small: true, selected: _tab == 'pnl', onTap: () => setState(() => _tab = 'pnl')),
        AppChip(gt('Balance sheet'), small: true, selected: _tab == 'bs', onTap: () => setState(() => _tab = 'bs')),
        AppChip(gt('Cost check (for CA)'), small: true, selected: _tab == 'check', onTap: () => setState(() => _tab = 'check')),
      ]),
      const SizedBox(height: 12),
      if (d[key] is Map) _statement(Map<String, dynamic>.from(d[key] as Map)),
    ];
  }

  Widget _statement(Map<String, dynamic> st) {
    final sections = (st['sections'] as List? ?? const []).cast<Map>();
    final notes = (st['notes'] as List? ?? const []).map((e) => '$e').toList();
    return CardPanel(
      title: '${gt('${st['title']}')} · ${st['period']}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final s in sections) ...[
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Text(gt('${s['title']}'), style: labelText(13, FontWeight.w900, AppColors.navy)),
          ),
          for (final l in (s['lines'] as List).cast<Map>()) _line(l),
        ],
        if (notes.isNotEmpty) ...[
          const Divider(height: 22),
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• $n', style: labelText(11.5, FontWeight.w600, AppColors.ink3)),
            ),
        ],
      ]),
    );
  }

  Widget _line(Map l) {
    final kind = '${l['kind']}';
    final amt = (l['amountPaise'] as num?) ?? 0;
    final strong = kind != 'ITEM';
    final big = kind == 'TOTAL';
    return Container(
      padding: EdgeInsets.fromLTRB(strong ? 0 : 10, 6, 0, 6),
      decoration: BoxDecoration(
        color: big ? AppColors.navyTint : null,
        border: strong ? const Border(top: BorderSide(color: AppColors.line)) : null,
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Text(gt('${l['label']}'),
              style: labelText(big ? 13.5 : 12.5, strong ? FontWeight.w800 : FontWeight.w600)),
        ),
        const SizedBox(width: 10),
        Text(_rs(amt),
            style: labelText(big ? 14 : 12.5, strong ? FontWeight.w900 : FontWeight.w700,
                amt < 0 ? AppColors.red : AppColors.ink)),
      ]),
    );
  }
}
