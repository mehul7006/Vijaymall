import 'package:flutter/material.dart';

import '../data/api/api_exception.dart';
import '../data/api/system_api.dart';
import '../data/app_version.dart';
import '../data/desktop_bridge.dart';
import '../nav/nav.dart';
import '../state/gu_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'toast.dart';

/// The app's version number. Tapping it 7 times in a row asks for the master
/// password and then opens the hidden settings.
class VersionTap extends StatefulWidget {
  const VersionTap({super.key, this.style, this.bare = false});

  final TextStyle? style;

  /// Only the number, for a row that already has a label.
  final bool bare;

  static const int taps = 7;

  @override
  State<VersionTap> createState() => _VersionTapState();
}

class _VersionTapState extends State<VersionTap> {
  int _count = 0;
  DateTime _last = DateTime(0);

  void _tap() {
    final now = DateTime.now();
    // a pause of 2 seconds starts the count again
    _count = now.difference(_last).inSeconds < 2 ? _count + 1 : 1;
    _last = now;
    if (_count < VersionTap.taps) return;
    _count = 0;
    openHiddenSettings(context);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        child: Padding(
          padding: widget.bare
              ? const EdgeInsets.fromLTRB(24, 4, 0, 4)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(widget.bare ? appVersion : '${gt('Version')} $appVersion',
              style: widget.style ??
                  const TextStyle(
                      fontFamily: AppTheme.uiFont,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink3)),
        ),
      );
}

/// Asks for the master password when the lock is closed, then opens the
/// configuration with the hidden settings in it.
Future<void> openHiddenSettings(BuildContext context) async {
  try {
    final s = await MasterLock.instance.status();
    if (!s.configured) {
      showToast(
          gt('No master password is set yet. Run the Setup program on the main PC and type one.'),
          'error');
      go(hiddenSettingsRoute);
      return;
    }
    if (!s.open) {
      if (!context.mounted) return;
      final ok = await showDialog<bool>(
          context: context, builder: (_) => const MasterPasswordDialog());
      if (ok != true) return;
      showToast(gt('Hidden settings are open for 15 minutes'));
    }
    go('/admin/system?tab=config');
  } on ApiException catch (e) {
    showToast(gt(e.message), 'error');
  }
}

/// Password box; pops `true` once the lock is open.
class MasterPasswordDialog extends StatefulWidget {
  const MasterPasswordDialog({super.key});

  @override
  State<MasterPasswordDialog> createState() => _MasterPasswordDialogState();
}

class _MasterPasswordDialogState extends State<MasterPasswordDialog> {
  final _c = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_busy || _c.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await MasterLock.instance.unlock(_c.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = masterError(e);
          _c.clear();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(gt('Master password')),
        content: TextField(
          controller: _c,
          autofocus: true,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          // keeps the cursor in the box, to type again after a wrong one
          onEditingComplete: _open,
          decoration: InputDecoration(
              labelText: gt('Master password'), errorText: _error, errorMaxLines: 3),
        ),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context, false),
              child: Text(gt('Cancel'))),
          FilledButton(
              onPressed: _busy ? null : _open, child: Text(gt('Unlock'))),
        ],
      );
}

/// Plain words for a refused master password.
String masterError(ApiException e) {
  final p = e.payload;
  final d = p is Map ? p['details'] : null;
  if (e.code == 'MASTER_WRONG') {
    final left = d is Map ? d['triesLeft'] : null;
    return '${gt('Wrong master password.')}${left == null ? '' : ' ${gt('Tries left')}: $left'}';
  }
  if (e.code == 'MASTER_LOCKED_OUT') {
    final s = d is Map ? (d['retryAfterSeconds'] as num?)?.toInt() : null;
    return '${gt('Too many wrong tries. Wait and try again.')}${s == null ? '' : ' (${(s / 60).ceil()} min)'}';
  }
  return gt(e.message);
}

/// Thin bar on top of the app when the server has been updated and this page
/// still runs the old version, or (admin only) when a new release is out. Never reloads by itself: a bill may be open.
class VersionBar extends StatelessWidget {
  const VersionBar({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: VersionWatch.instance,
        builder: (_, __) {
          final w = VersionWatch.instance;
          final reload = w.reloadNeeded;
          if (!reload && !w.showRelease) return const SizedBox.shrink();
          return Material(
            color: AppColors.goldTint,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(children: [
                Expanded(
                  child: Text(
                      reload
                          ? '${gt('New version')} ${w.server}. ${gt('Finish the open bill, then reload.')}'
                          : '${gt('New version available')}: ${w.release}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontFamily: AppTheme.uiFont,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink)),
                ),
                TextButton(onPressed: w.later, child: Text(gt('Later'))),
                TextButton(
                    onPressed: reload
                        ? reloadPage
                        : () {
                            w.later();
                            go('/admin/updates');
                          },
                    child: Text(reload ? gt('Reload') : gt('View'))),
              ]),
            ),
          );
        },
      );
}
