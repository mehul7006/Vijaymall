import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/shortcut_hub.dart';
import '../../data/shortcuts.dart';
import '../../nav/nav.dart';
import '../../provider/state_scope.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/buttons.dart';
import '../../widgets/sheet.dart';

/// Keys are written on the buttons where there is a keyboard: a PC screen, not
/// a phone.
bool showKeyHints(BuildContext context) =>
    kIsWeb && MediaQuery.of(context).size.width >= 900;

/// A key drawn like a key: `Ctrl+P`. Empty: "No key".
class KeyCap extends StatelessWidget {
  const KeyCap(this.combo, {super.key, this.active = false});
  final String combo;
  final bool active;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.goldTint : AppColors.bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? AppColors.goldInk : AppColors.line, width: 1.5),
        ),
        child: Text(combo.isEmpty ? gt('No key') : combo.replaceAll('+', ' + '),
            textAlign: TextAlign.center,
            style: TextStyle(
                fontFamily: AppTheme.uiFont,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: combo.isEmpty ? AppColors.ink3 : AppColors.ink)),
      );
}

/// Every key that is set and that this person may use. A tap on a line does the
/// same as its key.
Future<void> showShortcutList(BuildContext context) {
  final state = StateScope.read(context);
  final onTill = Nav.instance.route.split('?').first == '/admin/pos';
  final keys = ShopKeys.instance.all;
  bool allowed(KeyAction a) => a.route == null || state.mayOpen(a.route!);
  return showAppSheet<void>(
    context: context,
    title: gt('Shortcut keys'),
    sub: gt('Press the key, or tap a line here to do it now.'),
    maxWidth: 1000,
    builder: (ctx) {
      void run(String combo) {
        Navigator.of(ctx).pop();
        // after the list is gone, exactly as if the key was pressed
        Future.delayed(const Duration(milliseconds: 350), () => ShortcutHub.instance.press(combo));
      }

      Widget line(KeyAction a, double w) => SizedBox(
            width: w,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => run(keys[a.id]!),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                child: Row(children: [
                  Expanded(
                      child: Text(gt(a.label),
                          style: const TextStyle(
                              fontFamily: AppTheme.uiFont, fontSize: 14, color: AppColors.ink))),
                  const SizedBox(width: 8),
                  KeyCap(keys[a.id]!),
                ]),
              ),
            ),
          );

      List<Widget> part(String title, List<KeyAction> list) {
        final shown = [for (final a in list) if (keys[a.id]!.isNotEmpty && allowed(a)) a];
        if (shown.isEmpty) return const [];
        return [
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 6),
            child: Text(gt(title),
                style: const TextStyle(
                    fontFamily: AppTheme.uiFont,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink)),
          ),
          LayoutBuilder(builder: (context, c) {
            final n = c.maxWidth >= 880 ? 3 : c.maxWidth >= 560 ? 2 : 1;
            final w = (c.maxWidth - 20 * (n - 1)) / n - .01;
            return Wrap(spacing: 20, children: [for (final a in shown) line(a, w)]);
          }),
        ];
      }

      return Material(
        color: Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (onTill) ...part('On the POS page', posKeys),
            ...part('On every page', [...appKeys, if (!onTill) posKeys.firstWhere((a) => a.id == 'pos.keys')]),
            ...part('Do something quickly', quickKeys),
            ...part('Open a page', pageKeys),
            if (state.adminPagesAllowed) ...[
              const SizedBox(height: 16),
              AppButton(gt('Change the keys'), variant: BtnVariant.secondary, onTap: () {
                Navigator.of(ctx).pop();
                go('/admin/shortcuts');
              }),
            ],
          ],
        ),
      );
    },
  );
}
