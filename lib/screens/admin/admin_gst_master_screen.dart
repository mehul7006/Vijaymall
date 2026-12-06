import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart';
import '../../data/api/gst_api.dart';
import '../../data/gst_catalog.dart';
import '../../data/ist.dart';
import '../../data/web_file_picker.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/confirm.dart';
import '../../widgets/controls.dart';
import '../../widgets/fields.dart';
import '../../widgets/panels.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';

/// `#/admin/gst-master` - the GST and HSN master (`GET /gst/hsn`) for the
/// owner and the CA: review, add / edit / switch off a row
/// (`/admin/gst-master/rows`), import the official CSV
/// (`/admin/gst-master/import`) and bring products in line with it
/// (`/admin/gst-master/product-impact`, `/apply-to-products`).
class AdminGstMasterScreen extends StatefulWidget {
  const AdminGstMasterScreen({super.key});

  @override
  State<AdminGstMasterScreen> createState() => _AdminGstMasterScreenState();
}

class _AdminGstMasterScreenState extends State<AdminGstMasterScreen> {
  static const _page = 50;

  final TextEditingController _q = TextEditingController();
  Timer? _debounce;
  String _query = '';
  String _rate = ''; // '' = all, else a percent text, 'other'
  String _status = ''; // '', 'V', 'P'
  bool _loading = true;
  bool _loadingMore = false;
  bool _unavailable = false;
  int _seq = 0;
  int _next = 0;
  int _total = 0;
  bool _exact = true;
  bool _hasMore = false;
  List<GstHsnRow> _items = const [];

  @override
  void initState() {
    super.initState();
    _fetch(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _fetch({required bool reset}) async {
    final seq = ++_seq;
    if (reset) {
      setState(() {
        _loading = true;
        _loadingMore = false;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    final p = await GstCatalog.instance.hsnPage(
      q: _query,
      verification: _status == 'V'
          ? 'VERIFIED'
          : (_status == 'P' ? 'VERIFY_PRODUCT' : null),
      page: reset ? 0 : _next,
      size: _page,
    );
    if (!mounted || seq != _seq) return;
    setState(() {
      _loading = false;
      _loadingMore = false;
      if (p == null) {
        _unavailable = true;
        _items = const [];
        _hasMore = false;
        return;
      }
      _unavailable = false;
      _items = reset ? p.items : [..._items, ...p.items];
      _next = p.page + 1;
      _total = p.total;
      _exact = p.totalExact;
      _hasMore = p.hasMore;
    });
  }

  void _onQuery(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      _query = v.trim();
      _fetch(reset: true);
    });
  }

  /// The rate chips filter the rows already loaded (the server has no rate
  /// filter).
  List<GstHsnRow> _filtered() {
    if (_rate.isEmpty) return _items;
    return _items.where((r) {
      final p = r.rate;
      if (_rate == 'other') {
        return p == null || ![0, 5, 18, 40].contains(p);
      }
      return p != null && GstCatalog.fmt(p) == _rate;
    }).toList();
  }

  String _count(int n) {
    final s = '$n';
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _loading ? const <GstHsnRow>[] : _filtered();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            AdminHead(
              title: gt('GST and HSN master'),
              sub: gt('HSN codes and GST rates used on products and bills'),
              bell: false,
            ),
            ScreenScroll(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: _loading
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Hint(gt('Loading GST master...')),
                        )
                      : _unavailable
                          ? EmptyState(
                              icon: 'info',
                              title: gt('The GST master is not set up on the server yet'),
                              copy: gt(
                                  'The server does not offer the GST and HSN master yet, so there is nothing to review here. You can still enter the GST rate and HSN code by hand on products and purchases.'),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CardPanel(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(spacing: 8, runSpacing: 8, children: [
                                        AppButton(gt('+ Add row'), size: BtnSize.sm, onTap: () => _edit(null)),
                                        AppButton(gt('Import master CSV'),
                                            size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _import),
                                        AppButton(gt('Update products'),
                                            size: BtnSize.sm,
                                            variant: BtnVariant.secondary,
                                            onTap: () => showGstProductUpdate(context)),
                                      ]),
                                      const SizedBox(height: 10),
                                      AppField(
                                        controller: _q,
                                        placeholder: gt('Search HSN, product or condition'),
                                        onChanged: _onQuery,
                                      ),
                                      const SizedBox(height: 10),
                                      _chips(
                                        [
                                          ('', gt('All rates')),
                                          ('0', '0%'),
                                          ('5', '5%'),
                                          ('18', '18%'),
                                          ('40', '40%'),
                                          ('other', gt('Other')),
                                        ],
                                        _rate,
                                        (v) => setState(() => _rate = v),
                                      ),
                                      const SizedBox(height: 8),
                                      _chips(
                                        [
                                          ('', gt('All')),
                                          ('V', gt('Verified')),
                                          ('P', gt('Please verify')),
                                        ],
                                        _status,
                                        (v) {
                                          setState(() => _status = v);
                                          _fetch(reset: true);
                                        },
                                      ),
                                      const SizedBox(height: 10),
                                      Hint(
                                        '${rows.length} / ${_count(_total)}${_exact ? '' : '+'} ${gt('rows')}',
                                      ),
                                      const SizedBox(height: 4),
                                      Hint(gt(
                                          'Rates shown are IGST. On a bill they split equally into CGST and SGST.')),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                if (rows.isEmpty)
                                  EmptyState(
                                    icon: 'search',
                                    title: gt('No matching rows'),
                                    copy: gt(
                                        'Try another word, an HSN number or a different filter.'),
                                  )
                                else ...[
                                  for (final r in rows) _row(r),
                                  if (_hasMore)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 8),
                                      child: AppButton(
                                        gt('Show more'),
                                        variant: BtnVariant.secondary,
                                        onTap: _loadingMore
                                            ? null
                                            : () => _fetch(reset: false),
                                      ),
                                    ),
                                ],
                              ],
                            ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chips(List<(String, String)> items, String value, void Function(String) onPick) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (k, label) in items)
          AppChip(label, selected: value == k, small: true, onTap: () => onPick(k)),
      ],
    );
  }

  String _date(String iso) {
    final p = iso.split('-');
    if (p.length != 3) return iso;
    return '${p[2]}-${p[1]}-${p[0]}';
  }

  Widget _row(GstHsnRow r) {
    final rate = r.rate;
    final accepted =
        r.acceptedForBilling ?? GstCatalog.instance.rateAccepted(rate);
    final cond = r.conditionLabel.isNotEmpty ? r.conditionLabel : r.conditions;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.goldTint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(r.hsn, style: _t(13, AppColors.ink, 800)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(r.description, style: _t(13, AppColors.ink, 700)),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(rate == null ? '?' : '${GstCatalog.fmt(rate)}%',
                      style: _t(18, AppColors.navy2, 800)),
                  if (rate != null && !accepted)
                    Text(gt('Not accepted by the server yet'),
                        textAlign: TextAlign.right,
                        style: _t(10, AppColors.orange, 700)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (cond.isNotEmpty) _kv(gt('Condition'), gt(cond)),
          _kv(gt('Source'), _source(r)),
          Row(
            children: [
              Expanded(child: _kv(gt('Effective from'), _date(r.effectiveFrom))),
              Text(
                r.verified ? gt('Verified') : gt('Please verify'),
                style: _t(11.5, r.verified ? AppColors.green : AppColors.orange, 800),
              ),
            ],
          ),
          if (r.rowId.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(children: [
              if (!r.active)
                Expanded(child: Text(gt('Switched off'), style: _t(11.5, AppColors.red, 800)))
              else
                const Spacer(),
              AppButton(gt('Edit'), size: BtnSize.xs, variant: BtnVariant.secondary, onTap: () => _edit(r)),
              if (r.active) ...[
                const SizedBox(width: 6),
                AppButton(gt('Switch off'),
                    size: BtnSize.xs, variant: BtnVariant.secondary, onTap: () => _switchOff(r)),
              ],
            ]),
          ],
        ],
      ),
    );
  }

  Future<void> _edit(GstHsnRow? r) async {
    final saved = await showAppSheet<GstHsnRow>(
      context: context,
      title: r == null ? gt('Add GST row') : '${gt('Edit')} ${r.hsn}',
      sub: gt('The next suggestion and product check use the new rate'),
      builder: (_) => _RowForm(row: r),
    );
    if (saved == null || !mounted) return;
    showToast(r == null ? gt('Row added') : gt('Row saved'), 'success');
    if (r != null && r.rate != saved.rate && saved.hsn.isNotEmpty) {
      final go = await confirmAction(context,
          title: 'Update products too?',
          body: '${gt('The rate of')} ${saved.hsn} ${gt('changed. Check the products under it now?')}',
          confirmLabel: 'Update products');
      if (go && mounted) await showGstProductUpdate(context, hsn: [saved.hsn]);
    }
    if (mounted) _fetch(reset: true);
  }

  Future<void> _switchOff(GstHsnRow r) async {
    final ok = await confirmAction(context,
        title: 'Switch this row off?',
        body: '${r.hsn} · ${r.description}. ${gt('It is no longer suggested; editing it switches it back on.')}',
        confirmLabel: 'Switch off');
    if (!ok || !mounted) return;
    try {
      await GstApi(Api.instance.client).deactivateRow(r.rowId);
      showToast(gt('Row switched off'), 'success');
      if (mounted) _fetch(reset: true);
    } on ApiException catch (e) {
      showToast(
          e.code == 'GST_HSN_IN_USE'
              ? gt('Item names still use this row. Add or switch on another row for this HSN first.')
              : gt(e.message),
          'error');
    } catch (_) {
      showToast(gt('Could not switch the row off.'), 'error');
    }
  }

  Future<void> _import() async {
    final applied = await showAppSheet<GstImportResult>(
      context: context,
      title: gt('Import GST master CSV'),
      sub: gt('Preview first, then apply'),
      builder: (_) => const _ImportBody(),
    );
    if (!mounted) return;
    _fetch(reset: true);
    if (applied != null && applied.applied) {
      final hsn = applied.touchedHsn;
      if (hsn.isNotEmpty) await showGstProductUpdate(context, hsn: hsn);
    }
  }

  String _source(GstHsnRow r) {
    if (r.notification.isEmpty) return r.sourceReference;
    return r.schedule.isEmpty ? r.notification : '${r.notification}, ${r.schedule}';
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: '$k: ', style: _t(11.5, AppColors.ink3, 700)),
            TextSpan(text: v, style: _t(11.5, AppColors.ink2, 600)),
          ]),
        ),
      );

  TextStyle _t(double size, Color c, int w) => TextStyle(
        fontFamily: AppTheme.uiFont,
        fontSize: size,
        height: 1.35,
        fontWeight: w >= 800 ? FontWeight.w800 : (w >= 700 ? FontWeight.w700 : FontWeight.w600),
        color: c,
      );
}


TextStyle _gs(double size, FontWeight w, Color c) =>
    TextStyle(fontFamily: AppTheme.uiFont, fontSize: size, fontWeight: w, color: c, height: 1.35);

String _pct(double? v) => v == null ? '-' : '${GstCatalog.fmt(v)}%';

GstApi get _gstApi => GstApi(Api.instance.client);

// ---------------------------------------------------------------------------
// Add / edit a row
// ---------------------------------------------------------------------------

class _RowForm extends StatefulWidget {
  const _RowForm({this.row});

  /// null = a new row.
  final GstHsnRow? row;

  @override
  State<_RowForm> createState() => _RowFormState();
}

class _RowFormState extends State<_RowForm> {
  late final GstHsnRow? _r = widget.row;
  late final _hsn = TextEditingController(text: _r?.hsn ?? '');
  late final _desc = TextEditingController(text: _r?.description ?? '');
  late final _nameGu = TextEditingController(text: _r?.nameGu ?? '');
  late final _gst = TextEditingController(text: _r?.rate == null ? '' : GstCatalog.fmt(_r!.rate!));
  late final _cess = TextEditingController(
      text: (_r?.cessRate ?? 0) == 0 ? '' : GstCatalog.fmt(_r!.cessRate));
  late final _cond = TextEditingController(text: _r?.conditionKey ?? 'ANY');
  late final _condLabel = TextEditingController(text: _r?.conditionLabel ?? '');
  late final _notif = TextEditingController(text: _r?.notification ?? '');
  late final _note = TextEditingController(text: _r?.note ?? '');
  final _keywords = TextEditingController();
  late String _taxType = (_r?.taxType ?? '').isEmpty ? 'TAXABLE' : _r!.taxType;
  late String _verification = (_r?.status ?? '').isEmpty ? 'VERIFIED' : _r!.status;
  late String? _from = (_r?.effectiveFrom ?? '').isEmpty ? null : _r!.effectiveFrom;
  Map<String, String> _err = {};
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_hsn, _desc, _nameGu, _gst, _cess, _cond, _condLabel, _notif, _note, _keywords]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickFrom() async {
    final now = istNow();
    final cur = DateTime.tryParse(_from ?? '') ?? now;
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime(cur.year, cur.month, cur.day),
      firstDate: DateTime(2017, 7, 1),
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (d != null) {
      setState(() => _from =
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
    }
  }

  Future<void> _save() async {
    final err = <String, String>{};
    final hsn = _hsn.text.trim();
    if (!RegExp(r'^\d{4}(\d{2}){0,2}$').hasMatch(hsn)) err['hsn'] = gt('Enter a 4, 6 or 8 digit HSN code');
    if (_desc.text.trim().isEmpty) err['description'] = gt('Enter the description');
    final gst = double.tryParse(_gst.text.trim());
    if (gst == null || gst < 0 || gst > 100) err['gstPercent'] = gt('Enter the total GST rate, e.g. 5 or 0.25');
    final cess = _cess.text.trim().isEmpty ? 0.0 : double.tryParse(_cess.text.trim());
    if (cess == null || cess < 0 || cess > 100) err['cessRate'] = gt('Enter the cess rate (0 if none)');
    if (err.isNotEmpty) {
      setState(() => _err = err);
      return;
    }
    final keywords = [
      for (final k in _keywords.text.split(',')) if (k.trim().isNotEmpty) k.trim()
    ];
    final body = <String, dynamic>{
      'hsn': hsn,
      'description': _desc.text.trim(),
      'nameGu': _nameGu.text.trim(),
      'gstPercent': gst,
      'cessRate': cess,
      'taxType': _taxType,
      'condition': _cond.text.trim().isEmpty ? 'ANY' : _cond.text.trim().toUpperCase(),
      'conditionLabel': _condLabel.text.trim(),
      'verification': _verification,
      'notificationReference': _notif.text.trim(),
      if (_from != null) 'effectiveFrom': _from,
      'note': _note.text.trim(),
      if (keywords.isNotEmpty || _r == null) 'keywords': keywords,
    };
    setState(() {
      _busy = true;
      _err = {};
    });
    try {
      final r = widget.row;
      final saved = r == null ? await _gstApi.createRow(body) : await _gstApi.updateRow(r.rowId, body);
      if (mounted) Navigator.of(context).pop(saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _err = e.fields.isEmpty ? {'_': gt(e.message)} : {for (final f in e.fields.entries) f.key: gt(f.value)};
        if (e.fields.isNotEmpty && !e.fields.keys.any(_shown.contains)) _err['_'] = gt(e.message);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _err = {'_': gt('Could not save the row.')};
      });
    }
  }

  static const _shown = {'hsn', 'description', 'gstPercent', 'cessRate', 'condition', 'effectiveFrom'};

  Widget _label(String s) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 6),
        child: Text(s, style: _gs(13, FontWeight.w800, AppColors.ink2)),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FieldRow(flex: const [2, 3], children: [
            AppField(label: gt('HSN code'), controller: _hsn, numeric: true, maxLength: 8, error: _err['hsn']),
            AppField(label: gt('Total GST % (IGST)'), controller: _gst, numeric: true, maxLength: 6, error: _err['gstPercent']),
          ]),
          const SizedBox(height: 8),
          AppField(label: gt('Description'), controller: _desc, maxLength: 300, error: _err['description']),
          const SizedBox(height: 8),
          AppField(label: gt('Gujarati name (optional)'), controller: _nameGu, maxLength: 200),
          const SizedBox(height: 8),
          AppField(label: gt('Cess % (optional)'), controller: _cess, numeric: true, maxLength: 6, error: _err['cessRate']),
          _label(gt('Tax type')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in const [('TAXABLE', 'Taxable'), ('NIL', 'Nil rated'), ('EXEMPT', 'Exempt'), ('NON_GST', 'Non-GST')])
              AppChip(gt(t.$2), small: true, selected: _taxType == t.$1, onTap: () => setState(() => _taxType = t.$1)),
          ]),
          _label(gt('Verification')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            AppChip(gt('Verified'), small: true, selected: _verification == 'VERIFIED', onTap: () => setState(() => _verification = 'VERIFIED')),
            AppChip(gt('Please verify'),
                small: true, selected: _verification == 'VERIFY_PRODUCT', onTap: () => setState(() => _verification = 'VERIFY_PRODUCT')),
          ]),
          const SizedBox(height: 12),
          FieldRow(flex: const [2, 3], children: [
            AppField(label: gt('Condition key'), controller: _cond, maxLength: 40, placeholder: 'ANY', error: _err['condition']),
            AppField(label: gt('Condition label'), controller: _condLabel, maxLength: 200),
          ]),
          const SizedBox(height: 8),
          AppField(label: gt('Notification reference'), controller: _notif, maxLength: 200),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Text('${gt('Effective from')}: ${_from ?? gt('today')}',
                  style: _gs(13.5, FontWeight.w700, AppColors.ink)),
            ),
            AppButton(gt('Change date'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _pickFrom),
          ]),
          if (_err['effectiveFrom'] != null)
            Text(_err['effectiveFrom']!, style: _gs(12, FontWeight.w700, AppColors.red)),
          const SizedBox(height: 8),
          AppField(
              label: widget.row == null ? gt('Item names, comma separated (optional)') : gt('Add item names, comma separated (optional)'),
              controller: _keywords,
              maxLength: 500),
          const SizedBox(height: 8),
          AppField(label: gt('Note (optional)'), controller: _note, maxLength: 500),
          if (_err['_'] != null) ...[
            const SizedBox(height: 8),
            Text(_err['_']!, style: _gs(12.5, FontWeight.w700, AppColors.red)),
          ],
          const SizedBox(height: 14),
          AppButton(widget.row == null ? gt('Add row') : gt('Save row'), block: true, loading: _busy, onTap: _busy ? null : _save),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Import the official master CSV
// ---------------------------------------------------------------------------

class _ImportBody extends StatefulWidget {
  const _ImportBody();

  @override
  State<_ImportBody> createState() => _ImportBodyState();
}

class _ImportBodyState extends State<_ImportBody> {
  ({List<int> bytes, String name})? _file;
  GstImportResult? _preview;
  bool _busy = false;
  String? _error;

  Future<void> _pick() async {
    final f = await pickImageFile(accept: '.csv,text/csv,text/plain');
    if (f == null || !mounted) return;
    setState(() {
      _file = f;
      _preview = null;
      _error = null;
    });
    await _run(apply: false);
  }

  Future<void> _run({required bool apply}) async {
    final f = _file;
    if (f == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await _gstApi.importCsv(f.bytes, f.name, apply: apply);
      if (!mounted) return;
      if (apply && r.applied) {
        showToast(gt('GST master updated'), 'success');
        Navigator.of(context).pop(r);
        return;
      }
      setState(() {
        _preview = r;
        _busy = false;
        if (apply && !r.applied) _error = gt('Nothing was applied. Fix the errors in the file and try again.');
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = gt(e.message);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = gt('Could not read the file.');
      });
    }
  }

  Widget _changeRow(GstImportRow r, {required bool added}) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: added ? AppColors.greenTint.withValues(alpha: 0.5) : AppColors.goldTint.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${r.hsn}${r.condition.isEmpty || r.condition == 'ANY' ? '' : ' · ${r.condition}'}',
                  style: _gs(13, FontWeight.w800, AppColors.ink)),
              if (r.description.isNotEmpty) Text(r.description, style: _gs(12, FontWeight.w600, AppColors.ink2)),
              if (r.effectiveFrom.isNotEmpty)
                Text('${gt('from')} ${r.effectiveFrom}', style: _gs(11.5, FontWeight.w600, AppColors.ink3)),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(added ? _pct(r.newGstPercent) : '${_pct(r.oldGstPercent)} → ${_pct(r.newGstPercent)}',
                style: _gs(13.5, FontWeight.w800, AppColors.navy2)),
            if (r.newCessRate != 0 || (r.oldCessRate ?? 0) != 0)
              Text(
                  added
                      ? '${gt('cess')} ${_pct(r.newCessRate)}'
                      : '${gt('cess')} ${_pct(r.oldCessRate)} → ${_pct(r.newCessRate)}',
                  style: _gs(11.5, FontWeight.w700, AppColors.ink3)),
          ]),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    final canApply = p != null && p.errors.isEmpty && (p.added.isNotEmpty || p.changed.isNotEmpty);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Hint(gt('Use the official master CSV (columns hsn_id, hsn_code, chapter, ... verification_status). '
              'Nothing changes until you press "Apply these changes".')),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Text(_file == null ? gt('No file chosen') : _file!.name,
                  style: _gs(13, FontWeight.w700, AppColors.ink)),
            ),
            AppButton(_file == null ? gt('Choose CSV file') : gt('Choose another'),
                size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _busy ? null : _pick),
          ]),
          if (_busy) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: _gs(12.5, FontWeight.w700, AppColors.red)),
          ],
          if (p != null) ...[
            const SizedBox(height: 12),
            Text(
                '${p.rows} ${gt('rows read')} · ${p.added.length} ${gt('new')} · ${p.changed.length} ${gt('changed')} · '
                '${p.unchanged} ${gt('unchanged')}${p.errors.isEmpty ? '' : ' · ${p.errors.length} ${gt('errors')}'}',
                style: _gs(13, FontWeight.w800, AppColors.ink)),
            if (p.errors.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(gt('Errors (fix the file and choose it again)'), style: _gs(13, FontWeight.w800, AppColors.red)),
              const SizedBox(height: 4),
              for (final e in p.errors.take(100))
                Text('${gt('Line')} ${e.line}: ${e.message}', style: _gs(12, FontWeight.w600, AppColors.red3)),
              if (p.errors.length > 100)
                Text('+ ${p.errors.length - 100} ${gt('more')}', style: _gs(12, FontWeight.w600, AppColors.ink3)),
            ],
            if (p.changed.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(gt('Changed rates'), style: _gs(13.5, FontWeight.w800, AppColors.ink)),
              const SizedBox(height: 6),
              for (final r in p.changed.take(300)) _changeRow(r, added: false),
              if (p.changed.length > 300)
                Text('+ ${p.changed.length - 300} ${gt('more')}', style: _gs(12, FontWeight.w600, AppColors.ink3)),
            ],
            if (p.added.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(gt('New rows'), style: _gs(13.5, FontWeight.w800, AppColors.ink)),
              const SizedBox(height: 6),
              for (final r in p.added.take(300)) _changeRow(r, added: true),
              if (p.added.length > 300)
                Text('+ ${p.added.length - 300} ${gt('more')}', style: _gs(12, FontWeight.w600, AppColors.ink3)),
            ],
            if (p.errors.isEmpty && p.added.isEmpty && p.changed.isEmpty) ...[
              const SizedBox(height: 10),
              Hint(gt('The master already matches this file. Nothing to apply.')),
            ],
            const SizedBox(height: 14),
            AppButton(gt('Apply these changes'),
                block: true, loading: _busy, disabled: !canApply, onTap: !canApply || _busy ? null : () => _run(apply: true)),
          ],
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bring products in line with the master
// ---------------------------------------------------------------------------

/// Products whose stored GST rate differs from the master (or every product
/// under [hsn]); the admin ticks the ones to change and picks the rate when
/// the HSN has more than one (`/admin/gst-master/product-impact`,
/// `/admin/gst-master/apply-to-products`).
Future<void> showGstProductUpdate(BuildContext context, {List<String> hsn = const []}) => showAppSheet<void>(
      context: context,
      title: gt('Update products'),
      sub: hsn.isEmpty ? gt('Products whose GST rate differs from the master') : '${gt('Products under HSN')} ${hsn.join(', ')}',
      builder: (_) => _ImpactBody(hsn: hsn),
    );

class _ImpactBody extends StatefulWidget {
  const _ImpactBody({required this.hsn});

  final List<String> hsn;

  @override
  State<_ImpactBody> createState() => _ImpactBodyState();
}

class _ImpactBodyState extends State<_ImpactBody> {
  List<GstProductImpact>? _items;
  String? _error;
  bool _busy = false;

  /// productId -> chosen option index; ticked products to change.
  final Map<String, int> _choice = {};
  final Set<String> _ticked = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _items = null;
      _error = null;
    });
    try {
      final list = await _gstApi.productImpact(hsn: widget.hsn);
      if (!mounted) return;
      setState(() {
        _items = list;
        _choice.clear();
        _ticked.clear();
        for (final p in list) {
          if (p.options.length == 1) {
            // exactly one rate: preselected; ticked when it changes anything
            _choice[p.productId] = 0;
            if (p.currentGstPercent != p.options.first.gstPercent) _ticked.add(p.productId);
          }
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = gt(e.message));
    } catch (_) {
      if (mounted) setState(() => _error = gt('Could not load the products.'));
    }
  }

  Future<void> _apply() async {
    final items = _items ?? const [];
    final send = <({String productId, double gstPercent})>[];
    for (final p in items) {
      if (!_ticked.contains(p.productId)) continue;
      final i = _choice[p.productId];
      if (i == null) {
        showToast('${gt('Choose the rate for')} ${p.productName}', 'error');
        return;
      }
      send.add((productId: p.productId, gstPercent: p.options[i].gstPercent));
    }
    if (send.isEmpty) {
      showToast(gt('Tick the products to update'), 'error');
      return;
    }
    setState(() => _busy = true);
    try {
      final n = await _gstApi.applyToProducts(send);
      if (!mounted) return;
      showToast('$n ${gt(n == 1 ? 'product updated' : 'products updated')}', 'success');
      setState(() => _busy = false);
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(gt(e.message), 'error');
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(gt('Could not update the products.'), 'error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_error != null)
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(_error!, style: _gs(13, FontWeight.w700, AppColors.red)),
              const SizedBox(height: 8),
              AppButton(gt('Retry'), variant: BtnVariant.secondary, onTap: _load),
            ])
          else if (items == null)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator(color: AppColors.red)),
            )
          else if (items.isEmpty)
            Hint(gt('Every product already has the master rate.'))
          else ...[
            Row(children: [
              Checkbox(
                value: _ticked.length == items.length,
                activeColor: AppColors.red,
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _ticked.addAll(items.map((p) => p.productId));
                  } else {
                    _ticked.clear();
                  }
                }),
              ),
              Expanded(
                child: Text('${items.length} ${gt('products')} · ${_ticked.length} ${gt('ticked')}',
                    style: _gs(13, FontWeight.w700, AppColors.ink2)),
              ),
            ]),
            for (final p in items) _row(p),
            const SizedBox(height: 12),
            AppButton(gt('Apply'), block: true, loading: _busy, disabled: _ticked.isEmpty, onTap: _ticked.isEmpty || _busy ? null : _apply),
          ],
        ]),
      ),
    );
  }

  Widget _row(GstProductImpact p) {
    final pick = _choice[p.productId];
    final ticked = _ticked.contains(p.productId);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(4, 6, 10, 8),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ticked && pick == null ? AppColors.red : AppColors.line),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Checkbox(
          value: ticked,
          activeColor: AppColors.red,
          onChanged: (v) => setState(() => v == true ? _ticked.add(p.productId) : _ticked.remove(p.productId)),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.productName, style: _gs(13.5, FontWeight.w800, AppColors.ink)),
            Text('HSN ${p.hsn} · ${gt('now')} ${_pct(p.currentGstPercent)}', style: _gs(12, FontWeight.w600, AppColors.ink3)),
            const SizedBox(height: 6),
            if (p.options.isEmpty)
              Text(gt('No active master row for this HSN.'), style: _gs(12, FontWeight.w700, AppColors.orange))
            else
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (var i = 0; i < p.options.length; i++)
                  AppChip(
                      '${_pct(p.options[i].gstPercent)}'
                      '${p.options[i].conditionLabel.isNotEmpty ? ' · ${p.options[i].conditionLabel}' : (p.options[i].condition.isNotEmpty && p.options[i].condition != 'ANY' ? ' · ${p.options[i].condition}' : '')}'
                      '${p.options[i].cessRate != 0 ? ' + ${gt('cess')} ${_pct(p.options[i].cessRate)}' : ''}',
                      small: true,
                      selected: pick == i,
                      onTap: () => setState(() {
                            _choice[p.productId] = i;
                            _ticked.add(p.productId);
                          })),
              ]),
            if (ticked && pick == null && p.options.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(gt('Choose the rate that fits this product'), style: _gs(11.5, FontWeight.w700, AppColors.red)),
              ),
          ]),
        ),
      ]),
    );
  }
}
