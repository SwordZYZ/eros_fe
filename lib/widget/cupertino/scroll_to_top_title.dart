import 'package:flutter/cupertino.dart';

void scrollToTop(ScrollController? controller) {
  if (controller == null || controller.positions.length != 1) {
    return;
  }
  final position = controller.position;
  if (!position.hasContentDimensions) {
    return;
  }

  position.animateTo(
    position.minScrollExtent,
    duration: const Duration(milliseconds: 500),
    curve: Curves.ease,
  );
}

class ScrollToTopTitle extends StatelessWidget {
  const ScrollToTopTitle({
    super.key,
    required this.controller,
    required this.child,
  });

  final ScrollController? controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => scrollToTop(controller),
        child: child,
      ),
    );
  }
}
