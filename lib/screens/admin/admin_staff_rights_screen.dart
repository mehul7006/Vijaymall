import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
import '../../data/staff_rights.dart';
import '../../nav/nav.dart';
import '../../provider/state_scope.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/panels.dart';
import '../../widgets/toast.dart';

class _Cashier {
  _Cashier(Map j)
      : id = '${j['id']}',
        name = '${j['name'] ?? ''}'.trim().isEmpty ? '${j['email'] ?? ''}' : '${j['name']}',
        active = j['active'] == true,
        rights = {for (final r in (j['rights'] as List? ?? const [])) '$r'};
  final String id, name;
  final bool active;
  final Set<String> rights;
}

/// `#/admin/staff-rights` - the admin ticks what each cashier may do.
class AdminStaffRightsScreen extends StatefulWidget {
  const AdminStaffRightsScreen({super.key});

  @override
  State<AdminStaffRightsScreen> createState() => _AdminStaffRightsScreenState();
}

class _AdminStaffRightsScreenState extends State<AdminStaffRightsScreen> {
  static const _path = '/admin/staff-rights';

  List<_Cashier>? _cashiers;
  Set<String> _usual = const {};

  /// Right -> the right it only works together with.
  Map<String, String> _needs = const {};
  String? _id;
  Set<String> _picked = {};
  bool _forAll = false;
  bool _busy = false;
  String? _error;

  _Cashier? get _current => _cashiers?.where((c) => c.id == _id).firstOrNull;
  bool get _changed => _current != null && (_forAll || !setEquals(_picked, _current!.rights));

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _take(dynamic j) {
    final m = j as Map;
    final rights = (m['rights'] as List).cast<Map>();
    _usual = {for (final r in rights) if (r['builtIn'] == true) '${r['key']}'};
    _needs = {for (final r in rights) if (r['needs'] != null) '${r['key']}': '${r['needs']}'};
    _cashiers = [for (final c in (m['cashiers'] as List)) _Cashier(c as Map)];
    if (_current == null) _id = _cashiers!.firstOrNull?.id;
    _picked = {...?_current?.rights};
    _forAll = false;
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final j = await Api.instance.client.get(_path);
      if (mounted) setState(() => _take(j));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = gt('The server could not be reached. Try again.'));
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final j = await Api.instance.client.put(_path, body: {
        'cashierIds': _forAll ? [for (final c in _cashiers!) c.id] : [_id],
        'rights': _picked.toList(),
      });
      if (!mounted) return;
      setState(() => _take(j));
      showToast(gt('Cashier rights saved'));
    } on ApiException catch (e) {
      showToast(e.message, 'error');
    } catch (_) {
      showToast(gt('The server could not be reached. Try again.'), 'error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _choose(_Cashier c) {
    if (c.id == _id) return;
    if (_changed) {
      showToast(gt('Save or undo your changes first.'), 'error');
      return;
    }
    setState(() {
      _id = c.id;
      _picked = {...c.rights};
    });
  }

  void _tick(String key, bool on) => setState(() {
        if (on) {
          _picked.add(key);
        } else {
          _picked.remove(key);
          // what only works together with it goes too
          _picked.removeWhere((k) => _needs[k] == key);
        }
      });

  static String _nameOf(String key) {
    for (final g in staffRightGroups) {
      for (final r in g.$2) {
        if (r.$1 == key) return r.$2;
      }
    }
    return key;
  }

  Widget _line((String, String, String) r) {
    final on = _picked.contains(r.$1);
    final needs = _needs[r.$1];
    final blocked = needs != null && !_picked.contains(needs);
    final help = blocked ? '${gt('Needs')}: ${gt(_nameOf(needs))}' : (r.$3.isEmpty ? '' : gt(r.$3));
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: _busy || blocked ? null : () => _tick(r.$1, !on),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Checkbox(
              value: on,
              activeColor: AppColors.green,
              onChanged: _busy || blocked ? null : (v) => _tick(r.$1, v ?? false)),
          const SizedBox(width: 4),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(gt(r.$2),
                  style: TextStyle(
                      fontFamily: AppTheme.uiFont,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: blocked ? AppColors.ink3 : AppColors.ink)),
              if (help.isNotEmpty)
                Text(help,
                    style: const TextStyle(fontFamily: AppTheme.uiFont, fontSize: 12.5, color: AppColors.ink3)),
            ]),
          ),
        ]),
      ),
    );
  }

  List<Widget> _body() {
    if (_error != null) return [const SizedBox(height: 16), ErrorRetry(message: _error!, onRetry: _load)];
    final list = _cashiers;
    if (list == null) return const [SizedBox(height: 16), SkeletonRows(rows: 8)];
    if (list.isEmpty) {
      return [
        const SizedBox(height: 16),
        EmptyState(icon: 'users', title: gt('Cashier rights'), copy: gt('There is no cashier yet. Add one on the Staff page.')),
        AppButton(gt('Staff'), onTap: () => go('/admin/staff')),
      ];
    }
    final save = Row(children: [
      Expanded(
          child: AppButton(gt(_changed ? 'Save' : 'No changes'),
              block: true, loading: _busy, disabled: !_changed, onTap: _changed && !_busy ? _save : null)),
      if (_changed) ...[
        const SizedBox(width: 10),
        AppButton(gt('Undo changes'),
            variant: BtnVariant.secondary,
            onTap: _busy
                ? null
                : () => setState(() {
                      _picked = {..._current!.rights};
                      _forAll = false;
                    })),
      ],
    ]);
    return [
      const SizedBox(height: 16),
      Hint(gt('Tick a function to give it, take the tick away to remove it, then press Save. It works at once, also when the cashier is signed in.')),
      const SizedBox(height: 12),
      CardPanel(
        title: gt('Choose the cashier'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in list)
              AppChip(c.active ? c.name : '${c.name} (${gt('Disabled')})', selected: c.id == _id, onTap: _busy ? null : () => _choose(c)),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            AppButton(gt('Give everything'),
                size: BtnSize.sm,
                variant: BtnVariant.secondary,
                onTap: _busy ? null : () => setState(() => _picked = {for (final g in staffRightGroups) for (final r in g.$2) r.$1})),
            AppButton(gt('Usual rights'),
                size: BtnSize.sm,
                variant: BtnVariant.secondary,
                onTap: _busy ? null : () => setState(() => _picked = {..._usual})),
          ]),
          if (list.length > 1)
            Material(
              color: Colors.transparent,
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: AppColors.green,
                value: _forAll,
                onChanged: _busy ? null : (v) => setState(() => _forAll = v ?? false),
                title: Text(gt('Give the same rights to all cashiers'),
                    style: const TextStyle(fontFamily: AppTheme.uiFont, fontSize: 14, fontWeight: FontWeight.w700)),
              ),
            ),
          const SizedBox(height: 12),
          save,
        ]),
      ),
      for (final g in staffRightGroups) ...[
        const SizedBox(height: 12),
        CardPanel(
          title: gt(g.$1),
          child: Material(
            color: Colors.transparent,
            child: LayoutBuilder(builder: (context, c) {
              final two = c.maxWidth >= 640;
              final w = two ? (c.maxWidth - 20) / 2 - .01 : c.maxWidth;
              return Wrap(spacing: 20, children: [for (final r in g.$2) SizedBox(width: w, child: _line(r))]);
            }),
          ),
        ),
      ],
      const SizedBox(height: 12),
      Hint(gt('Only the admin can always do these: shop settings, payment methods, staff logins and rights, shortcut keys, audit log and updates.')),
      const SizedBox(height: 14),
      save,
    ];
  }

  @override
  Widget build(BuildContext context) {
    StateScope.of(context); // rebuild when the language changes
    return Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(children: [
            AdminHead(title: gt('Cashier rights'), sub: gt('Tick what each cashier may do'), bell: false),
            ScreenScroll(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _body()),
                ),
              ),
            ),
          ]),
        ),
      );
  }
}
