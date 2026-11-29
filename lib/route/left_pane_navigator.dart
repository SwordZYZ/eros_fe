import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

class LeftPaneNavigator {
  static const navigatorId = 1;

  static int? get visibleId {
    final navigator = Get.nestedKey(navigatorId)?.currentState;
    if (navigator == null ||
        ModalRoute.isCurrentOf(navigator.context) != true) {
      return null;
    }
    return navigatorId;
  }
}
