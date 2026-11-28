import 'package:flutter/widgets.dart';

enum NavigationRegion { single, left, right }

class NavigationRegionScope extends InheritedWidget {
  const NavigationRegionScope({
    super.key,
    required this.region,
    required this.isIPad,
    required super.child,
  });

  static NavigationRegionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NavigationRegionScope>();

  final NavigationRegion region;
  final bool isIPad;

  @override
  bool updateShouldNotify(NavigationRegionScope oldWidget) =>
      region != oldWidget.region || isIPad != oldWidget.isIPad;
}
