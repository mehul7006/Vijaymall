import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
import '../../data/shortcut_hub.dart';
import '../../data/shortcuts.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/confirm.dart';
import '../../widgets/panels.dart';
import '../../widgets/toast.dart';
import 'pos_shortcuts.dart';

/// `#/admin/shortcuts` - the admin chooses the shortcut key of every action on
/// the POS page and of the main pages, by pressing it.
class AdminShortcutsScreen extends StatefulWidget {
  const AdminShortcutsScreen({super.key});

  @override
  State<AdminShortcutsScreen> createState() => _AdminShortcutsScreenState();
}

class _AdminShortcutsScreenState extends State<AdminShortcutsScreen> {
  Map<String, String>? _keys;
  Map<String, String> _saved = const {};
  String? _error;
  bool _busy = false;

  /// The action waiting for a key press, what was wrong with the last press,
  /// and the key that another action has already.
  String? _asking;
  String? _why;
  String? _taken;

  @override
  void initState() {
    super.initState();
    ShortcutHub.instance.add(_press);
    _load();
  }

  @override
  void dispose() {
    ShortcutHub.instance.remove(_press);
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final s = await Api.instance.pos.getShop();
      ShopKeys.instance.apply(s.shortcuts);
      if (!mounted) return;
      setState(() {
        _saved = ShopKeys.instance.all;
        _keys = {..._saved};
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = gt('The server could not be reached. Try again.'));
    }
  }

  void _ask(String? id) => setState(() {
        _asking = id;
        _why = null;
        _taken = null;
      });

  bool _press(String combo) {
    final id = _asking;
    final keys = _keys;
    if (keys == null || _busy) return false;
    if (id == null) {
      // a page key would throw away what was changed here
      if (ShopKeys.instance.actionOf(combo)?.route == null || mapEquals(keys, _saved)) return false;
      showToast(gt('Press Save first, or your changes are lost.'), 'error');
      return true;
    }
    if (combo == 'Escape') {
      _ask(null);
      return true;
    }
    // Tab and Enter still move around and press the buttons
    if (const ['Tab', 'Shift+Tab', 'Enter', ' '].contains(combo)) return false;
    final bad = ShopKeys.problem(combo);
    if (bad != null) {
      setState(() {
        _why = '$combo: ${gt(bad)}';
        _taken = null;
      });
      return true;
    }
    final other = allKeys.where((a) => a.id != id && keys[a.id] == combo).firstOrNull;
    if (other != null) {
      setState(() {
        _taken = combo;
        _why = '$combo ${gt('is already used for')}: ${gt(other.label)}';
      });
      return true;
    }
    keys[id] = combo;
    _ask(null);
    return true;
  }

  /// Takes [_taken] away from the action that had it.
  void _takeOver() {
    final keys = _keys!;
    for (final a in allKeys) {
      if (keys[a.id] == _taken) keys[a.id] = '';
    }
    keys[_asking!] = _taken!;
    _ask(null);
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _asking = null;
    });
    final raw = ShopKeys.encode(_keys!);
    try {
      await Api.instance.ops.saveConfig({'pos.shortcuts': raw});
      ShopKeys.instance.apply(raw);
      if (!mounted) return;
      setState(() => _saved = {..._keys!});
      showToast(gt('Shortcut keys saved. Other counters get them when their POS page is opened again.'));
    } on ApiException catch (e) {
      showToast(e.message, 'error');
    } catch (_) {
      showToast(gt('The server could not be reached. Try again.'), 'error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    final ok = await confirmAction(context,
        title: 'Use the built-in keys?',
        body: gt('All your own keys on this page are replaced. Press Save afterwards to keep it.'),
        confirmLabel: 'Use built-in keys');
    if (!ok || !mounted) return;
    setState(() => _keys = ShopKeys.withOwn(const {}));
    _ask(null);
  }

  Widget _row(KeyAction a) {
    final asking = _asking == a.id;
    final key = _keys![a.id] ?? '';
    final name = Text(gt(a.label),
        style: const TextStyle(
            fontFamily: AppTheme.uiFont,
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: AppColors.ink));
    final buttons = Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: asking
            ? [
                if (_taken != null)
                  AppButton(gt('Use it here'), size: BtnSize.xs, onTap: _takeOver),
                AppButton(gt('Cancel'),
                    size: BtnSize.xs, variant: BtnVariant.secondary, onTap: () => _ask(null)),
              ]
            : [
                KeyCap(key),
                AppButton(gt('Change'),
                    size: BtnSize.xs,
                    variant: BtnVariant.secondary,
                    onTap: _busy ? null : () => _ask(a.id)),
                AppButton(gt('Remove'),
                    size: BtnSize.xs,
                    variant: BtnVariant.ghost,
                    disabled: key.isEmpty || _busy,
                    onTap: key.isEmpty || _busy ? null : () => setState(() => _keys![a.id] = '')),
              ]);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: asking ? AppColors.goldTint : null,
        border: const Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LayoutBuilder(
            builder: (context, c) => c.maxWidth < 480
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [name, const SizedBox(height: 6), buttons])
                : Row(children: [Expanded(child: name), const SizedBox(width: 10), buttons])),
        if (asking)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_why ?? gt('Press the new key now. Esc = cancel.'),
                style: TextStyle(
                    fontFamily: AppTheme.uiFont,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _why == null ? AppColors.goldInk : AppColors.red3)),
          ),
      ]),
    );
  }

  Widget _panel(String title, List<KeyAction> list) => CardPanel(
        title: gt(title),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final a in list) _row(a)]),
      );

  List<Widget> _body() {
    if (_error != null) return [ErrorRetry(message: _error!, onRetry: _load)];
    if (_keys == null) return const [SkeletonRows(rows: 8)];
    final changed = !mapEquals(_keys, _saved);
    final save = Row(children: [
        Expanded(
            child: AppButton(gt(changed ? 'Save' : 'No changes'),
                block: true, loading: _busy, disabled: !changed, onTap: changed && !_busy ? _save : null)),
        const SizedBox(width: 10),
        AppButton(gt('Use built-in keys'),
            variant: BtnVariant.secondary, onTap: _busy ? null : _reset),
      ]);
    return [
      const SizedBox(height: 16),
      Hint(gt(
          'Press Change, then the key you want: F1 to F12, or Ctrl or Alt together with a letter or a number. The keys are the same on every counter.')),
      const SizedBox(height: 12),
      save,
      const SizedBox(height: 12),
      _panel('On the POS page', posKeys),
      const SizedBox(height: 12),
      _panel('On every page', appKeys),
      const SizedBox(height: 12),
      _panel('Do something quickly', quickKeys),
      const SizedBox(height: 12),
      _panel('Open a page', pageKeys),
      const SizedBox(height: 14),
      save,
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(children: [
            AdminHead(
                title: gt('Shortcut keys'),
                sub: gt('Keys for the POS page and for opening pages'),
                bell: false),
            ScreenScroll(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch, children: _body()),
                ),
              ),
            ),
          ]),
        ),
      );
}
