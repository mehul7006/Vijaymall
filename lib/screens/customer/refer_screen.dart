import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData, MethodChannel;

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
import '../../data/api/referral_api.dart';
import '../../data/local_store.dart';
import '../../nav/nav.dart';
import '../../provider/state_scope.dart';
import '../../theme/app_colors.dart';
import '../admin/admin_labels_common.dart' show labelText;
import '../../widgets/buttons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/fields.dart';
import '../../widgets/panels.dart';
import '../../widgets/shopper_menu_parts.dart';
import '../../widgets/toast.dart';

/// Refer and earn is shown only on phones (the mobile app), never on the
/// counter PCs or the desktop site.
bool referShownHere() =>
    defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

/// The Play Store page of the app; `ref=<code>` in `referrer` comes back to
/// the app after install through Google Play's install referrer.
const _playId = 'com.vijaymall.vijay_super_mall';
String referLink(String code) =>
    'https://play.google.com/store/apps/details?id=$_playId&referrer=ref%3D$code';

const _installRefKey = 'vsm.refer.install';
const _channel = MethodChannel('vsm/install_referrer');

/// The friend's code this phone was installed with (Play Store link), or null
/// for a direct install. Asked from Google Play once, then remembered.
Future<String?> installReferralCode() async {
  if (!referShownHere()) return null;
  final kept = LocalStore.get(_installRefKey);
  if (kept != null) return kept.isEmpty || kept == '-' ? null : kept;
  String? code;
  try {
    final raw = await _channel.invokeMethod<String>('get');
    final m = RegExp(r'(?:^|&)ref=([A-Za-z0-9]{4,20})').firstMatch(Uri.decodeComponent(raw ?? ''));
    code = m?.group(1)?.toUpperCase();
  } catch (_) {
    code = null; // no Play services, iPhone, or an older app build
  }
  LocalStore.set(_installRefKey, code ?? '-');
  return code;
}

/// After a customer signs in on a phone that was installed from a friend's
/// link: uses that code by itself (once), so the friend is rewarded even if
/// nothing is typed. Quiet when there is no code or it cannot be used.
Future<void> autoApplyInstallReferral({bool gu = false}) async {
  if (LocalStore.get('vsm.refer.autoDone') == '1') return;
  final code = await installReferralCode();
  if (code == null) return;
  try {
    final api = ReferralApi(Api.instance.client);
    final m = await api.mine();
    if (m['enabled'] != true || m['canApply'] != true) {
      if (m['enabled'] == true) LocalStore.set('vsm.refer.autoDone', '1');
      return;
    }
    final r = await api.apply(code, source: 'LINK');
    LocalStore.set('vsm.refer.autoDone', '1');
    final welcome = (r['welcomeCoins'] as num?)?.toInt() ?? 0;
    final now = r['appliedStatus'] == 'REWARDED';
    final total = welcome + (now ? ((r['refereeCoins'] as num?)?.toInt() ?? 0) : 0);
    showToast(gu
        ? 'મિત્રનો કોડ $code લાગુ થયો.${total > 0 ? ' $total કોઈન્સ મળ્યા.' : ''}${now ? '' : ' પહેલો ઓર્ડર મળ્યા પછી ${r['refereeCoins']} કોઈન્સ.'}'
        : "Your friend's code $code was added.${total > 0 ? ' $total coins added.' : ''}${now ? '' : ' ${r['refereeCoins']} more coins after your first order.'}");
  } catch (_) {
    // try again at the next sign-in
  }
}

/// The friend's-code box on the first-time setup page: shown on a phone while
/// refer and earn is on and the new customer can still use a code. A code
/// from the install link is filled in by itself.
class ReferralCodeBox extends StatefulWidget {
  const ReferralCodeBox({super.key, required this.gu});
  final bool gu;

  @override
  State<ReferralCodeBox> createState() => _ReferralCodeBoxState();
}

class _ReferralCodeBoxState extends State<ReferralCodeBox> {
  Map<String, dynamic>? _m;
  final _code = TextEditingController();
  String? _err;
  bool _busy = false;
  bool _fromLink = false;

  @override
  void initState() {
    super.initState();
    if (!referShownHere() || !StateScope.read(context).backendMode) return;
    () async {
      final link = await installReferralCode();
      try {
        final m = await ReferralApi(Api.instance.client).mine();
        if (!mounted) return;
        setState(() {
          _m = m;
          if (link != null && _code.text.isEmpty) {
            _code.text = link;
            _fromLink = true;
          }
        });
      } catch (_) {}
    }();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    final gu = widget.gu;
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _err = gu ? 'મિત્રનો કોડ લખો' : "Type your friend's code");
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final m = await ReferralApi(Api.instance.client).apply(code, source: _fromLink ? 'LINK' : 'CODE');
      LocalStore.set('vsm.refer.autoDone', '1');
      if (!mounted) return;
      setState(() {
        _m = m;
        _busy = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _err = e.fields['code'] ?? e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _m;
    final gu = widget.gu;
    if (m == null || m['enabled'] != true) return const SizedBox.shrink();
    final applied = '${m['appliedCode'] ?? ''}';
    if (applied.isEmpty && m['canApply'] != true) return const SizedBox.shrink();
    final welcome = (m['welcomeCoins'] as num?)?.toInt() ?? 0;
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: CardPanel(
        title: gu ? 'મિત્રનો રેફરલ કોડ (વૈકલ્પિક)' : "Friend's referral code (optional)",
        child: applied.isNotEmpty
            ? Text(
                m['appliedStatus'] == 'REWARDED'
                    ? (gu ? 'કોડ $applied લાગુ થયો. તમારા કોઈન્સ વોલેટમાં ઉમેરાઈ ગયા.' : 'Code $applied added. Your coins are in your wallet.')
                    : (gu
                        ? 'કોડ $applied લાગુ થયો. પહેલો ઓર્ડર મળ્યા પછી ${m['refereeCoins']} કોઈન્સ મળશે.'
                        : 'Code $applied added. You get ${m['refereeCoins']} coins when your first order is delivered.'),
                style: labelText(13.5, FontWeight.w700, AppColors.green))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(
                    m['requireFirstOrder'] == false
                        ? (gu
                            ? 'મિત્રનો કોડ લખો અને હમણાં જ ${welcome + ((m['refereeCoins'] as num?)?.toInt() ?? 0)} કોઈન્સ મેળવો.'
                            : "Type a friend's code and get ${welcome + ((m['refereeCoins'] as num?)?.toInt() ?? 0)} coins right away.")
                        : (gu
                            ? 'મિત્રનો કોડ લખો અને${welcome > 0 ? ' હમણાં $welcome કોઈન્સ અને' : ''} પહેલા ઓર્ડર પછી ${m['refereeCoins']} કોઈન્સ મેળવો.'
                            : "Type a friend's code to get${welcome > 0 ? ' $welcome coins now and' : ''} ${m['refereeCoins']} coins after your first order."),
                    style: labelText(13, FontWeight.w600, AppColors.ink2)),
                const SizedBox(height: 8),
                AppField(
                  controller: _code,
                  value: _code.text,
                  placeholder: 'VSM…',
                  uppercase: true,
                  maxLength: 20,
                  error: _err,
                  onChanged: (_) => setState(() {
                    _err = null;
                    _fromLink = false;
                  }),
                ),
                const SizedBox(height: 8),
                AppButton(gu ? 'કોડ લાગુ કરો' : 'Use this code', loading: _busy, onTap: _apply),
              ]),
      ),
    );
  }
}

/// The menu row on the profile page: appears only on a phone and only while
/// the admin has refer and earn switched on; otherwise takes no space.
class ReferMenuCard extends StatefulWidget {
  const ReferMenuCard({super.key, required this.gu});
  final bool gu;

  @override
  State<ReferMenuCard> createState() => _ReferMenuCardState();
}

class _ReferMenuCardState extends State<ReferMenuCard> {
  Map<String, dynamic>? _m;

  @override
  void initState() {
    super.initState();
    if (referShownHere() && StateScope.read(context).backendMode) {
      final gu = widget.gu;
      () async {
        await autoApplyInstallReferral(gu: gu);
        try {
          final m = await ReferralApi(Api.instance.client).mine();
          if (mounted) setState(() => _m = m);
        } catch (_) {}
      }();
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _m;
    if (m == null || m['enabled'] != true) return const SizedBox.shrink();
    final gu = widget.gu;
    final coins = m['referrerCoins'] ?? 0;
    return ShopperMenuCard(
      gu: gu,
      icon: 'gift',
      toneIndex: 2,
      title: gu ? 'રેફર કરો અને કમાઓ' : 'Refer and earn',
      sub: ((m['pendingCoins'] as num?)?.toInt() ?? 0) > 0
          ? (gu ? '${m['pendingCoins']} કોઈન્સ બાકી · દરેક મિત્ર માટે $coins' : '${m['pendingCoins']} coins pending · $coins for every friend')
          : (gu ? 'દરેક મિત્ર માટે $coins કોઈન્સ મેળવો' : 'Get $coins coins for every friend'),
      onTap: () => go('/refer'),
    );
  }
}

/// `#/refer` — the customer's code to share, what each side gets, their
/// referrals, and a box for a friend's code (new customers only).
class ReferScreen extends StatefulWidget {
  const ReferScreen({super.key});

  @override
  State<ReferScreen> createState() => _ReferScreenState();
}

class _ReferScreenState extends State<ReferScreen> {
  late final ReferralApi _api = ReferralApi(Api.instance.client);
  Map<String, dynamic>? _m;
  String? _error;
  String _friend = '';
  String? _friendErr;
  bool _applying = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final m = await _api.mine();
      if (!mounted) return;
      setState(() {
        _m = m;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is ApiException ? e.message : 'Could not load');
    }
  }

  Future<void> _apply(bool gu) async {
    final code = _friend.trim();
    if (code.isEmpty) {
      setState(() => _friendErr = gu ? 'મિત્રનો કોડ લખો' : "Type your friend's code");
      return;
    }
    setState(() {
      _applying = true;
      _friendErr = null;
    });
    try {
      final m = await _api.apply(code, source: 'CODE');
      if (!mounted) return;
      setState(() {
        _m = m;
        _applying = false;
      });
      showToast(m['appliedStatus'] == 'REWARDED'
          ? (gu ? 'કોડ લાગુ થયો. તમારા કોઈન્સ વોલેટમાં ઉમેરાઈ ગયા.' : 'Code added. Your coins are in your wallet.')
          : (gu
              ? 'કોડ લાગુ થયો. પહેલો ઓર્ડર મળ્યા પછી તમને ${m['refereeCoins']} કોઈન્સ મળશે.'
              : 'Code added. You get ${m['refereeCoins']} coins when your first order is delivered.'));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _applying = false;
        _friendErr = e.fields['code'] ?? e.message;
      });
    }
  }

  String _shareText(bool gu, Map<String, dynamic> m) => gu
      ? 'Vijay Super Mall એપ પરથી ખરીદી કરો અને મારો કોડ ${m['code']} વાપરો. પહેલા ઓર્ડર પર તમને ${m['refereeCoins']} કોઈન્સ મળશે.\nએપ: ${referLink('${m['code']}')}'
      : 'Shop on the Vijay Super Mall app and use my code ${m['code']}. You get ${m['refereeCoins']} coins on your first order.\nGet the app: ${referLink('${m['code']}')}';

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final gu = state.lang == 'gu';
    final m = _m;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          const StatusBar(),
          ScreenBar(
            title: gu ? 'રેફર કરો અને કમાઓ' : 'Refer and earn',
            sub: gu ? 'મિત્રોને બોલાવો, બંનેને કોઈન્સ' : 'Invite friends, you both get coins',
            onBack: () => go('/profile'),
          ),
          Expanded(
            child: m == null
                ? Center(
                    child: _error == null
                        ? const CircularProgressIndicator()
                        : Text(_error!, style: labelText(14, FontWeight.w600, AppColors.red)))
                : m['enabled'] != true
                    ? Center(
                        child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                            gu ? 'રેફર કરો અને કમાઓ હાલ બંધ છે.' : 'Refer and earn is not running right now.',
                            textAlign: TextAlign.center,
                            style: labelText(14, FontWeight.w600)),
                      ))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: _body(gu, m)),
                      ),
          ),
        ]),
      ),
    );
  }

  List<Widget> _body(bool gu, Map<String, dynamic> m) {
    final minRs = ((m['minOrderPaise'] as num? ?? 0) / 100).round();
    final applied = '${m['appliedCode'] ?? ''}';
    return [
      CardPanel(
        title: gu ? 'તમારો કોડ' : 'Your code',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.goldTint,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.gold, width: 1.5),
            ),
            child: SelectableText('${m['code']}',
                textAlign: TextAlign.center,
                style: labelText(28, FontWeight.w900).copyWith(letterSpacing: 3)),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: AppButton(gu ? 'કોડ કોપી કરો' : 'Copy code', variant: BtnVariant.secondary, onTap: () async {
                await Clipboard.setData(ClipboardData(text: '${m['code']}'));
                showToast(gu ? 'કોડ કોપી થયો' : 'Code copied');
              }),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(gu ? 'મેસેજ કોપી કરો' : 'Copy invite message', onTap: () async {
                await Clipboard.setData(ClipboardData(text: _shareText(gu, m)));
                showToast(gu ? 'મેસેજ કોપી થયો. WhatsApp માં પેસ્ટ કરો.' : 'Message copied. Paste it in WhatsApp.');
              }),
            ),
          ]),
        ]),
      ),
      const SizedBox(height: 12),
      CardPanel(
        title: gu ? 'કેવી રીતે કામ કરે છે' : 'How it works',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _step('1', gu ? 'તમારો કોડ મિત્રને મોકલો.' : 'Send your code to a friend.'),
          _step('2',
              gu ? 'મિત્ર એપમાં જોડાઈને ${m['joinDays']} દિવસમાં, પહેલા ઓર્ડર પહેલાં કોડ લખે.' : 'Your friend joins the app and types the code within ${m['joinDays']} days, before their first order.'),
          if (m['requireFirstOrder'] == false)
            _step('3',
                gu
                    ? 'મિત્ર કોડ લખે કે તરત તમને ${m['referrerCoins']} અને મિત્રને ${m['refereeCoins']} કોઈન્સ મળે. કોઈ ઓર્ડરની જરૂર નથી.'
                    : 'As soon as your friend enters the code, you get ${m['referrerCoins']} coins and your friend gets ${m['refereeCoins']}. No order needed.')
          else
          _step('3',
              gu
                  ? 'મિત્રનો પહેલો ઓર્ડર${minRs > 0 ? ' (₹$minRs કે વધુ)' : ''} મળ્યા પછી તમને ${m['referrerCoins']} અને મિત્રને ${m['refereeCoins']} કોઈન્સ મળે.'
                  : "When your friend's first order${minRs > 0 ? ' (₹$minRs or more)' : ''} is delivered, you get ${m['referrerCoins']} coins and your friend gets ${m['refereeCoins']}."),
        ]),
      ),
      const SizedBox(height: 12),
      CardPanel(
        title: gu ? 'તમારા રેફરલ' : 'Your referrals',
        child: Row(children: [
          _stat(gu ? 'જોડાયા' : 'Joined', '${m['invited'] ?? 0}'),
          _stat(m['requireFirstOrder'] == false ? (gu ? 'કોઈન્સ મળ્યા' : 'Rewarded') : (gu ? 'ઓર્ડર કર્યો' : 'Ordered'), '${m['rewarded'] ?? 0}'),
          _stat(gu ? 'મળેલા કોઈન્સ' : 'Coins earned', '${m['coinsEarned'] ?? 0}'),
          _stat(gu ? 'બાકી કોઈન્સ' : 'Coins pending', '${m['pendingCoins'] ?? 0}'),
        ]),
      ),
      const SizedBox(height: 12),
      if (applied.isNotEmpty)
        CardPanel(
          title: gu ? 'મિત્રનો કોડ' : "Friend's code",
          child: Text(
              m['appliedStatus'] == 'REWARDED'
                  ? (gu ? '$applied વાપર્યો. તમને ${m['refereeCoins']} કોઈન્સ મળી ગયા.' : 'You used $applied. Your coins have been added.')
                  : (gu
                      ? '$applied વાપર્યો. ${m['myPendingCoins']} કોઈન્સ બાકી: પહેલો ઓર્ડર મળ્યા પછી મળશે.'
                      : 'You used $applied. ${m['myPendingCoins']} coins pending: they come when your first order is delivered.'),
              style: labelText(14, FontWeight.w600)),
        )
      else if (m['canApply'] == true)
        CardPanel(
          title: gu ? 'મિત્રનો કોડ છે?' : "Have a friend's code?",
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppField(
              value: _friend,
              placeholder: 'VSM…',
              uppercase: true,
              maxLength: 20,
              error: _friendErr,
              onChanged: (v) => setState(() {
                _friend = v;
                _friendErr = null;
              }),
            ),
            const SizedBox(height: 8),
            AppButton(gu ? 'કોડ લાગુ કરો' : 'Use this code', loading: _applying, onTap: () => _apply(gu)),
          ]),
        ),
    ];
  }

  Widget _step(String n, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(radius: 11, backgroundColor: AppColors.gold, child: Text(n, style: labelText(12, FontWeight.w800, Colors.white))),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: labelText(14, FontWeight.w600))),
        ]),
      );

  Widget _stat(String label, String value) => Expanded(
        child: Column(children: [
          Text(value, style: labelText(22, FontWeight.w900)),
          const SizedBox(height: 2),
          Text(label, style: labelText(12, FontWeight.w600, AppColors.ink3), textAlign: TextAlign.center),
        ]),
      );
}
