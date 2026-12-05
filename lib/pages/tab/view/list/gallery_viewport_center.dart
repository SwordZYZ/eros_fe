import 'package:flutter/widgets.dart';

/// Retains the vertical midpoint of a gallery list when the app window resizes.
class GalleryViewportCenter extends StatefulWidget {
  const GalleryViewportCenter({super.key, required this.child});

  final Widget child;

  @override
  State<GalleryViewportCenter> createState() => _GalleryViewportCenterState();
}

class _GalleryViewportCenterState extends State<GalleryViewportCenter> {
  double? _windowHeight;
  double? _viewportExtent;

  bool _onMetrics(ScrollMetricsNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final metrics = notification.metrics;
    final windowHeight = MediaQuery.sizeOf(context).height;
    final oldHeight = _windowHeight;
    final oldExtent = _viewportExtent;
    _windowHeight = windowHeight;
    _viewportExtent = metrics.viewportDimension;

    // Header, keyboard and content changes can also emit scroll metrics.
    if (oldHeight == null ||
        oldHeight == windowHeight ||
        oldExtent == null ||
        oldExtent <= 0 ||
        metrics.viewportDimension <= 0 ||
        oldExtent == metrics.viewportDimension ||
        metrics.outOfRange) {
      return false;
    }

    final position = Scrollable.maybeOf(notification.context)?.position;
    if (position == null || position.isScrollingNotifier.value) {
      return false;
    }
    final centered =
        (position.pixels + (oldExtent - metrics.viewportDimension) / 2).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
    if (centered != position.pixels) {
      position.jumpTo(centered);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _onMetrics,
      child: widget.child,
    );
  }
}
