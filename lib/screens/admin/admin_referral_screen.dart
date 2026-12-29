import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
import '../../data/api/referral_api.dart';
import '../../nav/nav.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/fields.dart';
import '../../widgets/panels.dart';
import '../../widgets/report_download.dart';
import '../../widgets/toast.dart';
import 'admin_labels_common.dart' show labelText;

/// `#/admin/referral` — the admin switches refer and earn on or off (off =
/// hidden in the mobile app) and sets the coins, at any time; below, the
/// newest referrals.
class AdminReferralScreen extends StatefulWidget {
  const AdminReferralScreen({super.key});

  @override
  State<AdminReferralScreen> createState() => _AdminReferralScreenState();
}

class _AdminReferralScreenState extends State<AdminReferralScreen> {
  late final ReferralApi _api = ReferralApi(Api.instance.client);
  bool _loading = true;
  bool _saving = false;
  String? _error;
  bool _enabled = false;
  bool _firstOrder = true;
  final _referrer = TextEditingController();
  final _referee = TextEditingController();
  final _minOrder = TextEditingController();
  final _perMonth = TextEditingController();
  final _joinDays = TextEditingController();
  final _welcome = TextEditingController();
  final Map<String, String?> _errs = {};
  List<Map<String, dynamic>> _list = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_referrer, _referee, _minOrder, _perMonth, _joinDays, _welcome]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(Map<String, dynamic> s) {
    _enabled = s['enabled'] == true;
    _firstOrder = s['requireFirstOrder'] != false;
    _referrer.text = '${s['referrerCoins'] ?? 0}';
    _referee.text = '${s['refereeCoins'] ?? 0}';
    final rs = ((s['minOrderPaise'] as num? ?? 0) / 100);
    _minOrder.text = rs == rs.roundToDouble() ? '${rs.round()}' : rs.toStringAsFixed(2);
    _perMonth.text = '${s['maxPerMonth'] ?? 0}';
    _joinDays.text = '${s['joinDays'] ?? 7}';
    _welcome.text = '${s['welcomeCoins'] ?? 0}';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await _api.settings();
      final l = await _api.list();
      if (!mounted) return;
      setState(() {
        _fill(s);
        _list = l;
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

  int? _int(TextEditingController c, String key, int min, int max) {
    final v = int.tryParse(c.text.trim());
    if (v == null || v < min || v > max) {
      _errs[key] = '${gt('A whole number from')} $min ${gt('to')} $max';
      return null;
    }
    return v;
  }

  Future<void> _save({bool? enabled}) async {
    _errs.clear();
    final referrer = _int(_referrer, 'referrerCoins', 0, 100000);
    final referee = _int(_referee, 'refereeCoins', 0, 100000);
    final perMonth = _int(_perMonth, 'maxPerMonth', 0, 1000);
    final joinDays = _int(_joinDays, 'joinDays', 1, 365);
    final welcome = _int(_welcome, 'welcomeCoins', 0, 100000);
    final minRs = double.tryParse(_minOrder.text.trim().isEmpty ? '0' : _minOrder.text.trim());
    if (minRs == null || minRs < 0 || minRs > 1000000) _errs['minOrderPaise'] = gt('Rs 0 to 10,00,000');
    if (_errs.isNotEmpty) {
      setState(() {});
      return;
    }
    final on = enabled ?? _enabled;
    setState(() => _saving = true);
    try {
      final s = await _api.save({
        'enabled': on,
        'referrerCoins': referrer,
        'refereeCoins': referee,
        'minOrderPaise': (minRs! * 100).round(),
        'maxPerMonth': perMonth,
        'joinDays': joinDays,
        'welcomeCoins': welcome,
        'requireFirstOrder': _firstOrder,
      });
      if (!mounted) return;
      setState(() {
        _fill(s);
        _saving = false;
      });
      showToast(enabled == null
          ? gt('Saved')
          : (on ? gt('Refer and earn is on. Customers see it in the mobile app.') : gt('Refer and earn is off and hidden in the mobile app.')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      if (e is ApiException && e.fields.isNotEmpty) {
        setState(() => _errs.addAll(e.fields));
      }
      showToast(e is ApiException ? e.message : gt('Could not save'), 'error');
    }
  }

  Widget _num(String label, TextEditingController c, String key, {String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppField(
          label: gt(label),
          value: c.text,
          controller: c,
          numeric: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          placeholder: hint,
          error: _errs[key],
          onChanged: (_) => setState(() => _errs.remove(key)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
            title: gt('Refer and earn'),
            sub: gt('Mobile app only · coins for the customer and the friend'),
            bell: false,
            onBack: () => go('/admin/more'),
          ),
          ScreenScroll(
            bottom: 32,
            onRefresh: _load,
            child: _loading
                ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                : _error != null
                    ? Text(_error!, style: labelText(13, FontWeight.w700, AppColors.red))
                    : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        CardPanel(
                          title: gt('On or off'),
                          child: Row(children: [
                            Expanded(
                              child: Text(
                                  _enabled
                                      ? gt('On: customers see Refer and earn in the mobile app.')
                                      : gt('Off: hidden in the mobile app; no codes can be used and no coins are given.'),
                                  style: labelText(13.5, FontWeight.w700, _enabled ? AppColors.green : AppColors.ink2)),
                            ),
                            AppSwitch(value: _enabled, onChanged: _saving ? null : (v) => _save(enabled: v)),
                          ]),
                        ),
                        const SizedBox(height: 12),
                        CardPanel(
                          title: gt('Coins'),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Row(children: [
                              Expanded(
                                child: Text(gt('Coins only after the friend\'s first order'),
                                    style: labelText(13.5, FontWeight.w800)),
                              ),
                              AppSwitch(value: _firstOrder, onChanged: (v) => setState(() => _firstOrder = v)),
                            ]),
                            const SizedBox(height: 4),
                            Text(
                                _firstOrder
                                    ? gt('On: both get their coins when the friend\'s first order is delivered.')
                                    : gt('Off: both get their coins as soon as the friend signs up with the code. No order needed. Keep the coins small: someone could open many accounts to collect them.'),
                                style: labelText(12, FontWeight.w600, _firstOrder ? AppColors.ink3 : AppColors.red)),
                            const SizedBox(height: 4),
                            Text(gt('Welcome coins are given at sign-up either way. Press Save to apply.'),
                                style: labelText(12, FontWeight.w600, AppColors.ink3)),
                            const SizedBox(height: 12),
                            _num('Coins for the customer who shares the code', _referrer, 'referrerCoins'),
                            _num('Coins for the new friend who uses the code', _referee, 'refereeCoins'),
                            _num('Welcome coins at sign-up for the new friend (given at once)', _welcome, 'welcomeCoins', hint: '0 = none'),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Text(
                                  gt('Welcome coins come before any order, so keep them small: someone could open many accounts to collect them.'),
                                  style: labelText(12, FontWeight.w600, AppColors.ink3)),
                            ),
                            _num("Friend's first order must be at least (Rs)", _minOrder, 'minOrderPaise', hint: '0 = any amount'),
                            _num('Most friends rewarded per customer each month', _perMonth, 'maxPerMonth', hint: '0 = no limit'),
                            _num('A new customer can type a code within (days of joining)', _joinDays, 'joinDays'),
                            Text(
                                gt('Coins are given when the friend\'s first online order is delivered or picked up. New numbers apply to rewards given from now on.'),
                                style: labelText(12, FontWeight.w600, AppColors.ink3)),
                            const SizedBox(height: 10),
                            AppButton(gt('Save'), loading: _saving, onTap: () => _save()),
                          ]),
                        ),
                        const SizedBox(height: 12),
                        const ReportDownloadButtons(path: '/admin/referral/export', fileName: 'REFERRALS'),
                        const SizedBox(height: 12),
                        CardPanel(
                          title: gt('Latest referrals'),
                          child: _list.isEmpty
                              ? Text(gt('No referrals yet.'), style: labelText(13, FontWeight.w600, AppColors.ink3))
                              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(
                                      '${gt('From the install link')}: ${_list.where((r) => r['source'] == 'LINK').length} · '
                                      '${gt('Typed code')}: ${_list.where((r) => r['source'] != 'LINK').length}',
                                      style: labelText(12.5, FontWeight.w800, AppColors.ink2)),
                                  for (final r in _list) _row(r),
                                ]),
                        ),
                      ]),
          ),
        ]),
      ),
    );
  }

  Widget _row(Map<String, dynamic> r) {
    final done = r['status'] == 'REWARDED';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r['referrer'] ?? ''} → ${r['referee'] ?? ''}', style: labelText(13.5, FontWeight.w700)),
            Text(
                '${r['code']} · ${r['source'] == 'LINK' ? gt('install link') : gt('typed code')} · ${'${r['createdAt'] ?? ''}'.split('T').first}'
                '${((r['welcomeCoins'] as num?)?.toInt() ?? 0) > 0 ? ' · ${gt('welcome')} +${r['welcomeCoins']}' : ''}',
                style: labelText(12, FontWeight.w600, AppColors.ink3)),
          ]),
        ),
        Text(
            done ? '+${r['referrerCoins']} / +${r['refereeCoins']}' : gt('Waiting for first order'),
            style: labelText(12.5, FontWeight.w800, done ? AppColors.green : AppColors.ink3)),
      ]),
    );
  }
}
