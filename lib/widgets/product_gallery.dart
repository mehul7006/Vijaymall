import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../data/api/product_images_api.dart';
import '../theme/app_colors.dart';
import 'app_icon.dart';

/// The product picture on the product page. When the product has a second
/// picture the customer swipes (or drags with the mouse, or taps the dots) to
/// see it. Without a backend id or a second picture it is just [art].
class ProductGallery extends StatefulWidget {
  final String art;
  final String? backendId;
  final double size;

  const ProductGallery({super.key, required this.art, required this.backendId, required this.size});

  @override
  State<ProductGallery> createState() => _ProductGalleryState();
}

class _ProductGalleryState extends State<ProductGallery> {
  List<String> _images = const [];
  final _page = PageController();
  int _at = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ProductGallery old) {
    super.didUpdateWidget(old);
    if (old.backendId != widget.backendId) {
      _images = const [];
      _at = 0;
      if (_page.hasClients) _page.jumpToPage(0);
      _load();
    }
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = widget.backendId;
    if (id == null) return;
    final list = await ProductImagesApi.instance.shop(id);
    if (mounted && id == widget.backendId) setState(() => _images = list);
  }

  void _go(int i) => _page.animateToPage(i, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    if (_images.length < 2) return ProductArtView(widget.art, size: s);
    return SizedBox(
      width: s,
      height: s,
      child: Stack(children: [
        ScrollConfiguration(
          // let a mouse drag swipe too (web / desktop)
          behavior: ScrollConfiguration.of(context).copyWith(dragDevices: {
            PointerDeviceKind.touch,
            PointerDeviceKind.mouse,
            PointerDeviceKind.trackpad,
            PointerDeviceKind.stylus,
          }),
          child: PageView(
            controller: _page,
            onPageChanged: (i) => setState(() => _at = i),
            children: [for (final u in _images) ProductArtView(u, size: s)],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: s * 0.08,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < _images.length; i++)
              GestureDetector(
                onTap: () => _go(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _at ? 18 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == _at ? AppColors.navy : const Color(0x8C1F2A6B),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.white, width: 1),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}
