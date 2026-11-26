import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/route/app_pages.dart';
import 'package:eros_fe/route/first_observer.dart';
import 'package:eros_fe/route/main_observer.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/route/right_pane_navigator.dart';
import 'package:eros_fe/route/second_observer.dart';
import 'package:eros_fe/widget/cupertino/split_left_scroll_scope.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import 'empty.dart';
import 'home_page_small.dart';
import 'resizable_split_view.dart';

class TabHomeLarge extends StatefulWidget {
  const TabHomeLarge({super.key, required this.split});

  final bool split;

  @override
  State<TabHomeLarge> createState() => _TabHomeLargeState();
}

class _TabHomeLargeState extends State<TabHomeLarge> {
  late final _RightPaneObserver _rightPaneObserver = _RightPaneObserver(
    _onRightPaneChanged,
  );
  final _generateRightRoute = AppPages.onGenerateRoute(
    rightPaneTransition: _RightPaneTransition(),
  );
  PageRoute<dynamic>? _rightPaneRoot;

  void _onRightPaneChanged(PageRoute<dynamic>? route) {
    final binding = WidgetsBinding.instance;
    // The last animation frame may already have ended when the route completes.
    binding.addPostFrameCallback((_) {
      if (mounted && _rightPaneRoot != route) {
        setState(() => _rightPaneRoot = route);
      }
    });
    binding.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final LayoutServices layoutServices = Get.find();
    final mainNavigatorObserver = MainNavigatorObserver();
    final left = Navigator(
      key: Get.nestedKey(1),
      observers: [
        FirstNavigatorObserver(),
        if (mainNavigatorObserver.navigator == null) mainNavigatorObserver,
      ],
      onGenerateRoute: (settings) {
        final route = AppPages.routes.firstWhereOrNull(
          (GetPage page) => page.name == settings.name,
        );
        if (route != null &&
            route.name != EHRoutes.root &&
            route.name != EHRoutes.home) {
          return GetPageRoute(
            settings: settings,
            showCupertinoParallax: false,
            page: () {
              final page = route.page();
              if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
                return SplitLeftScrollScope(child: page);
              }
              return page;
            },
          );
        }
        return GetPageRoute(
          settings: settings,
          page: () => const TabHomeSmall(),
          showCupertinoParallax: false,
        );
      },
    );
    final right = Navigator(
      key: Get.nestedKey(RightPaneNavigator.navigatorId),
      observers: [SecondNavigatorObserver(), _rightPaneObserver],
      initialRoute: EHRoutes.empty,
      onGenerateRoute: (settings) {
        if (settings.name == EHRoutes.empty ||
            settings.name == Navigator.defaultRouteName) {
          return GetPageRoute(
            settings: settings,
            routeName: EHRoutes.empty,
            page: () => Builder(
              builder: (context) => ResizableSplitView.isSplitOf(context)
                  ? const EmptyPage()
                  : const SizedBox.expand(),
            ),
          );
        }
        return _generateRightRoute(settings);
      },
    );
    return Obx(
      () => ResizableSplitView(
        split: widget.split,
        showRight: _rightPaneRoot != null,
        proportion: layoutServices.sideProportion,
        onProportionChanged: (value) => layoutServices.sideProportion = value,
        left: _withRightPaneParallax(left),
        right: right,
      ),
    );
  }

  Widget _withRightPaneParallax(Widget child) {
    final flow = widget.split ? null : _rightPaneRoot;
    return ValueListenableBuilder<bool>(
      valueListenable:
          flow?.navigator?.userGestureInProgressNotifier ??
          const AlwaysStoppedAnimation(false),
      child: child,
      builder: (context, gesture, child) => CupertinoPageTransition(
        primaryRouteAnimation: kAlwaysCompleteAnimation,
        secondaryRouteAnimation: flow?.animation ?? kAlwaysDismissedAnimation,
        linearTransition: gesture,
        child: child!,
      ),
    );
  }
}

class _RightPaneObserver extends NavigatorObserver {
  _RightPaneObserver(this.onPageChanged);

  final ValueChanged<PageRoute<dynamic>?> onPageChanged;
  PageRoute<dynamic>? _flowRoot;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    if (topRoute is! PageRoute) {
      return;
    }

    final previousRoot = _flowRoot;
    _flowRoot = RightPaneNavigator.pages.firstOrNull;
    if (_flowRoot != null) {
      onPageChanged(_flowRoot);
    } else if (previousRoot != null) {
      // Keep a back transition visible until its outgoing page stops painting.
      previousRoot.completed.then((_) {
        if (_flowRoot == null) {
          onPageChanged(null);
        }
      });
    }
  }
}

class _RightPaneTransition extends CustomTransition {
  @override
  Widget buildTransition(
    BuildContext context,
    Curve? curve,
    Alignment? alignment,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (ResizableSplitView.isSplitOf(context)) {
      return FadeTransition(
        opacity: animation.drive(CurveTween(curve: curve ?? Curves.linear)),
        child: child,
      );
    }
    return ValueListenableBuilder<bool>(
      valueListenable: Navigator.of(context).userGestureInProgressNotifier,
      child: child,
      builder: (context, gesture, child) => CupertinoPageTransition(
        primaryRouteAnimation: animation,
        secondaryRouteAnimation: secondaryAnimation,
        linearTransition: gesture,
        child: child!,
      ),
    );
  }
}
