import 'package:eros_fe/route/navigation_region.dart';
import 'package:eros_fe/widget/cupertino/window_control_insets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';

class ResizableSplitView extends StatefulWidget {
  const ResizableSplitView({
    super.key,
    required this.proportion,
    required this.onProportionChanged,
    required this.left,
    required this.right,
    this.split = true,
    this.showRight = false,
  });

  static const minimumIPadLeftWidth = 345.0;
  static const _minimumPaneWidth = 320.0;
  static const _dividerWidth = 0.6;
  static const minimumIPadWidth =
      minimumIPadLeftWidth + _minimumPaneWidth + _dividerWidth;

  static const handleKey = ValueKey('split-view-handle');

  static bool isSplitOf(BuildContext context, {bool fallback = true}) =>
      context.dependOnInheritedWidgetOfExactType<_SplitMode>()?.split ??
      fallback;

  static bool isDividerDraggedOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SplitMode>()?.dragging ??
      false;

  final double proportion;
  final ValueChanged<double> onProportionChanged;
  final Widget left;
  final Widget right;
  final bool split;
  final bool showRight;

  @override
  State<ResizableSplitView> createState() => _ResizableSplitViewState();
}

class _ResizableSplitViewState extends State<ResizableSplitView> {
  bool _pressed = false;
  double _dragProportion = 0;

  void _setPressed(bool pressed) => setState(() => _pressed = pressed);

  @override
  Widget build(BuildContext context) {
    final isIPad = NavigationRegionScope.maybeOf(context)?.isIPad ?? false;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const dividerWidth = ResizableSplitView._dividerWidth;
        final minimumLeft = isIPad
            ? ResizableSplitView.minimumIPadLeftWidth
            : ResizableSplitView._minimumPaneWidth;
        final travel =
            width -
            minimumLeft -
            ResizableSplitView._minimumPaneWidth -
            dividerWidth;
        final proportion = widget.proportion.isNaN
            ? 0.0
            : widget.proportion.clamp(0.0, 1.0);
        final splitLeftWidth = travel >= 0
            ? minimumLeft + travel * proportion
            : (width - dividerWidth) / 2;
        final compactEditor = !widget.split && widget.showRight;
        final leftWidth = widget.split ? splitLeftWidth : width;
        final rightOffset = widget.split ? splitLeftWidth + dividerWidth : 0.0;
        final rightVisible = widget.split || widget.showRight;

        return _SplitMode(
          split: widget.split,
          dragging: widget.split && _pressed,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: leftWidth,
                child: WindowControlInsetsRegion(
                  leftOffset: 0,
                  rightOffset: width - leftWidth,
                  child: ExcludeSemantics(
                    excluding: compactEditor,
                    child: ExcludeFocus(
                      excluding: compactEditor,
                      child: IgnorePointer(
                        ignoring: compactEditor,
                        child: ClipRect(
                          child: NavigationRegionScope(
                            region: widget.split
                                ? NavigationRegion.left
                                : NavigationRegion.single,
                            isIPad: isIPad,
                            child: widget.left,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: rightOffset,
                right: 0,
                top: 0,
                bottom: 0,
                child: WindowControlInsetsRegion(
                  leftOffset: rightOffset,
                  rightOffset: 0,
                  child: Offstage(
                    offstage: !rightVisible,
                    child: TickerMode(
                      enabled: rightVisible,
                      child: ExcludeFocus(
                        excluding: !rightVisible,
                        child: ClipRect(
                          child: NavigationRegionScope(
                            region: widget.split
                                ? NavigationRegion.right
                                : NavigationRegion.single,
                            isIPad: isIPad,
                            child: widget.right,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.split)
                Positioned(
                  left: leftWidth,
                  top: 0,
                  bottom: 0,
                  width: dividerWidth,
                  child: ColoredBox(
                    color: CupertinoDynamicColor.resolve(
                      CupertinoColors.systemGrey4,
                      context,
                    ),
                  ),
                ),
              if (widget.split)
                Positioned(
                  left: leftWidth,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: GestureDetector(
                      key: ResizableSplitView.handleKey,
                      behavior: HitTestBehavior.opaque,
                      dragStartBehavior: DragStartBehavior.down,
                      onHorizontalDragDown: (_) => _setPressed(true),
                      onHorizontalDragStart: (_) =>
                          _dragProportion = proportion,
                      onHorizontalDragEnd: (_) => _setPressed(false),
                      onHorizontalDragCancel: () => _setPressed(false),
                      onHorizontalDragUpdate: (details) {
                        if (travel <= 0) {
                          return;
                        }
                        // Several pointer updates can arrive before the next layout.
                        _dragProportion =
                            (_dragProportion + details.delta.dx / travel).clamp(
                              0.0,
                              1.0,
                            );
                        widget.onProportionChanged(_dragProportion);
                      },
                      child: AnimatedContainer(
                        decoration: BoxDecoration(
                          color: CupertinoDynamicColor.resolve(
                            CupertinoColors.systemGrey,
                            context,
                          ).withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(
                            _pressed ? 5 : 1.5,
                          ),
                        ),
                        margin: EdgeInsets.only(
                          left: _pressed ? 5 : 2,
                          right: _pressed ? 5 : 20,
                        ),
                        height: _pressed ? 80 : 55,
                        width: _pressed ? 10 : 3,
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.ease,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _SplitMode extends InheritedWidget {
  const _SplitMode({
    required this.split,
    required this.dragging,
    required super.child,
  });

  final bool split;
  final bool dragging;

  @override
  bool updateShouldNotify(_SplitMode oldWidget) =>
      oldWidget.split != split || oldWidget.dragging != dragging;
}
