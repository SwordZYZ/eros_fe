import 'dart:math' as math;

import 'package:eros_fe/route/back_destination_title.dart';
import 'package:eros_fe/route/navigation_region.dart';
import 'package:flutter/cupertino.dart';

import 'window_control_insets.dart';

/// Keeps a plain Cupertino toolbar's title centered while its edge actions
/// clear the window controls.
class WindowAwareToolbar extends StatelessWidget
    implements ObstructingPreferredSizeWidget {
  const WindowAwareToolbar({
    super.key,
    required this.title,
    required this.enabled,
    this.leading,
    this.trailing,
    this.padding,
    this.previousPageTitle,
    this.useNavigationBackLabel = false,
    this.transitionBetweenRoutes = true,
    this.backDestination,
    this.appearance = const CupertinoNavigationBar(),
  });

  static bool isEnabled(BuildContext context) =>
      NavigationRegionScope.maybeOf(context)?.isIPad ?? false;

  final Widget title;
  final bool enabled;
  final Widget? leading;
  final Widget? trailing;
  final EdgeInsetsDirectional? padding;
  final String? previousPageTitle;
  final bool useNavigationBackLabel;
  final bool transitionBetweenRoutes;
  final String? backDestination;
  final CupertinoNavigationBar appearance;

  @override
  Size get preferredSize => appearance.preferredSize;

  @override
  bool shouldFullyObstruct(BuildContext context) =>
      appearance.shouldFullyObstruct(context);

  @override
  Widget build(BuildContext context) {
    if (!enabled) {
      final bar = CupertinoNavigationBar(
        middle: title,
        leading: leading,
        trailing: trailing,
        padding: padding,
        previousPageTitle: previousPageTitle,
        transitionBetweenRoutes: transitionBetweenRoutes,
        border: appearance.border,
        backgroundColor: appearance.backgroundColor,
        brightness: appearance.brightness,
        automaticBackgroundVisibility: appearance.automaticBackgroundVisibility,
        enableBackgroundFilterBlur: appearance.enableBackgroundFilterBlur,
        heroTag: appearance.heroTag,
        bottom: appearance.bottom,
      );
      return useNavigationBackLabel
          ? bar.withWindowAwareBackButton(backDestination: backDestination)
          : bar;
    }

    return CupertinoNavigationBar(
      automaticallyImplyMiddle: false,
      transitionBetweenRoutes: transitionBetweenRoutes,
      border: appearance.border,
      backgroundColor: appearance.backgroundColor,
      brightness: appearance.brightness,
      automaticBackgroundVisibility: appearance.automaticBackgroundVisibility,
      enableBackgroundFilterBlur: appearance.enableBackgroundFilterBlur,
      heroTag: appearance.heroTag,
      bottom: appearance.bottom,
      padding: EdgeInsetsDirectional.only(
        top: padding?.top ?? 0,
        bottom: padding?.bottom ?? 0,
      ),
      // Keep the native bar background, height and Hero. A single full-width
      // slot gives the title and actions the same geometry in its Hero flight.
      leading: WindowAwareToolbarContent(
        title: title,
        leading: leading,
        trailing: trailing,
        padding: padding,
        previousPageTitle: previousPageTitle,
        useNavigationBackLabel: useNavigationBackLabel,
        backDestination: backDestination,
        automaticallyImplyLeading: appearance.automaticallyImplyLeading,
      ),
    );
  }
}

/// The same centered action slots for static and pinned Cupertino toolbars.
class WindowAwareToolbarContent extends StatelessWidget {
  const WindowAwareToolbarContent({
    super.key,
    required this.title,
    this.leading,
    this.trailing,
    this.padding,
    this.previousPageTitle,
    this.useNavigationBackLabel = false,
    this.backDestination,
    this.automaticallyImplyLeading = true,
    this.horizontalInsets,
    this.titleStyle,
  });

  final Widget title;
  final Widget? leading;
  final Widget? trailing;
  final EdgeInsetsDirectional? padding;
  final String? previousPageTitle;
  final bool useNavigationBackLabel;
  final String? backDestination;
  final bool automaticallyImplyLeading;
  final EdgeInsets? horizontalInsets;
  final TextStyle? titleStyle;

  static const _backButtonWidth = 52.0;
  static const _titleGap = 6.0;

  static double minimumCenteredWidth({
    required double titleWidth,
    required double leadingWidth,
    required double trailingWidth,
  }) => titleWidth + 2 * (math.max(leadingWidth, trailingWidth) + _titleGap);

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    Widget? startAction = leading;
    var adaptiveBack = false;
    var startPadding = leading == null ? 0.0 : padding?.start ?? 16.0;
    if (startAction == null &&
        automaticallyImplyLeading &&
        route != null &&
        route.canPop) {
      final navigator = Navigator.of(context);
      if (route is PageRoute && route.fullscreenDialog) {
        startAction = CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: navigator.maybePop,
          child: Text(CupertinoLocalizations.of(context).cancelButtonLabel),
        );
        startPadding = padding?.start ?? 16.0;
      } else if (!CupertinoSheetRoute.hasParentSheet(context)) {
        final label = useNavigationBackLabel
            ? NavigationBackLabel.of(
                    context,
                    destination: backDestination,
                    checkWidth: false,
                  ) ??
                  previousPageTitle
            : previousPageTitle;
        adaptiveBack = label?.isNotEmpty ?? false;
        startAction = LayoutBuilder(
          builder: (context, constraints) {
            final visibleLabel =
                adaptiveBack &&
                    constraints.maxWidth <
                        NavigationBackLabel.widthOf(context, label!) +
                            _backButtonWidth
                ? ''
                : label;
            return NavigationBackLabel.longTitleButton(visibleLabel) ??
                CupertinoNavigationBarBackButton(
                  previousPageTitle: visibleLabel,
                  onPressed: navigator.maybePop,
                );
          },
        );
      }
    }

    final direction = Directionality.of(context);
    final insets =
        horizontalInsets ?? WindowControlInsets.toolbarPaddingOf(context);
    final safeArea = MediaQuery.paddingOf(context);
    final startInset = direction == TextDirection.ltr
        ? insets.left
        : insets.right;
    final endInset = direction == TextDirection.ltr
        ? insets.right
        : insets.left;

    return CustomMultiChildLayout(
      delegate: _ToolbarLayout(
        direction,
        horizontalInsets == null ? (safeArea.right - safeArea.left) / 2 : 0,
        adaptiveBack ? startInset + _backButtonWidth : null,
      ),
      children: [
        LayoutId(
          id: _Slot.start,
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              start: startInset + (horizontalInsets == null ? startPadding : 0),
            ),
            child: startAction ?? const SizedBox.shrink(),
          ),
        ),
        LayoutId(
          id: _Slot.title,
          child: Semantics(
            header: true,
            child: DefaultTextStyle(
              style:
                  titleStyle ??
                  CupertinoTheme.of(context).textTheme.navTitleTextStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              child: title,
            ),
          ),
        ),
        LayoutId(
          id: _Slot.end,
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              end:
                  endInset +
                  (horizontalInsets == null && trailing != null
                      ? padding?.end ?? 16
                      : 0),
            ),
            child: trailing ?? const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}

enum _Slot { start, title, end }

class _ToolbarLayout extends MultiChildLayoutDelegate {
  _ToolbarLayout(this.direction, this.centerOffset, this.minimumBackWidth);

  final TextDirection direction;
  final double centerOffset;
  final double? minimumBackWidth;

  @override
  void performLayout(Size size) {
    const gap = WindowAwareToolbarContent._titleGap;
    final ltr = direction == TextDirection.ltr;
    final center = size.width / 2 + centerOffset;
    final startHalfWidth = ltr ? center : size.width - center;
    final endHalfWidth = size.width - startHalfWidth;
    final minBack = minimumBackWidth;
    final fixedStart = minBack == null
        ? layoutChild(_Slot.start, BoxConstraints.loose(size))
        : null;
    final reservedStart = math.min(size.width, fixedStart?.width ?? minBack!);
    final end = layoutChild(
      _Slot.end,
      BoxConstraints(
        maxWidth: size.width - reservedStart,
        maxHeight: size.height,
      ),
    );
    final halfTitleWidth = math.max(
      0.0,
      math.min(startHalfWidth - reservedStart, endHalfWidth - end.width) - gap,
    );
    final title = layoutChild(
      _Slot.title,
      BoxConstraints(maxWidth: 2 * halfTitleWidth, maxHeight: size.height),
    );
    final start =
        fixedStart ??
        layoutChild(
          _Slot.start,
          BoxConstraints(
            maxWidth: math.min(
              size.width - end.width,
              math.max(reservedStart, startHalfWidth - title.width / 2 - gap),
            ),
            maxHeight: size.height,
          ),
        );
    final right = size.width - (ltr ? end.width : start.width);

    positionChild(
      _Slot.start,
      Offset(ltr ? 0 : right, (size.height - start.height) / 2),
    );
    positionChild(
      _Slot.end,
      Offset(ltr ? right : 0, (size.height - end.height) / 2),
    );
    positionChild(
      _Slot.title,
      Offset(center - title.width / 2, (size.height - title.height) / 2),
    );
  }

  @override
  bool shouldRelayout(_ToolbarLayout oldDelegate) =>
      direction != oldDelegate.direction ||
      centerOffset != oldDelegate.centerOffset ||
      minimumBackWidth != oldDelegate.minimumBackWidth;
}

class WindowAwareToolbarOverlay extends StatelessWidget {
  const WindowAwareToolbarOverlay({
    super.key,
    required this.horizontalMargin,
    required this.child,
  });

  final double horizontalMargin;
  final Widget child;

  static double topInsetOf(BuildContext context) => math.max(
    MediaQuery.viewPaddingOf(context).top,
    MediaQuery.systemGestureInsetsOf(context).top,
  );

  static EdgeInsets horizontalInsetsOf(BuildContext context, double margin) {
    final sides = WindowControlInsets.toolbarPaddingOf(
      context,
      safeArea: MediaQuery.viewPaddingOf(context),
      minimum: MediaQuery.systemGestureInsetsOf(context),
    );
    return EdgeInsets.only(
      left: sides.left + margin,
      right: sides.right + margin,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sides = horizontalInsetsOf(context, horizontalMargin);
    return Padding(
      padding: sides.copyWith(top: topInsetOf(context)),
      child: child,
    );
  }
}

extension WindowAwareNavigationBar on CupertinoNavigationBar {
  ObstructingPreferredSizeWidget withWindowAwareBackButton({
    String? backDestination,
  }) => _WindowAwareNavigationBar(this, backDestination);
}

class _WindowAwareNavigationBar extends StatelessWidget
    implements ObstructingPreferredSizeWidget {
  const _WindowAwareNavigationBar(this.bar, this.backDestination);

  final CupertinoNavigationBar bar;
  final String? backDestination;

  @override
  Size get preferredSize => bar.preferredSize;

  @override
  bool shouldFullyObstruct(BuildContext context) =>
      bar.shouldFullyObstruct(context);

  @override
  Widget build(BuildContext context) {
    final title = bar.middle;
    BackDestinationTitle.register(context, title is Text ? title.data : null);
    if (bar.leading != null || !bar.automaticallyImplyLeading) return bar;
    final route = ModalRoute.of(context);
    if (title != null &&
        WindowAwareToolbar.isEnabled(context) &&
        route != null &&
        route.canPop &&
        !(route is PageRoute && route.fullscreenDialog) &&
        !CupertinoSheetRoute.hasParentSheet(context)) {
      return WindowAwareToolbar(
        enabled: true,
        title: title,
        trailing: bar.trailing,
        padding: bar.padding,
        previousPageTitle: bar.previousPageTitle,
        backDestination: backDestination,
        useNavigationBackLabel: true,
        transitionBetweenRoutes: bar.transitionBetweenRoutes,
        appearance: bar,
      );
    }

    final label = NavigationBackLabel.of(context, destination: backDestination);
    final leading = NavigationBackLabel.longTitleButton(label);
    return WindowAwareNavigationPadding(
      child: label == null
          ? bar
          : CupertinoNavigationBar(
              previousPageTitle: leading == null ? label : '',
              leading: leading,
              automaticallyImplyMiddle: bar.automaticallyImplyMiddle,
              middle: bar.middle,
              trailing: bar.trailing,
              border: bar.border,
              backgroundColor: bar.backgroundColor,
              automaticBackgroundVisibility: bar.automaticBackgroundVisibility,
              enableBackgroundFilterBlur: bar.enableBackgroundFilterBlur,
              brightness: bar.brightness,
              padding: NavigationBackLabel.padding(bar.padding, leading),
              transitionBetweenRoutes: bar.transitionBetweenRoutes,
              heroTag: bar.heroTag,
              bottom: bar.bottom,
            ),
    );
  }
}
