import 'dart:math' as math;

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
  });

  final Widget title;
  final bool enabled;
  final Widget? leading;
  final Widget? trailing;
  final EdgeInsetsDirectional? padding;
  final String? previousPageTitle;
  final bool useNavigationBackLabel;
  final bool transitionBetweenRoutes;

  @override
  Size get preferredSize => const CupertinoNavigationBar().preferredSize;

  @override
  bool shouldFullyObstruct(BuildContext context) =>
      const CupertinoNavigationBar().shouldFullyObstruct(context);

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
      );
      return useNavigationBackLabel ? bar.withWindowAwareBackButton() : bar;
    }

    final route = ModalRoute.of(context);
    Widget? startAction = leading;
    var startPadding = leading == null ? 0.0 : padding?.start ?? 16.0;
    if (startAction == null && route != null && route.canPop) {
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
            ? NavigationBackLabel.of(context) ?? previousPageTitle
            : previousPageTitle;
        startAction =
            NavigationBackLabel.longTitleButton(
              useNavigationBackLabel ? label : null,
            ) ??
            CupertinoNavigationBarBackButton(
              previousPageTitle: label,
              // The Cupertino Hero also builds this button in the overlay.
              onPressed: navigator.maybePop,
            );
      }
    }

    final direction = Directionality.of(context);
    final insets = WindowControlInsets.of(context);
    final safeArea = MediaQuery.paddingOf(context);
    final startInset = direction == TextDirection.ltr
        ? insets.left
        : insets.right;
    final endInset = direction == TextDirection.ltr
        ? insets.right
        : insets.left;

    return CupertinoNavigationBar(
      automaticallyImplyMiddle: false,
      transitionBetweenRoutes: transitionBetweenRoutes,
      padding: EdgeInsetsDirectional.only(
        top: padding?.top ?? 0,
        bottom: padding?.bottom ?? 0,
      ),
      // Keep the native bar background, height and Hero. A single full-width
      // slot gives the title and actions the same geometry in its Hero flight.
      leading: CustomMultiChildLayout(
        delegate: _ToolbarLayout(
          direction,
          (safeArea.right - safeArea.left) / 2,
        ),
        children: [
          LayoutId(
            id: _Slot.start,
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                start: startInset + startPadding,
              ),
              child: startAction ?? const SizedBox.shrink(),
            ),
          ),
          LayoutId(
            id: _Slot.title,
            child: Semantics(
              header: true,
              child: DefaultTextStyle(
                style: CupertinoTheme.of(context).textTheme.navTitleTextStyle,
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
                end: endInset + (trailing == null ? 0 : padding?.end ?? 16),
              ),
              child: trailing ?? const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}

enum _Slot { start, title, end }

class _ToolbarLayout extends MultiChildLayoutDelegate {
  _ToolbarLayout(this.direction, this.centerOffset);

  final TextDirection direction;
  final double centerOffset;

  @override
  void performLayout(Size size) {
    const gap = 6.0;
    final start = layoutChild(_Slot.start, BoxConstraints.loose(size));
    final end = layoutChild(
      _Slot.end,
      BoxConstraints(
        maxWidth: size.width - start.width,
        maxHeight: size.height,
      ),
    );
    final ltr = direction == TextDirection.ltr;
    final center = size.width / 2 + centerOffset;
    final left = ltr ? start.width : end.width;
    final right = size.width - (ltr ? end.width : start.width);
    final halfTitleWidth = math.max(
      0.0,
      math.min(center - left, right - center) - gap,
    );
    final title = layoutChild(
      _Slot.title,
      BoxConstraints(maxWidth: 2 * halfTitleWidth, maxHeight: size.height),
    );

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
      centerOffset != oldDelegate.centerOffset;
}
