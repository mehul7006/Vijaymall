import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart';
import '../../provider/state_scope.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/buttons.dart';
import '../../widgets/controls.dart';
import '../../widgets/fields.dart';
import '../../widgets/panels.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';

/// Edits what every pack of a product shares - names, description, category
/// and the on/off and coin flags - in one call
/// (`PUT /admin/product-groups/{id}`). [variantId] is any pack of the
/// product; its `productGroupId` is read first. Returns true when saved.
Future<bool> showProductGroupEditSheet(BuildContext context, String variantId) async {
  final ok = await showAppSheet<bool>(
    context: context,
    title: gt('Edit product (all packs)'),
    sub: gt('Name, description, category and switches shared by every pack'),
    builder: (_) => _GroupForm(variantId: variantId),
  );
  return ok == true;
}

TextStyle _t(double size, FontWeight w, Color c) =>
    TextStyle(fontFamily: AppTheme.uiFont, fontSize: size, fontWeight: w, color: c, height: 1.35);

class _GroupForm extends StatefulWidget {
  const _GroupForm({required this.variantId});

  final String variantId;

  @override
  State<_GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends State<_GroupForm> {
  final _nameEn = TextEditingController();
  final _nameGu = TextEditingController();
  final _desc = TextEditingController();
  String? _groupId;
  String? _categoryId;
  bool _active = true;
  bool _activeTouched = false;
  bool _hotSale = false;
  String? _hotStart;
  String? _hotEnd;
  bool _earns = true;
  bool _redeem = true;
  bool _loading = true;
  bool _busy = false;
  String? _loadError;
  Map<String, String> _err = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameEn.dispose();
    _nameGu.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final p = await Api.instance.admin.getProduct(widget.variantId);
      if (!mounted) return;
      setState(() {
        _groupId = p.productGroupId;
        _categoryId = p.categoryId;
        _nameEn.text = p.nameEn ?? '';
        _nameGu.text = p.nameGu ?? '';
        _desc.text = p.description ?? '';
        _active = p.active;
        _hotSale = p.hotSale;
        _hotStart = p.hotStart;
        _hotEnd = p.hotEnd;
        _earns = p.earnsCoins;
        _redeem = p.coinRedeemable;
        _loading = false;
        if ((_groupId ?? '').isEmpty) {
          _loadError = gt('This product has no product group on the server yet. Use the full edit screen.');
        }
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = gt(e.message);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = gt('Could not load the product.');
        });
      }
    }
  }

  Future<void> _save() async {
    final err = <String, String>{};
    if (_nameEn.text.trim().isEmpty) err['nameEn'] = gt('Enter the English name');
    if (_nameGu.text.trim().isEmpty) err['nameGu'] = gt('Enter the Gujarati name');
    if ((_categoryId ?? '').isEmpty) err['categoryId'] = gt('Choose the category');
    if (err.isNotEmpty) {
      setState(() => _err = err);
      return;
    }
    setState(() {
      _busy = true;
      _err = {};
    });
    try {
      await Api.instance.client.put('/admin/product-groups/$_groupId', body: {
        'categoryId': _categoryId,
        'nameEn': _nameEn.text.trim(),
        'nameGu': _nameGu.text.trim(),
        'description': _desc.text.trim(),
        'earnsCoins': _earns,
        'coinRedeemable': _redeem,
        // the server clears the hot-sale window when these are missing
        'hotSale': _hotSale,
        if (_hotStart != null) 'hotStart': _hotStart,
        if (_hotEnd != null) 'hotEnd': _hotEnd,
        // left out = every pack keeps its own on/off
        if (_activeTouched) 'active': _active,
      });
      if (!mounted) return;
      showToast(gt('Product saved'), 'success');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _err = e.fields.isEmpty ? {'_': gt(e.message)} : {for (final f in e.fields.entries) f.key: gt(f.value)};
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _err = {'_': gt('Could not save the product.')};
      });
    }
  }

  Widget _switch(String label, bool v, ValueChanged<bool> on) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(label, style: _t(13.5, FontWeight.w700, AppColors.ink)),
        value: v,
        onChanged: (x) => setState(() => on(x)),
      );

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator(color: AppColors.red)),
      );
    }
    if (_loadError != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Hint(_loadError!),
          const SizedBox(height: 10),
          AppButton(gt('Retry'), variant: BtnVariant.secondary, onTap: _load),
        ]),
      );
    }
    final cats = StateScope.read(context).categories;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppField(label: gt('Name (English)'), controller: _nameEn, maxLength: 200, error: _err['nameEn']),
          const SizedBox(height: 8),
          AppField(label: gt('Name (Gujarati)'), controller: _nameGu, maxLength: 200, error: _err['nameGu']),
          const SizedBox(height: 8),
          AppField(label: gt('Description (optional)'), controller: _desc, maxLength: 2000, error: _err['description']),
          const SizedBox(height: 12),
          Text(gt('Category'), style: _t(13, FontWeight.w800, AppColors.ink2)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in cats)
              AppChip(c.name, small: true, selected: _categoryId == c.id, onTap: () => setState(() => _categoryId = c.id)),
          ]),
          if (_err['categoryId'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(_err['categoryId']!, style: _t(12, FontWeight.w700, AppColors.red)),
            ),
          const SizedBox(height: 8),
          _switch(gt('On sale (all packs)'), _active, (x) {
            _active = x;
            _activeTouched = true;
          }),
          _switch(gt('Earns coins'), _earns, (x) => _earns = x),
          _switch(gt('Coins can be used'), _redeem, (x) => _redeem = x),
          if (_err['_'] != null) ...[
            const SizedBox(height: 6),
            Text(_err['_']!, style: _t(12.5, FontWeight.w700, AppColors.red)),
          ],
          const SizedBox(height: 12),
          AppButton(gt('Save for all packs'), block: true, loading: _busy, onTap: _busy ? null : _save),
        ]),
      ),
    );
  }
}
