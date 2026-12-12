import 'package:flutter/material.dart';
import '../../../data/validators.dart';
import '../../../data/api/api_exception.dart';

import '../../../provider/state_scope.dart';
import '../../../state/app_state.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/fields.dart';
import '../../../widgets/panels.dart';
import '../../../widgets/sheet.dart';
import '../../../widgets/toast.dart';
import '../../../state/gu_strings.dart';

/// §3.14 `Delivery address` — pick a saved address or add a new one.
void showAddressSheet(BuildContext context) {
  showAppSheet<void>(
    context: context,
    title: gt('Delivery address'),
    sub: gt('Where should we deliver this order?'),
    builder: (ctx) => const _AddressesBody(),
    footer: Builder(
      builder: (c) => AppButton(
        'Done',
        variant: BtnVariant.secondary,
        block: true,
        onTap: () => Navigator.of(c).maybePop(),
      ),
    ),
  );
}

class _AddressesBody extends StatefulWidget {
  const _AddressesBody();

  @override
  State<_AddressesBody> createState() => _AddressesBodyState();
}

class _AddressesBodyState extends State<_AddressesBody> {
  final _label = TextEditingController();
  final _phone = TextEditingController();
  final _houseNo = TextEditingController();
  final _society = TextEditingController();
  final _area = TextEditingController();
  final _landmark = TextEditingController();
  final _postOffice = TextEditingController();
  final _city = TextEditingController();
  final _pincode = TextEditingController();

  /// Error under each field, keyed by the backend's field name.
  final Map<String, String> _err = {};

  String? _e(String f) => (_err[f] ?? '').isEmpty ? null : _err[f];
  void _clear(String f) {
    if (_err.containsKey(f)) setState(() => _err.remove(f));
  }

  @override
  void dispose() {
    for (final c in [
      _label,
      _phone,
      _houseNo,
      _society,
      _area,
      _landmark,
      _postOffice,
      _city,
      _pincode,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final st = StateScope.read(context);
    final d = digits(_phone.text);
    // Prototype stores the phone as `first5 last5`.
    final phone = d.length == 10 ? '${d.substring(0, 5)} ${d.substring(5)}' : _phone.text;

    // Validate every field up front so all problems show at once; the limits
    // match the backend's `AddressInput`.
    final errs = <String, String>{
      'houseNo': Validators.text(_houseNo.text,
              label: 'House / flat number', required: true, max: 60) ??
          '',
      'society': Validators.text(_society.text,
              label: 'Society / building', max: 120) ??
          '',
      'area': Validators.text(_area.text,
              label: 'Area', required: true, max: 80) ??
          '',
      'landmark': Validators.text(_landmark.text, label: 'Landmark', max: 120) ??
          '',
      'postOffice':
          Validators.text(_postOffice.text, label: 'Post office', max: 80) ?? '',
      'city': Validators.text(_city.text,
              label: 'City', required: true, max: 80) ??
          '',
      'pincode': Validators.pincode(_pincode.text, required: true) ?? '',
      'phone': Validators.mobile(d) ?? '',
    }..removeWhere((_, v) => v.isEmpty);
    if (errs.isNotEmpty) {
      setState(() => _err
        ..clear()
        ..addAll(errs.map((k, v) => MapEntry(k, gt(v)))));
      return;
    }

    final err = st.addAddress(
      _label.text,
      phone,
      houseNo: _houseNo.text,
      society: _society.text,
      area: _area.text,
      landmark: _landmark.text,
      postOffice: _postOffice.text,
      city: _city.text,
      pincode: _pincode.text,
    );
    if (err != null) {
      // Safety net — the checks above mirror `addAddress`'s own rules.
      final f = err.contains('phone')
          ? 'phone'
          : err.contains('area')
              ? 'area'
              : err.contains('city')
                  ? 'city'
                  : err.contains('pincode')
                      ? 'pincode'
                      : 'houseNo';
      setState(() => _err[f] = gt(err));
      return;
    }
    // Backend mode: wait for the server and highlight any rejected field.
    final newId = st.addresses.last.id;
    final sync = st.addressSync;
    if (sync != null) {
      final e = await sync;
      if (!mounted) return;
      if (e != null && e.isValidation) {
        final f = ApiException.takeFields();
        st.dropLocalAddress(newId);
        setState(() {
          _err.clear();
          for (final k in [
            'houseNo',
            'society',
            'area',
            'landmark',
            'postOffice',
            'city',
            'pincode',
          ]) {
            final m = ApiException.fieldError(f, [k]);
            if (m != null) _err[k] = m;
          }
          final m = ApiException.fieldError(f, ['phone', 'mobile']);
          if (m != null) _err['phone'] = m;
          if (_err.isEmpty) _err['houseNo'] = e.message;
        });
        return;
      }
    }
    // Success: push + select, close the sheet, toast.
    st.selectAddress(st.addresses.last.id);
    Navigator.of(context).maybePop();
    showToast(gt('Address saved'));
  }

  @override
  Widget build(BuildContext context) {
    final st = StateScope.of(context);
    final selectedId = st.flow.selectedAddressId;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (st.addresses.isEmpty) ...[
          const EmptyState(
            icon: 'pin',
            title: 'No saved addresses yet',
            copy: 'Add a delivery address below to continue.',
          ),
        ],
        for (final a in st.addresses) ...[
          SheetOption(
            title: a.isDefault ? '${a.label} · ${gt('Default')}' : a.label,
            sub: a.phone.isEmpty ? a.full : '${a.full} · ${a.phone}',
            selected: a.id == selectedId,
            onTap: () {
              st.selectAddress(a.id);
              Navigator.of(context).maybePop();
              showToast('Delivering to ${a.label}');
            },
          ),
          if (st.backendMode)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (!a.isDefault)
                  TextButton(
                    style: TextButton.styleFrom(
                        minimumSize: const Size(64, 44)),
                    onPressed: () async {
                      final err = await st.makeDefaultAddress(a.id);
                      if (err != null) showToast(err, 'error');
                    },
                    child: Text(gt('Make default')),
                  ),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
                  onPressed: () => st.removeAddress(a.id),
                  child: Text(gt('Delete'),
                      style: const TextStyle(color: AppColors.red)),
                ),
              ],
            ),
        ],

        // `.field-row` add-address form.
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
        Text(gt('Add another address'),
          style: const TextStyle(
            fontFamily: AppTheme.uiFont,
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 10),
        FieldRow(
          children: [
              AppField(
                label: gt('Label'),
                controller: _label,
                placeholder: gt('Work'),
                maxLength: 20,
              ),
              AppField(
                label: gt('Phone (optional)'),
                controller: _phone,
                numeric: true,
                maxLength: 12,
                placeholder: '98765 43210',
                error: _e('phone'),
                onChanged: (_) => _clear('phone'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        FieldRow(
          children: [
            AppField(
              label: gt('House / Flat no.'),
              controller: _houseNo,
              placeholder: 'B-402',
              maxLength: 60,
              error: _e('houseNo'),
              onChanged: (_) => _clear('houseNo'),
            ),
            AppField(
              label: gt('Society / Building'),
              controller: _society,
              placeholder: gt('Society, building or street'),
              maxLength: 120,
              error: _e('society'),
              onChanged: (_) => _clear('society'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FieldRow(
          children: [
            AppField(
              label: gt('Area'),
              controller: _area,
              placeholder: gt('Locality'),
              maxLength: 80,
              error: _e('area'),
              onChanged: (_) => _clear('area'),
            ),
            AppField(
              label: gt('Landmark (optional)'),
              controller: _landmark,
              placeholder: gt('Near temple, school…'),
              maxLength: 120,
              error: _e('landmark'),
              onChanged: (_) => _clear('landmark'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FieldRow(
          children: [
            AppField(
              label: gt('Post office (optional)'),
              controller: _postOffice,
              placeholder: gt('Post office'),
              maxLength: 80,
              error: _e('postOffice'),
              onChanged: (_) => _clear('postOffice'),
            ),
            AppField(
              label: gt('City'),
              controller: _city,
              placeholder: gt('City / village'),
              maxLength: 80,
              error: _e('city'),
              onChanged: (_) => _clear('city'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        AppField(
          label: gt('Pincode'),
          controller: _pincode,
          numeric: true,
          maxLength: 6,
          placeholder: '390007',
          error: _e('pincode'),
          onChanged: (_) => _clear('pincode'),
        ),
        const SizedBox(height: 14),
        AppButton(
          'Save address',
          icon: 'plus',
          block: true,
          onTap: _save,
        ),
            ],
          ),
        ),
      ],
    );
  }
}
