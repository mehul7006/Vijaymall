import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/system_api.dart';
import '../../data/app_version.dart';
import '../../data/desktop_bridge.dart';
import '../../data/ist.dart';
import '../../data/open_link.dart';
import '../../nav/nav.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/confirm.dart';
import '../../widgets/controls.dart';
import '../../widgets/panels.dart';
import '../../widgets/toast.dart';
import '../../widgets/version_widgets.dart';

/// `#/admin/updates` - which version runs where, "Update now", and the master
/// password. Tapping the version number 7 times opens the hidden settings.
class AdminUpdatesScreen extends StatefulWidget {
  const AdminUpdatesScreen({super.key});

  @override
  State<AdminUpdatesScreen> createState() => _AdminUpdatesScreenState();
}

TextStyle _t(double size, FontWeight w, Color c) => TextStyle(
    fontFamily: AppTheme.uiFont, fontSize: size, fontWeight: w, color: c, height: 1.4);

class _AdminUpdatesScreenState extends State<AdminUpdatesScreen> {
  UpdateStatus? _s;
  String? _desktop;
  String? _error;
  bool _busy = false;
  bool? _hasMaster;

  /// The version being installed: the server is away for some minutes, so a
  /// failed request then is expected and not an error.
  String? _installing;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    MasterLock.instance.addListener(_changed);
    if (desktopAvailable) {
      desktopRequest('info').then((r) {
        if (mounted) setState(() => _desktop = r['version']?.toString());
      }, onError: (_) {});
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    MasterLock.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    try {
      final s = await UpdateApi.status();
      final m = await MasterLock.instance.status();
      if (!mounted) return;
      setState(() {
        _error = null;
        _hasMaster = m.configured;
      });
      _adopt(s);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = gt(e.message));
    }
  }

  void _adopt(UpdateStatus s) {
    setState(() => _s = s);
    if (s.state == 'DOWNLOADING' || s.state == 'INSTALLING') {
      _installing ??= s.latest;
      _poll ??= Timer.periodic(const Duration(seconds: 3), (_) => _follow());
    } else {
      _installing = null;
      _poll?.cancel();
      _poll = null;
    }
  }

  Future<void> _follow() async {
    final want = _installing;
    final v = await VersionWatch.instance.check();
    if (!mounted) return;
    if (v != null && want != null && compareVersions(v, want) >= 0) {
      _poll?.cancel();
      _poll = null;
      _installing = null;
      showToast('${gt('Updated to version')} $v');
      if (kIsWeb) {
        Timer(const Duration(seconds: 2), reloadPage);
      } else {
        _load();
      }
      return;
    }
    try {
      final s = await UpdateApi.status();
      if (mounted) _adopt(s);
    } catch (_) {
      // the server is stopped while the installer works
    }
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    try {
      final s = await UpdateApi.check();
      if (!mounted) return;
      _adopt(s);
      if (s.error != null) {
        showToast(gt(s.error!), 'error');
      } else if (!s.available) {
        showToast(gt('You have the newest version'));
      }
    } on ApiException catch (e) {
      showToast(gt(e.message), 'error');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _install() async {
    final ok = await confirmAction(context,
        title: '${gt('Update to version')} ${_s?.latest}?',
        body: gt(
            'The shop server stops for 3 to 10 minutes: nobody can bill or order in that time. Finish all open bills on every counter first. The database is backed up before the update.'),
        confirmLabel: gt('Update now'));
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final s = await UpdateApi.install();
      if (mounted) _adopt(s);
    } on ApiException catch (e) {
      showToast(gt(e.message), 'error');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setNightly(bool on) async {
    setState(() => _busy = true);
    try {
      final s = await UpdateApi.setNightly(on);
      if (!mounted) return;
      _adopt(s);
      showToast(gt(on
          ? 'New versions will be installed every night at 3 AM'
          : 'Nightly update switched off'));
    } on ApiException catch (e) {
      showToast(gt(e.message), 'error');
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _nightly(UpdateStatus s) {
    final usable = s.configured && s.canInstall;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Text(gt('Update automatically every night at 3 AM'),
              style: _t(14, FontWeight.w800, AppColors.ink)),
        ),
        AppSwitch(
            value: s.nightly,
            disabled: _busy || !usable,
            onChanged: _setNightly),
      ]),
      const SizedBox(height: 6),
      Hint(gt(usable
          ? 'At 3 AM the main PC looks for a new version and installs it by itself. Keep the main PC switched on at night. The database is backed up first. The other PCs offer the new version when their program starts.'
          : !s.configured
              ? 'Set the update address first (hidden settings, App updates).'
              : 'This server was not set up by the Windows Setup program, so it cannot update itself.')),
    ]);
  }

  Future<void> _changeMaster() async {
    final ok = await showDialog<bool>(
        context: context, builder: (_) => const _ChangeMasterDialog());
    if (ok == true) showToast(gt('Master password changed'));
  }

  Widget _version(String label, Widget value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label, style: _t(13.5, FontWeight.w600, AppColors.ink2))),
          value,
        ]),
      );

  Widget _update(UpdateStatus s) {
    final when = parseIst(s.checkedAt);
    String two(int n) => n.toString().padLeft(2, '0');
    final working = s.state == 'DOWNLOADING' || s.state == 'INSTALLING';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (working) ...[
        Text(
            s.state == 'DOWNLOADING'
                ? '${gt('Downloading version')} ${s.latest} · ${s.percent}%'
                : '${gt('Installing version')} ${s.latest}',
            style: _t(15, FontWeight.w800, AppColors.ink)),
        const SizedBox(height: 10),
        LinearProgressIndicator(
            value: s.state == 'DOWNLOADING' ? s.percent / 100 : null,
            color: AppColors.red,
            backgroundColor: AppColors.line),
        const SizedBox(height: 8),
        Hint(gt(
            'Keep the main PC switched on. The server is away for some minutes; this page goes on by itself when it is back.')),
      ] else if (s.available) ...[
        Text('${gt('New version available')}: ${s.latest}',
            style: _t(15, FontWeight.w800, AppColors.green)),
        if (s.notes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(s.notes, style: _t(13, FontWeight.w600, AppColors.ink2)),
          ),
        const SizedBox(height: 12),
        if (s.canInstall)
          AppButton(gt('Update now'), loading: _busy, onTap: _busy ? null : _install)
        else
          Hint(gt(
              'This server was not set up by the Windows Setup program, so it cannot update itself.')),
      ] else
        Text(
            !s.configured
                ? gt('No update address is set. Open the hidden settings and fill in "GitHub repository with the releases" under App updates.')
                : s.latest == null
                    ? gt('Not checked yet.')
                    : gt('You have the newest version'),
            style: _t(13.5, FontWeight.w700, AppColors.ink)),
      if (s.error != null && !working)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(gt(s.error!), style: _t(12.5, FontWeight.w700, AppColors.red)),
        ),
      if (!working) ...[
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppButton(gt('Check now'),
              size: BtnSize.sm,
              variant: BtnVariant.secondary,
              loading: _busy,
              onTap: _busy || !s.configured ? null : _check),
          if (s.releasePage != null)
            AppButton(gt('Open the download page'),
                size: BtnSize.sm,
                variant: BtnVariant.secondary,
                onTap: () {
                  if (!openLink(s.releasePage!)) showToast(s.releasePage!);
                }),
        ]),
        const SizedBox(height: 8),
        if (when != null)
          Text(
              '${gt('Last checked')} ${two(when.day)}-${two(when.month)}-${when.year} ${two(when.hour)}:${two(when.minute)}',
              style: _t(11.5, FontWeight.w600, AppColors.ink3)),
        if (s.lastResult != null && s.lastResult != s.error)
          Text('${gt('Last update')}: ${s.lastResult}',
              style: _t(11.5, FontWeight.w600, AppColors.ink3)),
      ],
    ]);
  }

  Widget _master() {
    final open = MasterLock.instance.isOpen;
    if (_hasMaster == false) {
      return Hint(gt(
          'No master password is set yet. Run the Setup program on the main PC and type one. Until then every admin can see and change all settings.'));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
          open
              ? gt('Hidden settings are open for 15 minutes')
              : gt('Payment, card machine, WhatsApp, SMS, e-mail and update settings are hidden until the master password is typed.'),
          style: _t(13, FontWeight.w700, open ? AppColors.green : AppColors.ink2)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (open) ...[
          AppButton(gt('Open the settings'),
              size: BtnSize.sm, onTap: () => go('/admin/system?tab=config')),
          AppButton(gt('Lock now'),
              size: BtnSize.sm,
              variant: BtnVariant.secondary,
              onTap: () => MasterLock.instance.lock().catchError((_) {})),
        ],
        AppButton(gt('Change master password'),
            size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _changeMaster),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final value = _t(14, FontWeight.w800, AppColors.ink);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
            title: gt('Version and updates'),
            sub: gt('Which version runs, and new versions'),
            bell: false,
            onBack: () => go('/admin/more'),
          ),
          ScreenScroll(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: s == null
                    ? _error != null
                        ? ErrorRetry(message: _error!, onRetry: _load)
                        : const SkeletonRows(rows: 4)
                    : Column(children: [
                        CardPanel(
                          title: gt('Versions'),
                          child: Column(children: [
                            _version(gt('This app'), VersionTap(style: value, bare: true)),
                            _version(gt('Shop server (main PC)'),
                                Text(s.current, style: value)),
                            if (_desktop != null)
                              _version(gt('Windows program on this PC'),
                                  Text(_desktop!, style: value)),
                            if (!kIsWeb &&
                                compareVersions(s.current, appVersion) > 0)
                              Hint(gt(
                                  'The server is newer than this phone app. Install the new app file from the download page.')),
                          ]),
                        ),
                        const SizedBox(height: 12),
                        CardPanel(title: gt('App updates'), child: _update(s)),
                        const SizedBox(height: 12),
                        CardPanel(
                            title: gt('Automatic update'), child: _nightly(s)),
                        const SizedBox(height: 12),
                        CardPanel(title: gt('Master password'), child: _master()),
                      ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _ChangeMasterDialog extends StatefulWidget {
  const _ChangeMasterDialog();

  @override
  State<_ChangeMasterDialog> createState() => _ChangeMasterDialogState();
}

class _ChangeMasterDialogState extends State<_ChangeMasterDialog> {
  final _c = [for (var i = 0; i < 3; i++) TextEditingController()];
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _c) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final next = _c[1].text;
    final bad = next.length < 8 || next.length > 64
        ? gt('The master password must have 8 to 64 characters.')
        : next != _c[2].text
            ? gt('The two new passwords are not the same.')
            : null;
    if (bad != null) {
      setState(() => _error = bad);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await MasterLock.instance.change(_c[0].text, next);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = masterError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = [
      gt('Master password now'),
      gt('New master password'),
      gt('New master password once more')
    ];
    return AlertDialog(
      title: Text(gt('Change master password')),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++)
            TextField(
              controller: _c[i],
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(labelText: labels[i]),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!, style: _t(12.5, FontWeight.w700, AppColors.red)),
            ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: Text(gt('Cancel'))),
        FilledButton(onPressed: _busy ? null : _save, child: Text(gt('Save'))),
      ],
    );
  }
}
