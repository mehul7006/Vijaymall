import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import 'store_profile_cache.dart';

/// The logo at the bottom of the printed bill: the one uploaded in Shop
/// settings, made pure black on white (a receipt printer has no colours, and
/// grey comes out as a pale dot pattern). Without an uploaded logo the one
/// that came with the app is used.
class BillLogo {
  BillLogo._(this.png, this.width, this.height);

  final Uint8List png;
  final int width;
  final int height;

  String get base64 => base64Encode(png);

  static const _asset = 'assets/bill/logo.png';
  static String? _for;
  static BillLogo? _made;

  static Future<BillLogo> load() async {
    final hub = StoreProfileHub.instance;
    final p = hub.profile;
    final path = p != null && p.hasLogo ? p.logoPath : '';
    if (_made != null && _for == path) return _made!;
    if (path.isNotEmpty) {
      // the large size first, then the copy kept on this device
      for (final get in [() => _download(p!.logoUrlResolved(size: 1000)), () async => hub.logoBytes]) {
        try {
          final bytes = await get();
          if (bytes == null) continue;
          final l = await blackOnWhite(bytes);
          if (l == null) continue;
          _for = path;
          return _made = l;
        } catch (_) {
          // try the next one
        }
      }
    }
    final d = await rootBundle.load(_asset);
    final l = BillLogo._(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes), 900, 553);
    // an uploaded logo that could not be read now is tried again next time
    if (path.isEmpty) {
      _for = path;
      _made = l;
    }
    return l;
  }

  static Future<Uint8List?> _download(String url) async {
    final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 4));
    return r.statusCode == 200 && r.bodyBytes.isNotEmpty ? r.bodyBytes : null;
  }

  /// Everything that clearly differs from the picture's background becomes
  /// black, the background white, and empty edges are cut off. Null when
  /// nothing would be left.
  static Future<BillLogo?> blackOnWhite(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final src = (await codec.getNextFrame()).image;
    final w = src.width, h = src.height;
    final raw = (await src.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!.buffer.asUint8List();
    // transparent parts count as white paper
    int c(int i, int ch) {
      final a = raw[i + 3];
      return (raw[i + ch] * a + 255 * (255 - a)) ~/ 255;
    }

    // background = the most common colour along the edge
    final seen = <int, int>{};
    void edge(int x, int y) {
      final i = (y * w + x) * 4;
      final k = (c(i, 0) >> 4) << 8 | (c(i, 1) >> 4) << 4 | (c(i, 2) >> 4);
      seen[k] = (seen[k] ?? 0) + 1;
    }

    for (var x = 0; x < w; x++) {
      edge(x, 0);
      edge(x, h - 1);
    }
    for (var y = 0; y < h; y++) {
      edge(0, y);
      edge(w - 1, y);
    }
    final bg = seen.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    final br = (bg >> 8) * 17, bgr = ((bg >> 4) & 15) * 17, bb = (bg & 15) * 17;
    final far = Uint8List(w * h);
    var most = 0;
    for (var p = 0; p < w * h; p++) {
      final i = p * 4;
      final d = [(c(i, 0) - br).abs(), (c(i, 1) - bgr).abs(), (c(i, 2) - bb).abs()]
          .reduce((a, b) => a > b ? a : b);
      far[p] = d;
      if (d > most) most = d;
    }
    if (most < 40) return null;
    final cut = (most * .4).round();
    var x0 = w, y0 = h, x1 = -1, y1 = -1;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (far[y * w + x] < cut) continue;
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
    }
    if (x1 <= x0 || y1 <= y0) return null;
    final nw = x1 - x0 + 1, nh = y1 - y0 + 1;
    final out = Uint8List(nw * nh * 4);
    for (var y = 0; y < nh; y++) {
      for (var x = 0; x < nw; x++) {
        final v = far[(y + y0) * w + x + x0] >= cut ? 0 : 255;
        final o = (y * nw + x) * 4;
        out[o] = out[o + 1] = out[o + 2] = v;
        out[o + 3] = 255;
      }
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(out, nw, nh, ui.PixelFormat.rgba8888, done.complete);
    final img = await done.future;
    final png = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    return BillLogo._(png, nw, nh);
  }
}
