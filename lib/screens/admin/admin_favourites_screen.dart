import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/system_api.dart' show MasterLock, hiddenSettingsRoute;
import '../../data/favourite_menu.dart';
import '../../nav/admin_menu.dart';
import '../../provider/state_scope.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/favourite_menu_button.dart' show favouriteItems;
import '../../widgets/panels.dart';
import '../../widgets/toast.dart';

/// `#/admin/favourites` - the admin or cashier picks up to ten pages for the
/// favourite menu in the top bar and puts them in order.
class AdminFavouritesScreen extends StatefulWidget {
  const AdminFavouritesScreen({super.key});

  @override
  State<AdminFavouritesScreen> createState() => _AdminFavouritesScreenState();
}

class _AdminFavouritesScreenState extends State<AdminFavouritesScreen> {
  /// What is picked now; null until the saved list arrived.
  List<String>? _picked;
  List<String> _saved = const [];
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final menu = FavouriteMenu.instance;
    if (_failed) setState(() => _failed = false);
    if (!menu.loaded) await menu.load();
    if (!mounted) return;
    setState(() {
      _failed = !menu.loaded;
      if (menu.loaded) _show(menu.targets);
    });
  }

  /// Pages this person can no longer open are left out, so they do not use up
  /// one of the ten places.
  void _show(List<String> targets) {
    _saved = [for (final i in favouriteItems(targets, StateScope.read(context).mayOpen)) i.target];
    _picked = [..._saved];
  }

  void _toggle(String target) {
    final p = _picked!;
    if (!p.contains(target) && p.length >= FavouriteMenu.max) {
      showToast(gt('You can pick 10 pages. Take one out first.'), 'error');
      return;
    }
    setState(() => p.contains(target) ? p.remove(target) : p.add(target));
  }

  void _move(int from, int to) => setState(() => _picked!.insert(to, _picked!.removeAt(from)));

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await FavouriteMenu.instance.save([..._picked!]);
      if (!mounted) return;
      setState(() => _saved = [..._picked!]);
      showToast(gt('Favourite menu saved'));
    } on ApiException catch (e) {
      showToast(e.message, 'error');
    } catch (_) {
      showToast(gt('The server could not be reached. Try again.'), 'error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _iconBtn(String icon, String tip, VoidCallback? onTap) => Tooltip(
        message: gt(tip),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: _busy ? null : onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Center(
                child: AppIcon(icon, size: 16, color: onTap == null ? AppColors.line : AppColors.ink2)),
          ),
        ),
      );

  Widget _row(int n, MenuItem i, int last) => Container(
        height: 50,
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.line))),
        child: Row(children: [
          SizedBox(
              width: 26,
              child: Text('${n + 1}',
                  style: const TextStyle(
                      fontFamily: AppTheme.uiFont, fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink3))),
          AppIcon(i.icon, size: 17, color: AppColors.navy),
          const SizedBox(width: 10),
          Expanded(
            child: Text(gt(i.label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontFamily: AppTheme.uiFont, fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.ink)),
          ),
          _iconBtn('up', 'Move up', n == 0 ? null : () => _move(n, n - 1)),
          _iconBtn('down', 'Move down', n == last ? null : () => _move(n, n + 1)),
          _iconBtn('close', 'Remove', () => _toggle(i.target)),
        ]),
      );

  List<Widget> _body(bool Function(String route) may) {
    if (_failed) return [ErrorRetry(message: gt('The server could not be reached. Try again.'), onRetry: _load)];
    final picked = _picked;
    if (picked == null) return const [SkeletonRows(rows: 8)];
    final changed = !listEquals(picked, _saved);
    final save = AppButton(gt(changed ? 'Save' : 'No changes'),
        block: true, loading: _busy, disabled: !changed, onTap: changed && !_busy ? _save : null);
    return [
      const SizedBox(height: 16),
      Hint(gt('Tap a page below to add it or take it out. This menu is only yours: it opens on every counter where you sign in.')),
      const SizedBox(height: 12),
      CardPanel(
        title: '${gt('My favourite menu')} (${picked.length} / ${FavouriteMenu.max})',
        child: Material(
          color: Colors.transparent,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (picked.isEmpty)
              Text(gt('No favourites yet. Pick the pages you use most, up to 10.'),
                  style: const TextStyle(fontFamily: AppTheme.uiFont, fontSize: 13.5, color: AppColors.ink2)),
            for (var n = 0; n < picked.length; n++)
              if (menuItemOf(picked[n]) case final i?) _row(n, i, picked.length - 1),
            const SizedBox(height: 14),
            save,
          ]),
        ),
      ),
      for (final g in menuFor(may)) ...[
        const SizedBox(height: 12),
        CardPanel(
          title: gt(g.label),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final i in g.items)
              if (i.target != hiddenSettingsRoute || MasterLock.instance.isOpen)
                AppChip(gt(i.label),
                    selected: picked.contains(i.target), onTap: _busy ? null : () => _toggle(i.target)),
          ]),
        ),
      ],
      const SizedBox(height: 14),
      save,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final may = StateScope.of(context).mayOpen;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
              title: gt('Favourite menu'),
              sub: gt('Pick up to 10 pages for your own quick menu'),
              bell: false),
          ScreenScroll(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _body(may)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
