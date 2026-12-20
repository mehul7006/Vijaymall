import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/toast.dart';

String _dmy(String ymd) => ymd.length == 10 ? '${ymd.substring(8)}-${ymd.substring(5, 7)}-${ymd.substring(0, 4)}' : ymd;

String _rupees(int paise) {
  final a = paise.abs();
  return '${paise < 0 ? '-' : ''}${a ~/ 100}${a % 100 == 0 ? '' : '.${(a % 100).toString().padLeft(2, '0')}'}';
}

/// "1,250.50" / "-300" -> paise; null when empty or not a number.
int? _paise(String t) {
  final s = t.replaceAll(',', '').replaceAll('₹', '').trim();
  if (s.isEmpty) return null;
  final v = double.tryParse(s);
  return v == null ? null : (v * 100).round();
}

Widget _amountField(TextEditingController c, String label, String? help) => TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]'))],
      decoration: InputDecoration(
        isDense: true,
        labelText: label,
        prefixText: '₹ ',
        helperText: help,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );

Widget _noteField(TextEditingController c) => TextField(
      controller: c,
      maxLength: 120,
      decoration: InputDecoration(
        isDense: true,
        labelText: gt('Note (optional)'),
        hintText: gt('For example: as per bank passbook'),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );

/// Changes the day book's opening cash and bank of [date] (yyyy-MM-dd) to
/// the real figures. True when something was saved.
Future<bool> showDayBookOpeningDialog(BuildContext context,
    {required String date, required int cashPaise, required int bankPaise, bool bankOnly = false}) async {
  final cash = TextEditingController(text: _rupees(cashPaise));
  final bank = TextEditingController(text: _rupees(bankPaise));
  final note = TextEditingController();
  List<Map<String, dynamic>> banks = const [];
  String? bankId;
  try {
    final raw = await Api.instance.client.get('/admin/money-accounts', query: {'kind': 'BANK', 'active': 'true', 'size': '50'});
    banks = ((raw as Map)['items'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    if (banks.isNotEmpty) bankId = banks.first['id'] as String?;
  } catch (_) {}
  if (!context.mounted) return false;
  var saving = false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      Future<void> save() async {
        final c = bankOnly ? null : _paise(cash.text), b = _paise(bank.text);
        if (c == null && b == null) {
          showToast(gt('Enter the cash or bank amount'), 'error');
          return;
        }
        set(() => saving = true);
        try {
          await Api.instance.client.post('/admin/reports/day-book/opening', body: {
            'date': date,
            if (c != null && c != cashPaise) 'cashPaise': c,
            if (b != null && b != bankPaise) 'bankPaise': b,
            if (b != null && b != bankPaise && bankId != null) 'bankAccountId': bankId,
            'note': note.text.trim(),
          });
          if (ctx.mounted) Navigator.of(ctx).pop(true);
        } on ApiException catch (e) {
          showToast(gt(ApiException.fieldError(e.fields, ['cashPaise', 'bankPaise', 'bankAccountId', 'date', 'note', 'amount']) ?? e.message), 'error');
          set(() => saving = false);
        } catch (_) {
          showToast(gt('Could not save. Please try again.'), 'error');
          set(() => saving = false);
        }
      }

      return AlertDialog(
        title: Text('${gt('Opening balance of')} ${_dmy(date)}'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(gt('Enter the real figures: the cash counted in the drawer and the balance in your bank passbook at the start of this day. The difference is saved as "Opening balance changed", so the day before closes at this figure and every later day follows.'),
                  style: const TextStyle(fontSize: 12.5, color: AppColors.ink3)),
              const SizedBox(height: 14),
              if (!bankOnly) ...[
                _amountField(cash, gt('Opening cash'), '${gt('Now in the app')}: ₹${_rupees(cashPaise)}'),
                const SizedBox(height: 12),
              ],
              _amountField(bank, gt('Opening bank'), '${gt('Now in the app')}: ₹${_rupees(bankPaise)}'),
              if (banks.length > 1) ...[
                const SizedBox(height: 10),
                Text(gt('Bank account for the change'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final a in banks)
                    ChoiceChip(
                        label: Text('${a['name']}'),
                        selected: bankId == a['id'],
                        onSelected: (_) => set(() => bankId = a['id'] as String?)),
                ]),
              ],
              if (banks.isEmpty) ...[
                const SizedBox(height: 6),
                Text(gt('To change the bank figure, first add your bank under Bank and settlements → Accounts.'),
                    style: const TextStyle(fontSize: 12, color: AppColors.red3)),
              ],
              const SizedBox(height: 12),
              _noteField(note),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.of(ctx).pop(false), child: Text(gt('Cancel'))),
          FilledButton(onPressed: saving ? null : save, child: Text(saving ? gt('Saving…') : gt('Save'))),
        ],
      );
    }),
  );
  return ok == true;
}

/// Sets the balance of one money account at the start of [date] to the
/// passbook figure. True when something was saved.
Future<bool> showAccountOpeningDialog(BuildContext context,
    {required String accountId, required String accountName, required String date, required int currentPaise}) async {
  final amount = TextEditingController(text: _rupees(currentPaise));
  final note = TextEditingController();
  var saving = false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      Future<void> save() async {
        final p = _paise(amount.text);
        if (p == null) {
          showToast(gt('Enter the amount'), 'error');
          return;
        }
        set(() => saving = true);
        try {
          await Api.instance.client.post('/admin/money-accounts/$accountId/opening-balance',
              body: {'date': date, 'balancePaise': p, 'note': note.text.trim()});
          if (ctx.mounted) Navigator.of(ctx).pop(true);
        } on ApiException catch (e) {
          showToast(gt(ApiException.fieldError(e.fields, ['balancePaise', 'date', 'note']) ?? e.message), 'error');
          set(() => saving = false);
        } catch (_) {
          showToast(gt('Could not save. Please try again.'), 'error');
          set(() => saving = false);
        }
      }

      return AlertDialog(
        title: Text('${gt('Opening balance of')} ${_dmy(date)}'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('$accountName · ${gt('Enter the balance your bank passbook shows at the start of this day. The difference is saved as a "Balance correction", and every later day follows.')}',
                style: const TextStyle(fontSize: 12.5, color: AppColors.ink3)),
            const SizedBox(height: 14),
            _amountField(amount, gt('Opening balance'), '${gt('Now in the app')}: ₹${_rupees(currentPaise)}'),
            const SizedBox(height: 12),
            _noteField(note),
          ]),
        ),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.of(ctx).pop(false), child: Text(gt('Cancel'))),
          FilledButton(onPressed: saving ? null : save, child: Text(saving ? gt('Saving…') : gt('Save'))),
        ],
      );
    }),
  );
  return ok == true;
}
