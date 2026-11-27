import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/pages/tab/controller/toplist_controller.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

import 'first_observer.dart';
import 'main_observer.dart';
import 'right_pane_navigator.dart';
import 'routes.dart';
import 'second_observer.dart';

class BackDestinationTitle {
  static final _titles = Expando<String>();

  static void register(BuildContext context, String? title) {
    final route = ModalRoute.of(context);
    if (route != null && title != null && title.trim().isNotEmpty) {
      _titles[route] = title;
    }
  }

  static String? of(BuildContext context) {
    final current = ModalRoute.of(context);
    if (current == null) return null;

    final left = Get.nestedKey(1)?.currentState;
    final right = Get.nestedKey(RightPaneNavigator.navigatorId)?.currentState;
    final navigator = current.navigator;
    final history = identical(navigator, right)
        ? SecondNavigatorObserver().history
        : identical(navigator, left)
        ? FirstNavigatorObserver().history
        : MainNavigatorObserver().history;
    final index = history.indexOf(current);
    if (index < 0) return null;
    final previous = history
        .take(index)
        .whereType<PageRoute<dynamic>>()
        .lastOrNull;
    if (previous == null) return null;

    final l10n = L10n.of(context);
    switch (previous.settings.name) {
      case EHRoutes.empty:
        final visibleLeft = FirstNavigatorObserver().history
            .whereType<PageRoute<dynamic>>()
            .where((route) => route.navigator == left && route.isCurrent)
            .lastOrNull;
        return visibleLeft == null ? _tabTitle() : _pageTitle(visibleLeft);
      case EHRoutes.root:
      case EHRoutes.home:
        return _tabTitle();
      default:
        return _pageTitle(previous) ??
            (previous.settings.name == EHRoutes.galleryComment
                ? l10n.gallery_comments
                : null);
    }
  }

  static String? _pageTitle(Route<dynamic> route) =>
      route.settings.name == EHRoutes.root ||
          route.settings.name == EHRoutes.home
      ? _tabTitle()
      : _titles[route];

  static String? _tabTitle() {
    if (!Get.isRegistered<TabHomeController>()) return null;
    final home = Get.find<TabHomeController>();
    if (home.currRoute == EHRoutes.toplist &&
        Get.isRegistered<TopListViewController>()) {
      return Get.find<TopListViewController>().getTopListTitle;
    }
    return tabPages.tabTitles[home.currRoute];
  }
}
