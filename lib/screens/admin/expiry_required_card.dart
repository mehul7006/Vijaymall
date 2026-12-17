import 'package:flutter/material.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_service.dart' show Api;
import '../../data/api/purchase_api.dart';
import '../../state/gu_strings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/controls.dart';
import '../../widgets/panels.dart';
import '../../widgets/toast.dart';
import 'admin_labels_common.dart' show labelText;

/// The admin's switch for `purchase.expiryRequired`: when on, a purchase
/// cannot be saved until every item has its expiry date. Saved at once.
class ExpiryRequiredCard extends StatefulWidget {
  const ExpiryRequiredCard({super.key});

  @override
  State<ExpiryRequiredCard> createState() => _ExpiryRequiredCardState();
}

class _ExpiryRequiredCardState extends State<ExpiryRequiredCard> {
  bool? _on;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    PurchaseApi(Api.instance.client).expiryRequired().then((v) {
      if (mounted) setState(() => _on = v);
    }).catchError((_) {
      if (mounted) setState(() => _on = false);
    });
  }

  Future<void> _set(bool v) async {
    setState(() => _saving = true);
    try {
      await Api.instance.ops.saveConfig({'purchase.expiryRequired': '$v'});
      if (!mounted) return;
      setState(() {
        _on = v;
        _saving = false;
      });
      showToast(v ? gt('Expiry date is now compulsory on purchases') : gt('Expiry date is now optional on purchases'));
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(e is ApiException ? e.message : gt('Could not save'), 'error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = _on;
    return CardPanel(
      title: gt('Purchase entry'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(gt('Expiry date compulsory on purchases'), style: labelText(13.5, FontWeight.w800))),
          if (on == null)
            const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
          else
            AppSwitch(value: on, onChanged: _saving ? null : _set),
        ]),
        const SizedBox(height: 4),
        Text(
            on == true
                ? gt('On: the expiry date shows next to qty and cost, and a purchase cannot be saved until every item has it.')
                : gt('Off: the expiry date is optional (under "Discount, HSN, MRP, batch, packed on, expiry").'),
            style: labelText(12, FontWeight.w600, on == true ? AppColors.green : AppColors.ink3)),
      ]),
    );
  }
}
