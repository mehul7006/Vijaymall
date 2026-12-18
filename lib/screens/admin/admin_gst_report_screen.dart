import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
import '../../data/api/gst_report_api.dart';
import '../../data/ist.dart';
import '../../data/purchase_file_view.dart' show downloadBytes;
import '../../nav/nav.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import 'admin_labels_common.dart' show labelText;
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/fields.dart';
import '../../widgets/panels.dart';
import '../../widgets/toast.dart';

/// `#/admin/gst-report` — the monthly GST computation for the CA: purchases
/// and sales by GST rate, download as Excel, e-mail it now, and the admin's
/// switch to e-mail it to the CA on the 1st of every month.
class AdminGstReportScreen extends StatefulWidget {
  const AdminGstReportScreen({super.key});

  @override
  State<AdminGstReportScreen> createState() => _AdminGstReportScreenState();
}

class _AdminGstReportScreenState extends State<AdminGstReportScreen> {
  late final GstReportApi _api = GstReportApi(Api.instance.client);
  late final List<String> _months = _lastMonths(12);
  late String _month = _months.first;
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;
  bool _downloading = false;
  bool _sending = false;

  // CA e-mail and the automatic switch
  String _caEmail = '';
  String _savedEmail = '';
  bool _auto = false;
  bool _savingSettings = false;
  String? _emailError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// This month (so far) first, then the [n] before it, as `2026-11`.
  static List<String> _lastMonths(int n) {
    final now = istNow();
    return [
      for (var i = 0; i <= n; i++)
        () {
          final d = DateTime(now.year, now.month - i, 1);
          return '${d.year}-${d.month.toString().padLeft(2, '0')}';
        }(),
    ];
  }

  static const _names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String _label(String ym) {
    final p = ym.split('-');
    final name = '${gt(_names[int.parse(p[1]) - 1])} ${p[0]}';
    return ym == _months.first ? '$name (${gt('so far')})' : name;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await _api.view(month: _month);
      if (!mounted) return;
      setState(() {
        _data = d;
        _caEmail = '${d['caEmail'] ?? ''}';
        _savedEmail = _caEmail;
        _auto = d['autoSend'] == true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.message : gt('Could not load the GST report');
        _loading = false;
      });
    }
  }

  Future<void> _download() async {
    setState(() => _downloading = true);
    try {
      final bytes = await _api.excel(_month);
      final ok = downloadBytes(bytes, 'GST_COMPUTATION_$_month.xlsx',
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
      showToast(ok ? gt('Excel file downloaded') : gt('Could not download the file here.'), ok ? 'success' : 'error');
    } catch (e) {
      showToast(e is ApiException ? e.message : gt('Could not download the file'), 'error');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  bool get _emailValid => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_caEmail.trim());

  Future<void> _send() async {
    if (_savedEmail.trim().isEmpty) {
      showToast(gt('Type the CA\'s e-mail address and save it first'), 'error');
      return;
    }
    setState(() => _sending = true);
    try {
      final to = await _api.send(_month);
      showToast('${gt('Sent to')} $to');
    } catch (e) {
      showToast(e is ApiException ? e.message : gt('The e-mail could not be sent'), 'error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _saveSettings({bool? auto}) async {
    final email = _caEmail.trim();
    final wantAuto = auto ?? _auto;
    if (email.isNotEmpty && !_emailValid) {
      setState(() => _emailError = gt('Type a full e-mail address, like ca@example.com'));
      return;
    }
    if (wantAuto && email.isEmpty) {
      setState(() => _emailError = gt('Type the CA\'s e-mail address to send automatically'));
      return;
    }
    setState(() {
      _savingSettings = true;
      _emailError = null;
    });
    try {
      await Api.instance.ops.saveConfig({'gstReport.caEmail': email, 'gstReport.autoSend': '$wantAuto'});
      if (!mounted) return;
      setState(() {
        _savedEmail = email;
        _auto = wantAuto;
        _savingSettings = false;
      });
      showToast(gt('Saved'));
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingSettings = false);
      showToast(e is ApiException ? e.message : gt('Could not save'), 'error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
            title: gt('GST monthly computation'),
            sub: gt('Purchases and sales by GST rate · Excel for your CA'),
            bell: false,
            onBack: () => go('/admin/reports'),
          ),
          ScreenScroll(
            bottom: 32,
            onRefresh: _load,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CardPanel(
                title: gt('Month'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final m in _months)
                      AppChip(_label(m), small: true, selected: m == _month, onTap: () {
                        if (m == _month) return;
                        setState(() => _month = m);
                        _load();
                      }),
                  ]),
                  const SizedBox(height: 12),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    AppButton(gt('Download Excel'), icon: 'download', loading: _downloading, onTap: _download),
                    AppButton(gt('E-mail to CA now'),
                        variant: BtnVariant.secondary, loading: _sending, onTap: _send),
                  ]),
                ]),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                Text(_error!, style: labelText(13, FontWeight.w700, AppColors.red))
              else if (_data != null)
                ..._figures(Map<String, dynamic>.from(_data!['computation'] as Map)),
              const SizedBox(height: 12),
              _settingsCard(),
            ]),
          ),
        ]),
      ),
    );
  }

  // ---- figures ----
  static int _i(dynamic v) => (v as num?)?.toInt() ?? 0;
  static int _net(Map r) => _i(r['taxablePaise']) + _i(r['sgstPaise']) + _i(r['cgstPaise']) + _i(r['igstPaise']) + _i(r['cessPaise']);
  static int _tax(Map r) => _i(r['sgstPaise']) + _i(r['cgstPaise']) + _i(r['igstPaise']) + _i(r['cessPaise']);
  static String _rs(int paise) {
    final neg = paise < 0;
    final s = (paise.abs() / 100).toStringAsFixed(2);
    final parts = s.split('.');
    final w = parts[0];
    // Indian grouping: 12,34,567.00
    String g;
    if (w.length <= 3) {
      g = w;
    } else {
      final last3 = w.substring(w.length - 3);
      var rest = w.substring(0, w.length - 3);
      final groups = <String>[];
      while (rest.length > 2) {
        groups.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) groups.insert(0, rest);
      g = '${groups.join(',')},$last3';
    }
    return '${neg ? '-' : ''}₹$g.${parts[1]}';
  }

  static String _pct(dynamic v) {
    final d = (v as num?)?.toDouble() ?? 0;
    return '${d == d.roundToDouble() ? d.toInt() : d}%';
  }

  List<Widget> _figures(Map<String, dynamic> c) {
    final inward = Map<String, dynamic>.from(c['inward'] as Map);
    final outward = Map<String, dynamic>.from(c['outward'] as Map);
    final credited = Map<String, dynamic>.from(c['credited'] as Map);
    final inTot = Map<String, dynamic>.from(inward['total'] as Map);
    final outTot = Map<String, dynamic>.from(outward['total'] as Map);
    return [
      _table(gt('Purchases (inward)'), inward),
      const SizedBox(height: 12),
      _table(gt('Sales (outward)'), outward),
      const SizedBox(height: 12),
      CardPanel(
        title: gt('Summary'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _line(gt('GST on sales'), _tax(outTot)),
          _line(gt('GST on purchases'), _tax(inTot)),
          const Divider(),
          _line(gt('Credited tax (sales minus purchases)'), _tax(credited), bold: true),
          const SizedBox(height: 4),
          Text(
              gt('Purchases by invoice date, less debit notes. Sales: counter bills and online orders of the month, less returns made in the month.'),
              style: labelText(12, FontWeight.w600, AppColors.ink3)),
        ]),
      ),
    ];
  }

  Widget _line(String label, int paise, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(label, style: labelText(13.5, bold ? FontWeight.w800 : FontWeight.w600))),
          Text(_rs(paise), style: labelText(13.5, bold ? FontWeight.w800 : FontWeight.w700)),
        ]),
      );

  Widget _table(String title, Map<String, dynamic> side) {
    final rows = [for (final r in (side['rows'] as List? ?? const [])) Map<String, dynamic>.from(r as Map)];
    final total = Map<String, dynamic>.from(side['total'] as Map);
    final head = labelText(12, FontWeight.w800, AppColors.ink2);
    final cell = labelText(12.5, FontWeight.w600);
    final bold = labelText(12.5, FontWeight.w800);
    TableRow row(List<String> v, TextStyle st) => TableRow(children: [
          for (var i = 0; i < v.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
              child: Text(v[i], textAlign: i == 0 ? TextAlign.left : TextAlign.right, style: st),
            ),
        ]);
    List<String> vals(Map r, String first) => [
          first,
          _rs(_i(r['taxablePaise'])),
          _rs(_i(r['sgstPaise'])),
          _rs(_i(r['cgstPaise'])),
          _rs(_i(r['igstPaise'])),
          _rs(_i(r['cessPaise'])),
          _rs(_net(r)),
        ];
    return CardPanel(
      title: title,
      child: rows.isEmpty
          ? Text(gt('Nothing in this month.'), style: labelText(13, FontWeight.w600, AppColors.ink3))
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 640),
                child: Table(
                  defaultColumnWidth: const IntrinsicColumnWidth(),
                  children: [
                    row([gt('GST %'), gt('Taxable'), 'SGST', 'CGST', 'IGST', gt('Cess'), gt('Net amount')], head),
                    for (final r in rows) row(vals(r, _pct(r['gstPercent'])), cell),
                    row(vals(total, gt('TOTAL')), bold),
                  ],
                ),
              ),
            ),
    );
  }

  // ---- CA e-mail and the automatic switch ----
  Widget _settingsCard() => CardPanel(
        title: gt('Send to your CA'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppField(
            label: gt('CA\'s e-mail address'),
            value: _caEmail,
            placeholder: 'ca@example.com',
            keyboardType: TextInputType.emailAddress,
            maxLength: 200,
            error: _emailError,
            onChanged: (v) => setState(() {
              _caEmail = v;
              _emailError = null;
            }),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Text(gt('E-mail last month\'s file to the CA on the 1st of every month (7 AM)'),
                  style: labelText(13.5, FontWeight.w700)),
            ),
            AppSwitch(
                value: _auto,
                onChanged: _savingSettings ? null : (v) => _saveSettings(auto: v)),
          ]),
          const SizedBox(height: 6),
          Text(
              _auto
                  ? '${gt('On: the next file goes out on the 1st to')} ${_savedEmail.isEmpty ? '—' : _savedEmail}.'
                  : gt('Off: nothing is sent by itself. You can still download or send it with the buttons above.'),
              style: labelText(12.5, FontWeight.w600, _auto ? AppColors.green : AppColors.ink3)),
          const SizedBox(height: 6),
          const Hint(
              'The e-mail is sent through the shop\'s e-mail (SMTP) settings. Use "E-mail to CA now" once to check that it arrives.'),
          const SizedBox(height: 10),
          AppButton(gt('Save e-mail address'),
              size: BtnSize.sm,
              loading: _savingSettings,
              disabled: _caEmail.trim() == _savedEmail,
              onTap: () => _saveSettings()),
        ]),
      );
}
