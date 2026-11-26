import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

import 'routes.dart';
import 'second_observer.dart';

class RightPaneNavigator {
  static const navigatorId = 2;

  static int? get id => isLayoutLarge || Global.isIPad ? navigatorId : null;

  static int? idFor(BuildContext context) {
    final right = Get.nestedKey(navigatorId)?.currentState;
    return right != null && identical(Navigator.maybeOf(context), right)
        ? navigatorId
        : null;
  }

  static List<PageRoute<dynamic>> get pages => SecondNavigatorObserver().history
      .whereType<PageRoute<dynamic>>()
      .where(
        (route) =>
            route.isActive &&
            route.settings.name != EHRoutes.empty &&
            route.settings.name != Navigator.defaultRouteName,
      )
      .toList();

  static Future<dynamic> open(String name, {Object? arguments}) async {
    final navigator = id == null ? null : Get.nestedKey(id)?.currentState;
    if (navigator == null) {
      return Get.toNamed(name, arguments: arguments, preventDuplicates: false);
    }

    // Remove the entire previous flow before starting the new transition.
    final history = SecondNavigatorObserver().history.toList();
    for (final route in history.reversed) {
      if (!route.isActive || route.navigator != navigator) {
        continue;
      }
      if (route.isFirst || route.settings.name == EHRoutes.empty) {
        break;
      }
      navigator.removeRoute(route);
    }
    return Get.toNamed(
      name,
      arguments: arguments,
      id: navigatorId,
      preventDuplicates: false,
    );
  }
}
