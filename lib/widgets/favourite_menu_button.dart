import 'dart:async' show unawaited;

import 'package:flutter/material.dart';

import '../data/api/system_api.dart' show MasterLock, hiddenSettingsRoute;
import '../data/favourite_menu.dart';
import '../data/shortcuts.dart';
import '../nav/admin_menu.dart';
import '../nav/nav.dart';
import '../provider/state_scope.dart';
import '../screens/admin/pos_shortcuts.dart' show KeyCap, showKeyHints, showShortcutList;
import '../state/gu_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'app_icon.dart';
import 'buttons.dart';
import 'hover_label.dart';
import 'popover.dart';

BuildContext? _anchor;

/// Opens (or closes) the favourite menu under its button in the top bar.
void openFavouriteMenu() {
  final a = _anchor;
  if (a == null || !a.mounted) return;
  if (!FavouriteMenu.instance.loaded) unawaited(FavouriteMenu.instance.load());
  final state = StateScope.read(a);
  unawaited(showTopBarPanel(
    anchor: a,
    tag: 'favourites',
    width: 360,
    maxHeightFactor: .9,
    builder: (_) => _FavouritePanel(may: state.mayOpen),
  ));
}

/// The favourite pages this person can open now, in their own order.
List<MenuItem> favouriteItems(List<String> targets, bool Function(String route) may) => [
      for (final t in targets)
        if (t != hiddenSettingsRoute || MasterLock.instance.isOpen)
          if (may(t))
            if (menuItemOf(t) case final i?) i,
    ];

/// The star button left of the language switch.
class FavouriteMenuButton extends StatefulWidget {
  const FavouriteMenuButton({super.key, this.showLabel = true});

  /// False on a narrow window: only the star.
  final bool showLabel;

  @override
  State<FavouriteMenuButton> createState() => _FavouriteMenuButtonState();
}

class _FavouriteMenuButtonState extends State<FavouriteMenuButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    _anchor = context;
    // not a Tooltip: the top bar has no Overlay above it, a Tooltip crashes there
    return HoverLabel(
      message: gt('My favourite menu'),
      child: Semantics(
        button: true,
        label: gt('My favourite menu'),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: openFavouriteMenu,
            child: Container(
              height: 40,
              constraints: const BoxConstraints(minWidth: 40),
              padding: EdgeInsets.symmetric(horizontal: widget.showLabel ? 12 : 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: _hover ? .24 : .14),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: Colors.white.withValues(alpha: .3)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const AppIcon('star', size: 17, color: AppColors.gold2),
                if (widget.showLabel) ...[
                  const SizedBox(width: 7),
                  Text(gt('Favourites'),
                      style: const TextStyle(
                          fontFamily: AppTheme.uiFont,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.white)),
                  const SizedBox(width: 5),
                  const AppIcon('down', size: 12, color: AppColors.white),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _FavouritePanel extends StatelessWidget {
  const _FavouritePanel({required this.may});
  final bool Function(String route) may;

  @override
  Widget build(BuildContext context) {
    void leave(void Function() then) {
      Navigator.of(context).pop();
      then();
    }

    return ListenableBuilder(
      listenable: Listenable.merge([FavouriteMenu.instance, ShopKeys.instance, MasterLock.instance]),
      builder: (context, _) {
        final items = favouriteItems(FavouriteMenu.instance.targets, may);
        final hints = showKeyHints(context);
        // ten lines fit on a small laptop screen without scrolling
        final tight = MediaQuery.sizeOf(context).height < 760;
        return PanelShell(
          title: 'My favourite menu',
          bodyPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          footer: Row(children: [
            Expanded(
              child: AppButton(gt('Set favourite menu'),
                  size: BtnSize.sm, onTap: () => leave(() => go('/admin/favourites'))),
            ),
            if (hints) ...[
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(gt('All shortcut keys'), size: BtnSize.sm, variant: BtnVariant.secondary,
                    onTap: () => leave(() {
                          final ctx = rootSheetContext;
                          if (ctx != null) unawaited(showShortcutList(ctx));
                        })),
              ),
            ],
          ]),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                    gt(FavouriteMenu.instance.loaded
                        ? 'No favourites yet. Pick the pages you use most, up to 10.'
                        : 'Loading…'),
                    style: const TextStyle(
                        fontFamily: AppTheme.uiFont, fontSize: 13.5, color: AppColors.ink2)),
              ),
            for (final i in items)
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => leave(() => go(i.target)),
                child: SizedBox(
                  height: tight ? 42 : 48,
                  child: Row(children: [
                    const SizedBox(width: 8),
                    AppIcon(i.icon, size: 17, color: AppColors.navy),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(gt(i.label),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontFamily: AppTheme.uiFont,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink)),
                    ),
                    if (hints && ShopKeys.instance.keyOfRoute(i.target).isNotEmpty)
                      KeyCap(ShopKeys.instance.keyOfRoute(i.target)),
                    const SizedBox(width: 6),
                  ]),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Text('${gt('To change this list')}: ${gt('Settings')} › ${gt('Favourite menu')}',
                  style: const TextStyle(
                      fontFamily: AppTheme.uiFont, fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.ink3)),
            ),
          ]),
        );
      },
    );
  }
}
