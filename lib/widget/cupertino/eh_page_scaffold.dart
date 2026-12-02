import 'package:eros_fe/route/navigation_region.dart';
import 'package:flutter/cupertino.dart';

class EhPageScaffold extends StatelessWidget {
  const EhPageScaffold({
    super.key,
    this.navigationBar,
    this.backgroundColor,
    this.resizeToAvoidBottomInset = true,
    required this.child,
  }) : _protectRightPane = false;

  const EhPageScaffold.menu({
    super.key,
    this.navigationBar,
    this.backgroundColor,
    this.resizeToAvoidBottomInset = true,
    required this.child,
  }) : _protectRightPane = true;

  final bool _protectRightPane;
  final ObstructingPreferredSizeWidget? navigationBar;
  final Color? backgroundColor;
  final bool resizeToAvoidBottomInset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final region = NavigationRegionScope.maybeOf(context);

    if (region == null || !region.isIPad) {
      return CupertinoPageScaffold(
        navigationBar: navigationBar,
        backgroundColor: backgroundColor,
        resizeToAvoidBottomInset: resizeToAvoidBottomInset,
        child: child,
      );
    }

    final primary = context
        .dependOnInheritedWidgetOfExactType<PrimaryScrollController>();
    final controller = primary?.controller;

    PrimaryScrollController withRouteController(Widget child) {
      if (primary == null || controller == null) {
        return PrimaryScrollController.none(child: child);
      }
      return PrimaryScrollController(
        controller: controller,
        automaticallyInheritForPlatforms:
            primary.automaticallyInheritForPlatforms,
        scrollDirection: primary.scrollDirection,
        child: child,
      );
    }

    // The native scaffold listens for status-bar taps. Keep the route's
    // controller available to its content and preserve that subtree on resize.
    final scaffold = CupertinoPageScaffold(
      navigationBar: navigationBar,
      backgroundColor: backgroundColor,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      child: withRouteController(child),
    );
    return region.region == NavigationRegion.right && !_protectRightPane
        ? withRouteController(scaffold)
        : PrimaryScrollController.none(child: scaffold);
  }
}
