import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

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

/// Every key that is set, for the cashier.
Future<void> showShortcutList(BuildContext context) {
  final admin = StateScope.read(context).adminPagesAllowed;
  final keys = ShopKeys.instance.all;
  Widget head(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(gt(t),
            style: const TextStyle(
                fontFamily: AppTheme.uiFont,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.ink)),
      );
  Widget rows(List<KeyAction> list) => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth >= 760 ? (c.maxWidth - 24) / 2 : c.maxWidth;
        return Wrap(spacing: 24, children: [
          for (final a in list)
            if (keys[a.id]!.isNotEmpty)
              SizedBox(
                width: w,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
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
        ]);
      });
  return showAppSheet<void>(
    context: context,
    title: gt('Shortcut keys'),
    sub: gt(admin
        ? 'The same keys work on every counter of the shop.'
        : 'The same keys work on every counter of the shop. An admin can change them.'),
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        head('On the POS page'),
        rows(posKeys),
        head('Open a page'),
        rows([
          for (final a in pageKeys)
            if (admin || const ['page.pos', 'page.orders', 'page.shift'].contains(a.id)) a,
        ]),
        if (admin) ...[
          const SizedBox(height: 16),
          AppButton(gt('Change the keys'), variant: BtnVariant.secondary, onTap: () {
            Navigator.of(ctx).pop();
            go('/admin/shortcuts');
          }),
        ],
      ],
    ),
  );
}
