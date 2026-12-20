import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

/// A wide table or row that scrolls sideways when it does not fit, made for a
/// PC: the scrollbar is always shown (and can be dragged), the content can be
/// dragged with the mouse, and Shift + mouse wheel moves it. When it fits, the
/// content is stretched to the full width so nothing looks cut.
class HScroll extends StatefulWidget {
  final Widget child;
  const HScroll({super.key, required this.child});

  @override
  State<HScroll> createState() => _HScrollState();
}

class _HScrollState extends State<HScroll> {
  final _ctl = ScrollController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final scroll = SingleChildScrollView(
        controller: _ctl,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: 14),
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: c.maxWidth.isFinite ? c.maxWidth : 0),
          child: widget.child,
        ),
      );
      return ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad, PointerDeviceKind.stylus},
          scrollbars: false,
        ),
        child: Scrollbar(
          controller: _ctl,
          thumbVisibility: true,
          trackVisibility: true,
          interactive: true,
          thickness: 8,
          radius: const Radius.circular(8),
          child: scroll,
        ),
      );
    });
  }
}
