import '../../widgets/report_download.dart';
import '../../widgets/h_scroll.dart';
import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/dto.dart';
import '../../data/validators.dart';
import '../../provider/state_scope.dart';
import '../../widgets/confirm.dart';
import '../../data/api/payroll_api.dart';
import '../../data/ist.dart';
import '../../nav/nav.dart';
import '../../state/app_state.dart' show money;
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/controls.dart';
import '../../widgets/fields.dart';
import '../../widgets/panels.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

/// ₹ with paise, e.g. ₹12,500.00 (a minus sign for negatives).
String salaryRs(int paise) {
  final a = paise.abs();
  return '${paise < 0 ? '-' : ''}${money(a ~/ 100)}.${(a % 100).toString().padLeft(2, '0')}';
}

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// dd-MM-yyyy from yyyy-MM-dd.
String _dmy(String ymd) {
  final p = ymd.split('-');
  return p.length == 3 ? '${p[2]}-${p[1]}-${p[0]}' : ymd;
}

DateTime _today() {
  final n = istNow();
  return DateTime(n.year, n.month, n.day);
}

const _monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Dec 2026" from "2026-12".
String monthLabel(String ym) {
  final p = ym.split('-');
  if (p.length != 2) return ym;
  final m = int.tryParse(p[1]) ?? 1;
  return '${gt(_monthNames[(m - 1).clamp(0, 11)])} ${p[0]}';
}

String _ym(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

String _shiftMonth(String ym, int by) {
  final p = ym.split('-');
  final d = DateTime(int.parse(p[0]), int.parse(p[1]) + by, 1);
  return _ym(d);
}

TextStyle _t(double size, FontWeight w, Color c) =>
    TextStyle(fontFamily: AppTheme.uiFont, fontSize: size, fontWeight: w, color: c, height: 1.35);

/// "To pay ₹X" (red), "Advance ₹X" (green) or "Settled".
Widget payableBadge(int paise, {double size = 13}) {
  final (label, color) = paise > 0
      ? ('${gt('To pay')} ${salaryRs(paise)}', AppColors.red3)
      : paise < 0
          ? ('${gt('Advance')} ${salaryRs(-paise)}', AppColors.green)
          : (gt('Settled'), AppColors.ink3);
  return Text(label, style: _t(size, FontWeight.w800, color));
}

Future<DateTime?> _pickDay(BuildContext context, DateTime initial, {DateTime? first, DateTime? last}) {
  final t = _today();
  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: first ?? DateTime(t.year - 5),
    lastDate: last ?? DateTime(t.year + 1, 12, 31),
  );
}

int? _paise(String text) {
  final v = double.tryParse(text.trim().replaceAll(',', ''));
  return v == null ? null : (v * 100).round();
}

/// The cashier login with this user id, from the roster the app already keeps.
StaffViewDto? _loginOf(BuildContext context, String? userId) {
  if (userId == null) return null;
  for (final u in StateScope.of(context).adminStaff) {
    if (u.id == userId) return u;
  }
  return null;
}

/// Creates a counter (cashier) login for a worker and links it to them. An e-mail that already has a cashier login is
/// linked as it is; a customer's e-mail is made a cashier after the admin agrees. Returns an error, or null when done.
/// The salary is not touched.
Future<String?> giveCounterLogin(BuildContext context,
    {required String staffId, required String email, required String name, String mobile = ''}) async {
  final st = StateScope.read(context);
  final clean = email.trim();
  var err = await st.addStaff(email: clean, name: name, mobile: mobile);
  final role = (st.staffConflictRole ?? '').toUpperCase();
  if (err != null && role == 'CUSTOMER') {
    if (!context.mounted) return err;
    final ok = await confirmAction(
      context,
      title: 'Make this customer a cashier?',
      body: gt('This e-mail already belongs to a customer. Make them a cashier? They keep their order history.'),
      confirmLabel: 'Make cashier',
    );
    if (!ok) return gt('The login was not created.');
    err = await st.addStaff(email: clean, name: name, mobile: mobile, confirmPromote: true);
  } else if (err != null && role == 'CASHIER') {
    await st.refreshStaff();
    err = null; // already a cashier: just link it
  }
  if (err != null) return err;
  String? userId;
  for (final u in st.adminStaff) {
    if ((u.email ?? '').toLowerCase() == clean.toLowerCase()) userId = u.id;
  }
  if (userId == null) return gt('This e-mail cannot be used for a counter login.');
  try {
    await PayrollApi.instance.setLogin(staffId, userId);
    return null;
  } on ApiException catch (e) {
    return e.message;
  } catch (_) {
    return gt('Could not save. Check your connection and try again.');
  }
}

/// "Counter login" on a worker's page: the e-mail they sign in with and whether it is on; give one, switch it off or on,
/// or take it away from this worker. Changes nothing in the salary.
class _CounterLoginCard extends StatefulWidget {
  const _CounterLoginCard({super.key, required this.staff});

  final PayrollStaff staff;

  @override
  State<_CounterLoginCard> createState() => _CounterLoginCardState();
}

class _CounterLoginCardState extends State<_CounterLoginCard> {
  String? _userId;
  bool _loaded = false, _busy = false;
  final _email = TextEditingController();
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final st = StateScope.read(context);
    try {
      final r = await Future.wait([PayrollApi.instance.logins(), st.refreshStaff()]);
      if (mounted) setState(() {
        _userId = (r[0] as Map<String, String>)[widget.staff.id];
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _give() async {
    final bad = Validators.email(_email.text, required: true);
    if (bad != null) {
      setState(() => _err = gt(bad));
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    final err = await giveCounterLogin(context,
        staffId: widget.staff.id, email: _email.text, name: widget.staff.name, mobile: widget.staff.mobile);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _err = err);
      return;
    }
    _email.clear();
    showToast(gt('Counter login given · they sign in with this e-mail'), 'success');
    await _load();
  }

  Future<void> _toggle(StaffViewDto u) async {
    setState(() => _busy = true);
    final err = await StateScope.read(context).setStaffActive(u.id!, !u.active);
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(err ?? (u.active ? gt('Access disabled') : gt('Access enabled')), err == null ? 'success' : 'error');
  }

  Future<void> _unlink() async {
    final ok = await confirmAction(context,
        title: 'Remove the counter login?',
        body: gt('The login is switched off and no longer linked to this worker. Salary and attendance stay as they are.'),
        confirmLabel: 'Remove');
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final u = _loginOf(context, _userId);
      if (u != null && u.active) await StateScope.read(context).setStaffActive(u.id!, false);
      await PayrollApi.instance.setLogin(widget.staff.id, null);
      showToast(gt('Counter login removed'), 'success');
    } on ApiException catch (e) {
      showToast(e.message, 'error');
    }
    if (mounted) setState(() => _busy = false);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final u = _loginOf(context, _userId);
    return CardPanel(
      title: gt('Counter login'),
      child: !_loaded
          ? const SkeletonRows(rows: 1)
          : u != null
              ? Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(u.email ?? '', style: _t(14, FontWeight.w800, AppColors.ink)),
                      Text(
                          u.active
                              ? gt('Signs in at the counter with this e-mail (OTP)')
                              : gt('Switched off: cannot sign in'),
                          style: _t(12, FontWeight.w600, u.active ? AppColors.green : AppColors.red)),
                    ]),
                  ),
                  AppButton(u.active ? gt('Disable') : gt('Enable'),
                      size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _busy ? null : () => _toggle(u)),
                  const SizedBox(width: 6),
                  AppButton(gt('Remove'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _busy ? null : _unlink),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Hint(gt('No counter login. Give one if this worker bills at the counter: they sign in with this e-mail.')),
                  const SizedBox(height: 8),
                  AppField(
                      label: gt('E-mail (sign-in)'),
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      placeholder: 'staff@example.com',
                      error: _err),
                  const SizedBox(height: 8),
                  AppButton(gt('Give counter login'), block: true, loading: _busy, onTap: _busy ? null : _give),
                ]),
    );
  }
}

// ---------------------------------------------------------------------------
// #/admin/staff — one staff list (salary, attendance and counter logins)
// ---------------------------------------------------------------------------

/// `#/admin/salary` — every worker with their monthly salary, this month's
/// absences and what the shop owes them (or has paid in advance).
class AdminSalaryScreen extends StatefulWidget {
  const AdminSalaryScreen({super.key});

  @override
  State<AdminSalaryScreen> createState() => _AdminSalaryScreenState();
}

class _AdminSalaryScreenState extends State<AdminSalaryScreen> {
  PayrollListing? _data;
  Map<String, String> _logins = const {};
  String? _error;
  bool _showLeft = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final st = StateScope.read(context);
      final r = await Future.wait([
        PayrollApi.instance.list(),
        // who may sign in is the admin's business
        if (st.adminPagesAllowed) ...[PayrollApi.instance.logins(), st.refreshStaff()] else Future.value(const <String, String>{}),
      ]);
      if (mounted) setState(() {
        _data = r[0] as PayrollListing;
        _logins = r[1] as Map<String, String>;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = gt('Could not load the staff.'));
    }
  }

  Future<void> _add({StaffViewDto? login}) async {
    final id = await showAppSheet<String>(
      context: context,
      title: login == null ? gt('Add staff') : gt('Add salary'),
      sub: gt('Salary counts from the joining day'),
      builder: (_) => _StaffForm(login: login),
    );
    if (id != null) {
      await _load();
      go('/admin/staff/$id');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final list = d?.staff.where((s) => _showLeft || s.active).toList() ?? const <PayrollStaff>[];
    final leftCount = d?.staff.where((s) => !s.active).length ?? 0;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
            title: gt('Staff'),
            sub: gt('Salary, attendance and counter logins in one place'),
            bell: false,
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: AppButton(gt('Register'),
                    size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () => go('/admin/staff/register')),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: AppButton(gt('+ Add staff'), size: BtnSize.sm, onTap: _add),
              ),
            ],
          ),
          ScreenScroll(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (d == null && _error == null)
                    const SkeletonRows(rows: 5)
                  else if (_error != null)
                    ErrorRetry(message: _error!, onRetry: _load)
                  else ...[
                    Row(children: [
                      StatTile(icon: 'users', value: '${d!.activeCount}', label: 'Working staff'),
                      const SizedBox(width: 8),
                      StatTile(icon: 'coin', value: salaryRs(d.totalMonthlyPaise), label: 'Salary a month'),
                      const SizedBox(width: 8),
                      StatTile(
                          icon: 'card',
                          value: salaryRs(d.totalPayablePaise),
                          label: d.totalPayablePaise < 0 ? 'Paid in advance' : 'Total to pay'),
                    ]),
                    const SizedBox(height: 10),
                    Hint(gt('A month\'s salary, less absent days, is added to what a worker is owed when the month ends. '
                        'Pay it on the Expenses page under the Salary head; paying more is kept as an advance for next month.')),
                    const SizedBox(height: 10),
                    if (leftCount > 0)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: AppChip(
                            _showLeft ? gt('Hide staff who left') : '${gt('Show staff who left')} ($leftCount)',
                            small: true,
                            selected: _showLeft,
                            onTap: () => setState(() => _showLeft = !_showLeft)),
                      ),
                    const SizedBox(height: 8),
                    if (list.isEmpty)
                      EmptyState(
                        icon: 'users',
                        title: gt('No staff yet'),
                        copy: gt('Add each worker with their monthly salary. Then mark the days they are absent.'),
                      ),
                    for (final s in list) _row(s),
                    ..._loginsOnly(),
                  ],
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  /// Cashier logins that no worker on the salary list uses yet (made before the two lists were one).
  List<Widget> _loginsOnly() {
    final linked = _logins.values.toSet();
    final only = StateScope.of(context).adminStaff.where((u) => u.id != null && !linked.contains(u.id)).toList();
    if (only.isEmpty) return const [];
    return [
      const SizedBox(height: 12),
      CardPanel(
        title: gt('Counter logins without a salary record'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Hint(gt('These people can sign in at the counter but are not on the salary list. Tap Add salary to put them on it.')),
          const SizedBox(height: 6),
          for (final u in only)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text((u.name ?? '').isEmpty ? (u.email ?? '') : u.name!, style: _t(14, FontWeight.w800, AppColors.ink)),
                    Text([u.email ?? '', if (!u.active) gt('Disabled')].join(' · '),
                        style: _t(12, FontWeight.w600, u.active ? AppColors.ink3 : AppColors.red)),
                  ]),
                ),
                AppButton(u.active ? gt('Disable') : gt('Enable'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () async {
                  final err = await StateScope.read(context).setStaffActive(u.id!, !u.active);
                  showToast(err ?? (u.active ? gt('Access disabled') : gt('Access enabled')), err == null ? 'success' : 'error');
                }),
                const SizedBox(width: 6),
                AppButton(gt('Add salary'), size: BtnSize.sm, onTap: () => _add(login: u)),
              ]),
            ),
        ]),
      ),
    ];
  }

  Widget _row(PayrollStaff s) {
    final m = s.thisMonth;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => go('/admin/staff/${s.id}'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  [s.name, if (s.role.isNotEmpty) s.role, if (!s.active) gt('Left')].join(' · '),
                  style: _t(14.5, FontWeight.w800, s.active ? AppColors.ink : AppColors.ink3)),
              Text(
                [
                  '${salaryRs(s.monthlySalaryPaise)} ${gt('a month')}',
                  if (s.mobile.isNotEmpty) s.mobile,
                  if (m != null)
                    '${gt('This month')}: ${m.absentDays} ${gt('absent')}, ${m.halfDays} ${gt('half day')}',
                ].join(' · '),
                style: _t(12, FontWeight.w600, AppColors.ink3),
              ),
              if (_loginOf(context, _logins[s.id]) case final u?)
                Text('${gt('Counter login')}: ${u.email ?? ''}${u.active ? '' : ' (${gt('Disabled')})'}',
                    style: _t(12, FontWeight.w700, u.active ? AppColors.navy2 : AppColors.red)),
            ]),
          ),
          payableBadge(s.payablePaise),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right, color: AppColors.ink3),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Add / edit staff
// ---------------------------------------------------------------------------

class _StaffForm extends StatefulWidget {
  const _StaffForm({this.edit, this.login});

  /// Null = add a new worker (pops with the new id); set = edit (pops true).
  final PayrollStaff? edit;

  /// When adding: an existing counter login this worker uses (linked after saving).
  final StaffViewDto? login;

  @override
  State<_StaffForm> createState() => _StaffFormState();
}

class _StaffFormState extends State<_StaffForm> {
  late final _name = TextEditingController(text: widget.edit?.name ?? widget.login?.name ?? '');
  late final _mobile = TextEditingController(text: widget.edit?.mobile ?? widget.login?.mobile ?? '');
  late final _role = TextEditingController(text: widget.edit?.role ?? (widget.login != null ? 'Cashier' : ''));
  final _email = TextEditingController();
  bool _cashier = false;
  late final _note = TextEditingController(text: widget.edit?.note ?? '');
  final _salary = TextEditingController();
  late DateTime _joined = widget.edit == null ? _today() : DateTime.parse(widget.edit!.joinedOn);
  Map<String, String> _err = {};
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _mobile, _role, _note, _salary, _email]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final err = <String, String>{};
    if (_name.text.trim().isEmpty) err['name'] = gt('Enter the name');
    final mob = _mobile.text.replaceAll(RegExp(r'\D'), '');
    if (mob.isNotEmpty && mob.length != 10) err['mobile'] = gt('Mobile number must be 10 digits');
    final paise = _paise(_salary.text);
    if (widget.edit == null && (paise == null || paise < 0)) err['monthlySalaryPaise'] = gt('Enter the monthly salary');
    if (widget.edit == null && widget.login == null && _cashier) {
      final bad = Validators.email(_email.text, required: true);
      if (bad != null) err['email'] = gt(bad);
    }
    if (err.isNotEmpty) {
      setState(() => _err = err);
      return;
    }
    setState(() {
      _busy = true;
      _err = {};
    });
    try {
      final e = widget.edit;
      if (e == null) {
        final d = await PayrollApi.instance.create(
            name: _name.text,
            mobile: mob,
            role: _role.text,
            joinedOn: _ymd(_joined),
            monthlySalaryPaise: paise!,
            note: _note.text);
        String? loginErr;
        if (widget.login?.id != null) {
          try {
            await PayrollApi.instance.setLogin(d.staff.id, widget.login!.id);
          } on ApiException catch (x) {
            loginErr = x.message;
          }
        } else if (_cashier && mounted) {
          loginErr = await giveCounterLogin(context, staffId: d.staff.id, email: _email.text, name: _name.text, mobile: mob);
        }
        if (loginErr != null) {
          showToast('${gt('Staff added, but the counter login was not given')}: $loginErr', 'error');
        } else {
          showToast(gt('Staff added'), 'success');
        }
        if (mounted) Navigator.of(context).pop(d.staff.id);
      } else {
        await PayrollApi.instance.update(e.id,
            name: _name.text, mobile: mob, role: _role.text, joinedOn: _ymd(_joined), leftOn: e.leftOn, note: _note.text);
        showToast(gt('Saved'), 'success');
        if (mounted) Navigator.of(context).pop(true);
      }
    } on ApiException catch (x) {
      if (mounted) setState(() {
        _err = x.fields.isEmpty ? {'_': x.message} : Map.of(x.fields);
        _busy = false;
      });
    } catch (_) {
      if (mounted) setState(() {
        _err = {'_': gt('Could not save. Check your connection and try again.')};
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.edit != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppField(label: gt('Name'), controller: _name, maxLength: 80, error: _err['name']),
          const SizedBox(height: 8),
          FieldRow(children: [
            AppField(
                label: gt('Mobile (optional)'), controller: _mobile, numeric: true, maxLength: 10, error: _err['mobile']),
            AppField(
                label: gt('Work (optional)'),
                controller: _role,
                placeholder: gt('Helper, delivery, cashier…'),
                maxLength: 40,
                error: _err['role']),
          ]),
          const SizedBox(height: 8),
          if (!edit) ...[
            AppField(
                label: gt('Monthly salary (₹)'),
                controller: _salary,
                numeric: true,
                error: _err['monthlySalaryPaise']),
            const SizedBox(height: 8),
          ],
          Row(children: [
            Expanded(
              child: Text('${gt('Joining day')}: ${_dmy(_ymd(_joined))}', style: _t(13.5, FontWeight.w700, AppColors.ink)),
            ),
            AppButton(gt('Change date'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () async {
              final d = await _pickDay(context, _joined);
              if (d != null) setState(() => _joined = d);
            }),
          ]),
          if (_err['joinedOn'] != null) Text(_err['joinedOn']!, style: _t(12, FontWeight.w700, AppColors.red)),
          const SizedBox(height: 8),
          AppField(label: gt('Note (optional)'), controller: _note, maxLength: 200, error: _err['note']),
          if (!edit && widget.login != null) ...[
            const SizedBox(height: 8),
            Text('${gt('Counter login')}: ${widget.login!.email ?? ''}', style: _t(13, FontWeight.w700, AppColors.navy2)),
          ],
          if (!edit && widget.login == null) ...[
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(gt('Bills at the counter (cashier)'), style: _t(13.5, FontWeight.w800, AppColors.ink)),
                  Text(gt('Gives a login: they sign in with their e-mail and an OTP'), style: _t(12, FontWeight.w600, AppColors.ink3)),
                ]),
              ),
              AppSwitch(value: _cashier, onChanged: (v) => setState(() => _cashier = v)),
            ]),
            if (_cashier) ...[
              const SizedBox(height: 8),
              AppField(
                  label: gt('E-mail (sign-in)'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  placeholder: 'staff@example.com',
                  error: _err['email']),
            ],
          ],
          if (_err['_'] != null) Text(_err['_']!, style: _t(12, FontWeight.w700, AppColors.red)),
          const SizedBox(height: 14),
          AppButton(edit ? gt('Save') : gt('Add staff'), block: true, loading: _busy, onTap: _busy ? null : _save),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// #/admin/salary/{id} — one worker
// ---------------------------------------------------------------------------

/// `#/admin/salary/{id}` — a worker's attendance calendar (tap a day to mark
/// it), month-by-month salary with paid and balance, salary history and
/// payments.
class AdminSalaryStaffScreen extends StatefulWidget {
  const AdminSalaryStaffScreen({super.key, required this.staffId});

  final String staffId;

  @override
  State<AdminSalaryStaffScreen> createState() => _AdminSalaryStaffScreenState();
}

class _AdminSalaryStaffScreenState extends State<AdminSalaryStaffScreen> {
  PayrollDetail? _d;
  PayrollCalendar? _cal;
  String _month = _ym(_today());
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([
        PayrollApi.instance.detail(widget.staffId),
        PayrollApi.instance.attendance(widget.staffId, month: _month),
      ]);
      if (mounted) setState(() {
        _d = r[0] as PayrollDetail;
        _cal = r[1] as PayrollCalendar;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = gt('Could not load the staff member.'));
    }
  }

  Future<void> _changeMonth(int by) async {
    _month = _shiftMonth(_month, by);
    try {
      final c = await PayrollApi.instance.attendance(widget.staffId, month: _month);
      if (mounted) setState(() => _cal = c);
    } on ApiException catch (e) {
      showToast(e.message, 'error');
    }
  }

  /// Runs a change that returns the calendar, then reloads the money side.
  Future<void> _apply(Future<PayrollCalendar> Function() call, String ok) async {
    try {
      final c = await call();
      if (!mounted) return;
      setState(() {
        _cal = c;
        _month = c.month;
      });
      showToast(ok, 'success');
      final d = await PayrollApi.instance.detail(widget.staffId);
      if (mounted) setState(() => _d = d);
    } on ApiException catch (e) {
      showToast(e.message, 'error');
    } catch (_) {
      showToast(gt('Could not save. Check your connection and try again.'), 'error');
    }
  }

  Future<void> _tapDay(PayrollDay day) async {
    if (day.status == 'NOT_EMPLOYED') {
      showToast(gt('Not working here on this day'));
      return;
    }
    final note = TextEditingController(text: day.note);
    final pick = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_dmy(day.day)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final o in const [('PRESENT', 'Present'), ('ABSENT', 'Absent'), ('HALF_DAY', 'Half day')])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: AppButton(gt(o.$2),
                  variant: day.status == o.$1 ? BtnVariant.primary : BtnVariant.secondary,
                  block: true,
                  onTap: () => Navigator.pop(ctx, o.$1)),
            ),
          TextField(controller: note, maxLength: 200, decoration: InputDecoration(labelText: gt('Reason (optional)'))),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(gt('Cancel')))],
      ),
    );
    final n = note.text;
    note.dispose();
    if (pick == null) return;
    final id = widget.staffId;
    if (pick == 'PRESENT') {
      if (day.status == 'PRESENT') return;
      await _apply(() => PayrollApi.instance.markPresent(id, from: day.day), gt('Marked present'));
    } else {
      await _apply(() => PayrollApi.instance.markAbsent(id, from: day.day, kind: pick, note: n),
          pick == 'ABSENT' ? gt('Marked absent') : gt('Marked half day'));
    }
  }

  Future<void> _markRange() async {
    final s = _d?.staff;
    if (s == null) return;
    final r = await showAppSheet<_RangeMark>(
      context: context,
      title: gt('Mark several days'),
      sub: gt('A leave of many days, past or planned'),
      builder: (_) => _RangeForm(staff: s),
    );
    if (r == null) return;
    final id = widget.staffId;
    if (r.kind == 'PRESENT') {
      await _apply(() => PayrollApi.instance.markPresent(id, from: r.from, to: r.to), gt('Marked present'));
    } else {
      await _apply(() => PayrollApi.instance.markAbsent(id, from: r.from, to: r.to, kind: r.kind, note: r.note),
          gt('Days marked'));
    }
  }

  Future<void> _edit() async {
    final s = _d?.staff;
    if (s == null) return;
    final ok = await showAppSheet<bool>(
        context: context, title: gt('Edit staff'), builder: (_) => _StaffForm(edit: s));
    if (ok == true) _load();
  }

  Future<void> _salary() async {
    final s = _d?.staff;
    if (s == null) return;
    final ok = await showAppSheet<bool>(
      context: context,
      title: gt('Change salary'),
      sub: gt('The new salary counts from the day you pick; earlier days keep the old salary'),
      builder: (_) => _SalaryForm(staff: s),
    );
    if (ok == true) _load();
  }

  Future<void> _leaveOrRejoin() async {
    final s = _d?.staff;
    if (s == null) return;
    String? leftOn;
    if (s.active) {
      final d = await _pickDay(context, _today(), first: DateTime.parse(s.joinedOn));
      if (d == null) return;
      leftOn = _ymd(d);
    }
    try {
      final d = await PayrollApi.instance.update(s.id,
          name: s.name, mobile: s.mobile, role: s.role, joinedOn: s.joinedOn, leftOn: leftOn, note: s.note);
      if (!mounted) return;
      setState(() => _d = d);
      showToast(leftOn == null ? gt('Working again') : gt('Leaving day saved'), 'success');
      _changeMonth(0);
    } on ApiException catch (e) {
      showToast(e.message, 'error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
            title: d?.staff.name ?? gt('Staff'),
            sub: d == null
                ? ''
                : [
                    if (d.staff.role.isNotEmpty) d.staff.role,
                    '${gt('Joined')} ${_dmy(d.staff.joinedOn)}',
                    if (d.staff.leftOn != null) '${gt('Left')} ${_dmy(d.staff.leftOn!)}',
                  ].join(' · '),
            bell: false,
            onBack: () => go('/admin/staff'),
            actions: [
              if (d != null)
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: AppButton(gt('Pay salary'),
                      size: BtnSize.sm, onTap: () => go('/admin/expenses?payStaff=${d.staff.id}')),
                ),
            ],
          ),
          ScreenScroll(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: d == null
                    ? (_error != null ? ErrorRetry(message: _error!, onRetry: _load) : const SkeletonRows(rows: 6))
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        _summary(d),
                        const SizedBox(height: 12),
                        _CounterLoginCard(key: ValueKey(d.staff.id), staff: d.staff),
                        const SizedBox(height: 12),
                        _calendar(),
                        const SizedBox(height: 12),
                        ReportDownloadButtons(path: '/admin/payroll/staff/${d.staff.id}/export', fileName: 'SALARY'),
                        const SizedBox(height: 12),
                        _months(d),
                        const SizedBox(height: 12),
                        _history(d),
                      ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _summary(PayrollDetail d) {
    final s = d.staff;
    return CardPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${salaryRs(s.monthlySalaryPaise)} ${gt('a month')}', style: _t(18, FontWeight.w800, AppColors.ink)),
              Text(
                  [
                    if (s.mobile.isNotEmpty) s.mobile,
                    '${gt('Salary owed so far')} ${salaryRs(s.creditedPaise)}',
                    '${gt('Paid')} ${salaryRs(s.paidPaise)}',
                  ].join(' · '),
                  style: _t(12.5, FontWeight.w600, AppColors.ink3)),
            ]),
          ),
          payableBadge(s.payablePaise, size: 16),
        ]),
        if (s.note.isNotEmpty) Text(s.note, style: _t(12.5, FontWeight.w600, AppColors.ink2)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppButton(gt('Edit'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _edit),
          AppButton(gt('Change salary'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _salary),
          AppButton(s.active ? gt('Mark as left') : gt('Working again'),
              size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _leaveOrRejoin),
        ]),
      ]),
    );
  }

  Widget _calendar() {
    final c = _cal;
    return CardPanel(
      title: gt('Attendance'),
      trailing: AppButton(gt('Mark several days'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _markRange),
      child: c == null
          ? const SkeletonRows(rows: 3)
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _changeMonth(-1)),
                Expanded(
                  child: Text(monthLabel(c.month),
                      textAlign: TextAlign.center, style: _t(15, FontWeight.w800, AppColors.ink)),
                ),
                IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => _changeMonth(1)),
              ]),
              _grid(c),
              const SizedBox(height: 10),
              Wrap(spacing: 14, runSpacing: 6, children: [
                _legend(AppColors.green, '${gt('Present')} ${c.summary.presentDays}'),
                _legend(AppColors.red, '${gt('Absent')} ${c.summary.absentDays}'),
                _legend(AppColors.gold, '${gt('Half day')} ${c.summary.halfDays}'),
                Text(
                    '${c.summary.credited ? gt('Salary for the month') : gt('Expected salary')}: ${salaryRs(c.summary.earnedPaise)}',
                    style: _t(13, FontWeight.w800, AppColors.ink)),
              ]),
              const SizedBox(height: 4),
              Text(gt('Tap a day to mark it present, absent or half day.'),
                  style: _t(12, FontWeight.w600, AppColors.ink3)),
            ]),
    );
  }

  Widget _legend(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Text(label, style: _t(12.5, FontWeight.w700, AppColors.ink2)),
      ]);

  Widget _grid(PayrollCalendar c) {
    final first = DateTime.parse(c.days.first.day);
    final lead = first.weekday - 1; // Monday first
    final cells = <Widget>[
      for (final w in const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'])
        Center(child: Text(gt(w), style: _t(11, FontWeight.w800, AppColors.ink3))),
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
      for (final day in c.days) _dayCell(day, day.day == c.today),
    ];
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 4,
      crossAxisSpacing: 4,
      childAspectRatio: 1.25,
      children: cells,
    );
  }

  Widget _dayCell(PayrollDay day, bool today) {
    final (bg, fg) = switch (day.status) {
      'ABSENT' => (AppColors.red, Colors.white),
      'HALF_DAY' => (AppColors.gold, AppColors.ink),
      'NOT_EMPLOYED' => (AppColors.bg, AppColors.ink3),
      _ => (const Color(0xFFE3F5EA), AppColors.ink),
    };
    final n = int.tryParse(day.day.split('-').last) ?? 0;
    return Tooltip(
      message: day.note.isEmpty ? '' : day.note,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _tapDay(day),
        child: Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: today ? AppColors.navy : Colors.transparent, width: 2),
          ),
          alignment: Alignment.center,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('$n', style: _t(13, FontWeight.w800, fg)),
            if (day.status == 'ABSENT' || day.status == 'HALF_DAY')
              Text(day.status == 'ABSENT' ? 'A' : '½', style: _t(10, FontWeight.w800, fg)),
          ]),
        ),
      ),
    );
  }

  Widget _months(PayrollDetail d) {
    return CardPanel(
      title: gt('Salary month by month'),
      child: d.months.isEmpty
          ? Text(gt('No months yet.'), style: _t(13, FontWeight.w600, AppColors.ink3))
          : HScroll(
              child: DataTable(
                headingTextStyle: _t(12, FontWeight.w800, AppColors.ink2),
                dataTextStyle: _t(12.5, FontWeight.w600, AppColors.ink),
                columnSpacing: 18,
                columns: [
                  DataColumn(label: Text(gt('Month'))),
                  DataColumn(label: Text(gt('Worked')), numeric: true),
                  DataColumn(label: Text(gt('Absent')), numeric: true),
                  DataColumn(label: Text(gt('Half day')), numeric: true),
                  DataColumn(label: Text(gt('Salary')), numeric: true),
                  DataColumn(label: Text(gt('Paid')), numeric: true),
                  DataColumn(label: Text(gt('Balance')), numeric: true),
                ],
                rows: [
                  for (final m in d.months)
                    DataRow(cells: [
                      DataCell(Text(
                          m.credited ? monthLabel(m.month) : '${monthLabel(m.month)} (${gt('running')})')),
                      DataCell(Text('${m.presentDays}/${m.employedDays}')),
                      DataCell(Text('${m.absentDays}')),
                      DataCell(Text('${m.halfDays}')),
                      DataCell(Text(salaryRs(m.earnedPaise),
                          style: _t(12.5, FontWeight.w700, m.credited ? AppColors.ink : AppColors.ink3))),
                      DataCell(Text(salaryRs(m.paidPaise))),
                      DataCell(payableBadge(m.balancePaise, size: 12.5)),
                    ]),
                ],
              ),
            ),
    );
  }

  Widget _history(PayrollDetail d) {
    return CardPanel(
      title: gt('Salary changes and payments'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final s in d.salaries.reversed)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('${gt('From')} ${_dmy(s.effectiveFrom)}: ${salaryRs(s.monthlyPaise)} ${gt('a month')}',
                style: _t(13, FontWeight.w700, AppColors.ink2)),
          ),
        const Divider(),
        if (d.payments.isEmpty)
          Text(gt('No salary paid yet. Use Pay salary above.'), style: _t(13, FontWeight.w600, AppColors.ink3)),
        for (final p in d.payments)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(
                child: Text(
                  [
                    _paidDay(p.paidAt),
                    p.accountName,
                    if (p.reference.isNotEmpty) p.reference,
                    if (p.cancelled) gt('Cancelled'),
                  ].join(' · '),
                  style: _t(13, FontWeight.w600, p.cancelled ? AppColors.red : AppColors.ink2),
                ),
              ),
              Text(salaryRs(p.amountPaise),
                  style: _t(13.5, FontWeight.w800, p.cancelled ? AppColors.ink3 : AppColors.ink)
                      .copyWith(decoration: p.cancelled ? TextDecoration.lineThrough : null)),
            ]),
          ),
      ]),
    );
  }

  String _paidDay(String iso) {
    final t = parseIst(iso);
    return t == null ? '' : _dmy(_ymd(t));
  }
}

class _RangeMark {
  final String from;
  final String to;
  final String kind;
  final String note;
  const _RangeMark(this.from, this.to, this.kind, this.note);
}

class _RangeForm extends StatefulWidget {
  const _RangeForm({required this.staff});
  final PayrollStaff staff;

  @override
  State<_RangeForm> createState() => _RangeFormState();
}

class _RangeFormState extends State<_RangeForm> {
  DateTimeRange? _range;
  String _kind = 'ABSENT';
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final t = _today();
    final s = widget.staff;
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime.parse(s.joinedOn),
      lastDate: s.leftOn != null ? DateTime.parse(s.leftOn!) : DateTime(t.year + 1, 12, 31),
      initialDateRange: _range,
    );
    if (r != null) setState(() => _range = r);
  }

  @override
  Widget build(BuildContext context) {
    final r = _range;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(
            child: Text(
                r == null ? gt('No days picked') : '${_dmy(_ymd(r.start))} – ${_dmy(_ymd(r.end))}',
                style: _t(14, FontWeight.w800, AppColors.ink)),
          ),
          AppButton(gt('Pick days'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: _pick),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          for (final o in const [('ABSENT', 'Absent'), ('HALF_DAY', 'Half day'), ('PRESENT', 'Present (clear marks)')])
            AppChip(gt(o.$2), small: true, selected: _kind == o.$1, onTap: () => setState(() => _kind = o.$1)),
        ]),
        const SizedBox(height: 10),
        if (_kind != 'PRESENT') AppField(label: gt('Reason (optional)'), controller: _note, maxLength: 200),
        const SizedBox(height: 14),
        AppButton(gt('Save'),
            block: true,
            onTap: r == null
                ? null
                : () => Navigator.of(context).pop(_RangeMark(_ymd(r.start), _ymd(r.end), _kind, _note.text))),
      ]),
    );
  }
}

class _SalaryForm extends StatefulWidget {
  const _SalaryForm({required this.staff});
  final PayrollStaff staff;

  @override
  State<_SalaryForm> createState() => _SalaryFormState();
}

class _SalaryFormState extends State<_SalaryForm> {
  final _amount = TextEditingController();
  late DateTime _from = () {
    final t = _today();
    final firstOfMonth = DateTime(t.year, t.month, 1);
    final joined = DateTime.parse(widget.staff.joinedOn);
    return firstOfMonth.isBefore(joined) ? joined : firstOfMonth;
  }();
  String? _err;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final p = _paise(_amount.text);
    if (p == null || p < 0) {
      setState(() => _err = gt('Enter the monthly salary'));
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await PayrollApi.instance.setSalary(widget.staff.id, p, _ymd(_from));
      showToast(gt('Salary changed'), 'success');
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() {
        _err = e.message;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('${gt('Now')}: ${salaryRs(widget.staff.monthlySalaryPaise)} ${gt('a month')}',
            style: _t(13, FontWeight.w700, AppColors.ink3)),
        const SizedBox(height: 8),
        AppField(label: gt('New monthly salary (₹)'), controller: _amount, numeric: true, error: _err),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Text('${gt('From')}: ${_dmy(_ymd(_from))}', style: _t(13.5, FontWeight.w700, AppColors.ink))),
          AppButton(gt('Change date'), size: BtnSize.sm, variant: BtnVariant.secondary, onTap: () async {
            final d = await _pickDay(context, _from, first: DateTime.parse(widget.staff.joinedOn));
            if (d != null) setState(() => _from = d);
          }),
        ]),
        const SizedBox(height: 14),
        AppButton(gt('Save'), block: true, loading: _busy, onTap: _busy ? null : _save),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// #/admin/salary/register — present / absent register
// ---------------------------------------------------------------------------

/// `#/admin/salary/register` — every worker's attendance for a month, one
/// column per day (P present, A absent, H half day), with totals and the
/// month's salary.
class AdminSalaryRegisterScreen extends StatefulWidget {
  const AdminSalaryRegisterScreen({super.key, this.month});

  final String? month;

  @override
  State<AdminSalaryRegisterScreen> createState() => _AdminSalaryRegisterScreenState();
}

class _AdminSalaryRegisterScreenState extends State<AdminSalaryRegisterScreen> {
  late String _month = widget.month ?? _ym(_today());
  PayrollRegister? _r;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await PayrollApi.instance.register(month: _month);
      if (mounted) setState(() {
        _r = r;
        _error = null;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          AdminHead(
            title: gt('Attendance register'),
            sub: gt('Present and absent days of every worker, month by month'),
            bell: false,
            onBack: () => go('/admin/staff'),
          ),
          ScreenScroll(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                IconButton(
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () {
                      _month = _shiftMonth(_month, -1);
                      _load();
                    }),
                Expanded(
                  child: Text(monthLabel(_month), textAlign: TextAlign.center, style: _t(16, FontWeight.w800, AppColors.ink)),
                ),
                IconButton(
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () {
                      _month = _shiftMonth(_month, 1);
                      _load();
                    }),
              ]),
              const SizedBox(height: 8),
              ReportDownloadButtons(
                  path: '/admin/payroll/register/export', query: {'month': _month}, fileName: 'STAFF_REGISTER_$_month'),
              const SizedBox(height: 10),
              if (_loading && r == null)
                const SkeletonRows(rows: 5)
              else if (_error != null)
                ErrorRetry(message: _error!, onRetry: _load)
              else if (r != null) ...[
                Row(children: [
                  StatTile(icon: 'check', value: '${r.presentDays}', label: 'Present days'),
                  const SizedBox(width: 8),
                  StatTile(icon: 'close', value: '${r.absentDays}', label: 'Absent days'),
                  const SizedBox(width: 8),
                  StatTile(icon: 'clock', value: '${r.halfDays}', label: 'Half days'),
                  const SizedBox(width: 8),
                  StatTile(icon: 'coin', value: salaryRs(r.earnedPaise), label: 'Salary'),
                ]),
                const SizedBox(height: 10),
                if (r.rows.isEmpty)
                  EmptyState(icon: 'users', title: gt('No staff this month'), copy: gt('Nobody worked in this month.'))
                else
                  CardPanel(child: _table(r)),
                const SizedBox(height: 8),
                Text(gt('P present · A absent · H half day · - not working here that day. Tap a name to mark days.'),
                    style: _t(12, FontWeight.w600, AppColors.ink3)),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _table(PayrollRegister r) {
    const cell = 26.0;
    Widget code(String c, {bool future = false}) {
      final (bg, fg) = switch (c) {
        'A' => (AppColors.red, Colors.white),
        'H' => (AppColors.gold, AppColors.ink),
        '-' => (Colors.transparent, AppColors.ink3),
        _ => (future ? Colors.transparent : const Color(0xFFE3F5EA), future ? AppColors.ink3 : AppColors.green),
      };
      return Container(
        width: cell,
        height: cell,
        margin: const EdgeInsets.all(1),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(5)),
        child: Text(c, style: _t(11.5, FontWeight.w800, fg)),
      );
    }

    Widget head(String s, {double w = cell}) => SizedBox(
        width: w + 2, child: Text(s, textAlign: TextAlign.center, style: _t(11, FontWeight.w800, AppColors.ink3)));

    return HScroll(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SizedBox(width: 150, child: Text(gt('Name'), style: _t(12, FontWeight.w800, AppColors.ink2))),
          for (var d = 1; d <= r.daysInMonth; d++) head('$d'),
          head('P', w: 34),
          head('A', w: 34),
          head('H', w: 34),
          SizedBox(width: 110, child: Text(gt('Salary'), textAlign: TextAlign.right, style: _t(12, FontWeight.w800, AppColors.ink2))),
        ]),
        const SizedBox(height: 4),
        for (final row in r.rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(children: [
              SizedBox(
                width: 150,
                child: InkWell(
                  onTap: () => go('/admin/staff/${row.staffId}'),
                  child: Text(row.role.isEmpty ? row.name : '${row.name} · ${row.role}',
                      overflow: TextOverflow.ellipsis,
                      style: _t(12.5, FontWeight.w800, row.active ? AppColors.navy : AppColors.ink3)),
                ),
              ),
              for (var i = 0; i < row.days.length; i++)
                code(row.days[i], future: '${r.month}-${(i + 1).toString().padLeft(2, '0')}'.compareTo(r.today) > 0),
              head('${row.presentDays}', w: 34),
              head('${row.absentDays}', w: 34),
              head('${row.halfDays}', w: 34),
              SizedBox(
                  width: 110,
                  child: Text(salaryRs(row.earnedPaise), textAlign: TextAlign.right, style: _t(12.5, FontWeight.w800, AppColors.ink))),
            ]),
          ),
      ]),
    );
  }
}
