import 'package:flutter/foundation.dart';

import 'api/api_exception.dart';
import 'api/api_service.dart';
import 'api/label_api.dart';
import 'api/label_dto.dart';
import 'local_store.dart';

/// Cache of the label templates plus the per-device choices the guide asks to
/// remember (last template, last output mode).
class LabelStore extends ChangeNotifier {
  LabelStore._();
  static final LabelStore instance = LabelStore._();

  static const _kTemplate = 'vsm.label.template';
  // a new name: PCs that remember "PDF" from before must not keep printing
  // rolls through the print window (wrong paper size, one label over many)
  static const _kMode = 'vsm.label.mode2';
  static const _kMoveX = 'vsm.label.moveX';
  static const _kMoveY = 'vsm.label.moveY';

  /// The shop's small roll: 34 x 20 mm, 3 stickers across ("3420").
  static const roll3420 = '00000000-0000-0000-0000-00000000a004';

  /// The shop's big roll: 100 x 50 mm, 1 across ("10050").
  static const roll10050 = '00000000-0000-0000-0000-00000000a005';

  LabelApi? _api;
  LabelApi get api => _api ??= LabelApi(Api.instance.client);

  List<LabelTemplate> templates = const [];
  bool loaded = false;
  bool loading = false;
  String? error;

  String? get lastTemplateId => LocalStore.get(_kTemplate);
  set lastTemplateId(String? v) {
    if (v == null) {
      LocalStore.remove(_kTemplate);
    } else {
      LocalStore.set(_kTemplate, v);
    }
  }

  String? get lastMode => LocalStore.get(_kMode);

  /// How far this PC's printer is off, in mm (+ = right / down).
  double get moveX => double.tryParse(LocalStore.get(_kMoveX) ?? '') ?? 0;
  set moveX(double v) => LocalStore.set(_kMoveX, '$v');
  double get moveY => double.tryParse(LocalStore.get(_kMoveY) ?? '') ?? 0;
  set moveY(double v) => LocalStore.set(_kMoveY, '$v');

  set lastMode(String? v) => v == null ? LocalStore.remove(_kMode) : LocalStore.set(_kMode, v);

  LabelTemplate? byId(String? id) {
    for (final t in templates) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Loads every template (the server has few; page size 50).
  Future<void> load({bool force = false}) async {
    if (loading || (loaded && !force)) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final all = <LabelTemplate>[];
      var page = 0;
      while (true) {
        final r = await api.templates(page: page, size: 50);
        all.addAll(r.items);
        if (!r.hasMore || r.items.isEmpty || page > 20) break;
        page++;
      }
      templates = all;
      loaded = true;
    } on ApiException catch (e) {
      error = e.messageWithRef;
    } catch (_) {
      error = 'Could not reach the server. Please try again.';
    } finally {
      loading = false;
      notifyListeners();
    }
  }
}
