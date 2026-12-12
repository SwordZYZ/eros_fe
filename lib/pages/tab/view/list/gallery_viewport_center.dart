import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:waterfall_flow/waterfall_flow.dart'
    show RenderSliverWaterfallFlow, SliverWaterfallFlowParentData;

/// Retains the visible gallery and its position when the pane resizes.
class GalleryViewportCenter extends StatefulWidget {
  const GalleryViewportCenter({
    super.key,
    required this.child,
    this.isDividerDragging = false,
  });

  final Widget child;
  final bool isDividerDragging;

  @override
  State<GalleryViewportCenter> createState() => _GalleryViewportCenterState();
}

typedef _Anchor = ({
  String gid,
  int index,
  double cardFraction,
  double paneFraction,
});
typedef _Card = ({String gid, int index, Rect rect});

class _GalleryViewportCenterState extends State<GalleryViewportCenter> {
  final _cards = <_RenderGalleryCard>{};
  ScrollPosition? _position;
  Size? _size;
  _Anchor? _stable;
  _Anchor? _anchor;
  Timer? _finishResize;
  bool _scheduled = false;
  int _attempts = 0;
  double? _lower;
  double? _upper;
  int _layoutCorrections = 0;
  bool _alignedInLayout = false;

  List<_Card> _measureCards(RenderBox pane) => [
    for (final card in _cards)
      if (card.attached && card.hasSize && card.size.height > 0)
        (
          gid: card.gid,
          index: card.index,
          rect: MatrixUtils.transformRect(
            card.getTransformTo(pane),
            Offset.zero & card.size,
          ),
        ),
  ];

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _update();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _update() {
    if (widget.isDividerDragging) return;
    // Once layout aligned the anchor, skip measuring every cached card.
    // After resizing ends the anchor is cleared and we sample again.
    final anchor = _anchor;
    if (anchor != null && _alignedInLayout) return;
    final pane = context.findRenderObject();
    final position = _position;
    if (pane is! RenderBox ||
        !pane.hasSize ||
        position == null ||
        !position.hasContentDimensions) {
      return;
    }
    final cards = _measureCards(
      pane,
    ).where((card) => card.rect.isFinite).toList();
    final visible = cards.where(
      (card) => card.rect.overlaps(Offset.zero & pane.size),
    );
    if (anchor == null) {
      final center = pane.size.center(Offset.zero);
      _Card? closest;
      double best = double.infinity;
      for (final card in visible) {
        final rect = card.rect;
        final dx = center.dx - center.dx.clamp(rect.left, rect.right);
        final dy = center.dy - center.dy.clamp(rect.top, rect.bottom);
        final distance = dx * dx + dy * dy;
        if (distance < best ||
            (distance == best && card.index < closest!.index)) {
          closest = card;
          best = distance;
        }
      }
      if (closest != null) {
        final rect = closest.rect;
        final y = center.dy.clamp(
          math.max(0.0, rect.top),
          math.min(pane.size.height, rect.bottom),
        );
        _stable = (
          gid: closest.gid,
          index: closest.index,
          cardFraction: (y - rect.top) / rect.height,
          paneFraction: y / pane.size.height,
        );
      } else {
        _stable = null;
      }
      return;
    }
    if (_attempts++ >= 14 || position.isScrollingNotifier.value) return;

    for (final card in cards) {
      if (card.gid != anchor.gid) continue;
      final point = card.rect.top + card.rect.height * anchor.cardFraction;
      _jump(
        position,
        position.pixels + point - pane.size.height * anchor.paneFraction,
      );
      return;
    }

    // After a column change, an old scroll offset may not build the target
    // card. Narrow the search using the indices this viewport actually paints.
    final onScreen = visible.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    if (onScreen.isEmpty) return;
    final first = onScreen.first.index;
    final last = onScreen.last.index;
    if (anchor.index > last) {
      _lower = position.pixels;
    } else if (anchor.index < first) {
      _upper = position.pixels;
    } else {
      return;
    }
    final step =
        pane.size.height *
        math.max(
          1,
          (anchor.index - (first + last) / 2).abs() /
              math.max(1, last - first + 1),
        );
    final guess = _lower != null && _upper != null
        ? (_lower! + _upper!) / 2
        : position.pixels + (anchor.index > last ? step : -step);
    _jump(position, guess);
  }

  double? _layoutCorrection(
    RenderSliverWaterfallFlow sliver,
    int itemCount,
    String? Function(int) galleryIdAt,
  ) {
    final anchor = _anchor;
    final position = _position;
    _alignedInLayout = false;
    if (anchor == null ||
        position == null ||
        !position.hasContentDimensions ||
        position.isScrollingNotifier.value ||
        position.outOfRange ||
        _layoutCorrections >= 4 ||
        anchor.index >= itemCount ||
        galleryIdAt(anchor.index) != anchor.gid) {
      return null;
    }

    final first = sliver.firstChild;
    final last = sliver.lastChild;
    if (first == null || last == null) return null;
    final firstIndex = sliver.indexOf(first);
    final lastIndex = sliver.indexOf(last);
    final constraints = sliver.constraints;
    final extent = constraints.viewportMainAxisExtent;
    final before = constraints.precedingScrollExtent;
    final pixels = position.pixels;
    double target;

    if (anchor.index >= firstIndex && anchor.index <= lastIndex) {
      var child = first;
      while (sliver.indexOf(child) < anchor.index) {
        final next = sliver.childAfter(child);
        if (next == null) return null;
        child = next;
      }
      final layout = child.parentData! as SliverWaterfallFlowParentData;
      final start = layout.layoutOffset;
      if (start == null) return null;
      target =
          before +
          start +
          (layout.trailingLayoutOffset - start) * anchor.cardFraction -
          extent * anchor.paneFraction;
    } else {
      // The new columns may have pushed the target outside the layout cache.
      // Search within this frame so intermediate scroll positions aren't painted.
      final forward = anchor.index > lastIndex;
      if (forward) {
        _lower = pixels;
      } else {
        _upper = pixels;
      }
      final distance = (anchor.index - (firstIndex + lastIndex) / 2).abs();
      final step =
          extent * math.max(0.5, distance / (lastIndex - firstIndex + 1));
      target = _lower != null && _upper != null
          ? (_lower! + _upper!) / 2
          : pixels + (forward ? step : -step);
    }

    target = math.max(position.minScrollExtent, target);
    if (lastIndex == itemCount - 1) {
      final end = before + sliver.geometry!.scrollExtent - extent;
      target = math.min(target, math.max(position.minScrollExtent, end));
    }
    final correction = target - pixels;
    if (!correction.isFinite) return null;
    if (correction.abs() < 0.5) {
      _alignedInLayout = anchor.index >= firstIndex && anchor.index <= lastIndex;
      return null;
    }
    _layoutCorrections++;
    return correction;
  }

  void _jump(ScrollPosition position, double pixels) {
    final target = pixels.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < 0.5) return;
    position.jumpTo(target);
    _schedule();
  }

  void _cancelResize() {
    _finishResize?.cancel();
    _anchor = null;
  }

  void _resize(Size size) {
    final previous = _size;
    if (previous == size) return;
    _size = size;
    _schedule();
    if (previous == null ||
        size.isEmpty ||
        previous.isEmpty ||
        _position?.isScrollingNotifier.value != false) {
      return;
    }
    _anchor ??= _stable;
    _attempts = 0;
    _layoutCorrections = 0;
    _alignedInLayout = false;
    _lower = _upper = null;
    _scheduleFinish();
  }

  void _scheduleFinish() {
    _finishResize?.cancel();
    if (widget.isDividerDragging) return;
    _finishResize = Timer(const Duration(milliseconds: 240), () {
      _cancelResize();
      _schedule();
    });
  }

  @override
  void didUpdateWidget(GalleryViewportCenter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isDividerDragging == oldWidget.isDividerDragging) return;
    if (widget.isDividerDragging) {
      _anchor ??= _stable;
    }
    _attempts = 0;
    _layoutCorrections = 0;
    _alignedInLayout = false;
    _lower = _upper = null;
    _scheduleFinish();
    _schedule();
  }

  double? _oldHeight;
  double? _oldExtent;

  bool _onMetrics(ScrollMetricsNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final metrics = notification.metrics;
    final height = MediaQuery.sizeOf(context).height;
    final oldHeight = _oldHeight;
    final oldExtent = _oldExtent;
    _oldHeight = height;
    _oldExtent = metrics.viewportDimension;
    final position = _position = Scrollable.maybeOf(
      notification.context,
    )?.position;
    _schedule();

    // The midpoint is also useful before any gallery cards have been loaded.
    if (!widget.isDividerDragging &&
        _anchor == null &&
        _stable == null &&
        _cards.isEmpty &&
        oldHeight != null &&
        oldHeight != height &&
        oldExtent != null &&
        oldExtent > 0 &&
        metrics.viewportDimension > 0 &&
        !metrics.outOfRange &&
        position != null &&
        !position.isScrollingNotifier.value) {
      _jump(
        position,
        position.pixels + (oldExtent - metrics.viewportDimension) / 2,
      );
    }
    return false;
  }

  @override
  void dispose() {
    _finishResize?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _resize(constraints.biggest);
        return _GalleryViewportScope(
          owner: this,
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification.depth != 0 ||
                  notification.metrics.axis != Axis.vertical) {
                return false;
              }
              if (notification is ScrollStartNotification &&
                      notification.dragDetails != null ||
                  notification is ScrollUpdateNotification &&
                      notification.dragDetails != null ||
                  notification is UserScrollNotification &&
                      notification.direction != ScrollDirection.idle) {
                _cancelResize();
              }
              _schedule();
              return false;
            },
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: _onMetrics,
              child: widget.child,
            ),
          ),
        );
      },
    );
  }
}

class _GalleryViewportScope extends InheritedWidget {
  const _GalleryViewportScope({required this.owner, required super.child});

  final _GalleryViewportCenterState owner;

  @override
  bool updateShouldNotify(_GalleryViewportScope oldWidget) =>
      owner != oldWidget.owner;
}

/// Applies vertical anchor corrections during masonry layout, before paint.
class GalleryViewportMasonry extends SingleChildRenderObjectWidget {
  const GalleryViewportMasonry({
    super.key,
    required this.itemCount,
    required this.galleryIdAt,
    required Widget sliver,
  }) : super(child: sliver);

  final int itemCount;
  final String? Function(int) galleryIdAt;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGalleryViewportMasonry(
        context.getInheritedWidgetOfExactType<_GalleryViewportScope>()?.owner,
        itemCount,
        galleryIdAt,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderGalleryViewportMasonry renderObject,
  ) {
    renderObject
      ..itemCount = itemCount
      ..galleryIdAt = galleryIdAt;
  }
}

class _RenderGalleryViewportMasonry extends RenderProxySliver {
  _RenderGalleryViewportMasonry(
    this.viewport,
    this.itemCount,
    this.galleryIdAt,
  );

  final _GalleryViewportCenterState? viewport;
  int itemCount;
  String? Function(int) galleryIdAt;

  @override
  void performLayout() {
    super.performLayout();
    final sliver = child;
    if (sliver is! RenderSliverWaterfallFlow ||
        geometry?.scrollOffsetCorrection != null) {
      return;
    }
    final correction = viewport?._layoutCorrection(
      sliver,
      itemCount,
      galleryIdAt,
    );
    if (correction != null) {
      geometry = SliverGeometry(scrollOffsetCorrection: correction);
    }
  }
}

class GalleryViewportCard extends SingleChildRenderObjectWidget {
  const GalleryViewportCard({
    super.key,
    required this.gid,
    required this.index,
    required super.child,
  });

  final String gid;
  final int index;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGalleryCard(
    context.getInheritedWidgetOfExactType<_GalleryViewportScope>()?.owner,
    gid,
    index,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderGalleryCard renderObject,
  ) {
    renderObject
      ..gid = gid
      ..index = index;
  }
}

class _RenderGalleryCard extends RenderProxyBox {
  _RenderGalleryCard(this.viewport, this.gid, this.index);

  final _GalleryViewportCenterState? viewport;
  String gid;
  int index;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    viewport?._cards.add(this);
  }

  @override
  void detach() {
    viewport?._cards.remove(this);
    super.detach();
  }

  @override
  void performLayout() {
    final oldSize = hasSize ? size : null;
    super.performLayout();
    if (oldSize != size) viewport?._schedule();
  }
}
