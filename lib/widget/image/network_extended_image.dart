import 'package:cached_network_image/cached_network_image.dart';
import 'package:eros_fe/common/controller/image_block_controller.dart';
import 'package:eros_fe/index.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

class NetworkExtendedImage extends StatefulWidget {
  const NetworkExtendedImage({
    super.key,
    required this.url,
    this.height,
    this.width,
    this.fit,
    this.retries = 3,
    this.placeholder,
    this.errorWidget,
    this.progressIndicatorBuilder,
    this.httpHeaders,
    this.cancelToken,
    this.heroTag,
    this.onLoadCompleted,
    this.checkPHashHide = false,
    this.checkQRCodeHide = false,
    this.sourceRect,
  });
  final String url;
  final double? height;
  final double? width;
  final BoxFit? fit;
  final int retries;
  final Map<String, String>? httpHeaders;

  final PlaceholderWidgetBuilder? placeholder;
  final LoadingErrorWidgetBuilder? errorWidget;
  final ProgressIndicatorBuilder? progressIndicatorBuilder;
  final CancellationToken? cancelToken;
  final Object? heroTag;
  final VoidCallback? onLoadCompleted;
  final bool checkPHashHide;
  final bool checkQRCodeHide;

  final Rect? sourceRect;

  @override
  State<NetworkExtendedImage> createState() => _NetworkExtendedImageState();
}

class _NetworkExtendedImageState extends State<NetworkExtendedImage>
    with SingleTickerProviderStateMixin {
  Map<String, String> _httpHeaders = {};
  late AnimationController animationController;
  ImageBlockController imageHideController = Get.find();

  @override
  void initState() {
    super.initState();
    _httpHeaders = {
      'Cookie': Global.profile.user.cookie,
      'host': Uri.parse(widget.url).host,
      'User-Agent': EHConst.CHROME_USER_AGENT,
      'Accept-Encoding': 'gzip, deflate, br'
    };

    if (widget.httpHeaders != null) {
      _httpHeaders.addAll(widget.httpHeaders!);
    }

    animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 0),
    );
  }

  @override
  void dispose() {
    animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExtendedImage.network(
      widget.url.handleUrl,
      width: widget.width,
      height: widget.height,
      headers: _httpHeaders,
      retries: widget.retries,
      timeLimit: const Duration(seconds: 6),
      timeRetry: const Duration(milliseconds: 300),
      cancelToken: widget.cancelToken,
      fit: widget.fit,
      enableLoadState: false,
      loadStateChanged: (ExtendedImageState state) {
        switch (state.extendedImageLoadState) {
          case LoadState.loading:
            return widget.placeholder?.call(context, widget.url.handleUrl) ??
                Container(
                  alignment: Alignment.center,
                  child: const CupertinoActivityIndicator(),
                );
          case LoadState.completed:
            animationController.forward();
            widget.onLoadCompleted?.call();

            Widget _image;
            if (widget.heroTag != null) {
              return Hero(tag: widget.heroTag!, child: state.completedWidget);
            } else {
              _image = FadeTransition(
                opacity: animationController,
                child: state.completedWidget,
              );
            }

            // return _image;

            logger.t(
                'widget.checkPHashHide   widget.checkQRCodeHide ${widget.checkPHashHide}  ${widget.checkQRCodeHide}');
            if (widget.checkPHashHide || widget.checkQRCodeHide) {
              Future<bool> checkFuture() async {
                if (!widget.checkQRCodeHide) {
                  return await imageHideController
                      .checkPHashHide(widget.url.handleUrl);
                } else if (!widget.checkPHashHide) {
                  return await imageHideController
                      .checkQRCodeHide(widget.url.handleUrl);
                }
                return await imageHideController
                        .checkPHashHide(widget.url.handleUrl) ||
                    await imageHideController
                        .checkQRCodeHide(widget.url.handleUrl);
              }

              return FutureBuilder<bool>(
                  future: checkFuture(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.done) {
                      final showCustomWidget = snapshot.data ?? false;
                      return showCustomWidget
                          ? const Center(
                              child: FaIcon(FontAwesomeIcons.rectangleAd))
                          : _image;
                    } else if (snapshot.connectionState ==
                        ConnectionState.waiting) {
                      return widget.placeholder
                              ?.call(context, widget.url.handleUrl) ??
                          Container(
                            alignment: Alignment.center,
                            child: const CupertinoActivityIndicator(),
                          );
                      // return _image;
                    }
                    return _image;
                  });
            }

            return _image;

          case LoadState.failed:
            return Container(
              alignment: Alignment.center,
              child: const Icon(
                Icons.error,
                color: Colors.red,
              ),
            );
          default:
            return null;
        }
      },
    );
  }
}

class ExtendedImageRect extends StatefulWidget {
  const ExtendedImageRect({
    super.key,
    required this.url,
    this.sourceRect,
    this.height,
    this.width,
    this.fit,
    this.onLoadComplete,
    this.httpHeaders,
  });
  final String url;
  final Rect? sourceRect;
  final double? height;
  final double? width;
  final BoxFit? fit;
  final VoidCallback? onLoadComplete;
  final Map<String, String>? httpHeaders;

  @override
  State<ExtendedImageRect> createState() => _ExtendedImageRectState();
}

class _RectImage extends StatefulWidget {
  const _RectImage({required this.provider, required this.sourceRect});

  final ImageProvider provider;
  final Rect? sourceRect;

  @override
  State<_RectImage> createState() => _RectImageState();
}

class _RectImageState extends State<_RectImage> {
  ImageStream? _stream;
  ImageInfo? _info;
  bool _failed = false;
  late final _listener = ImageStreamListener(
    (info, synchronous) {
      final previous = _info;
      if (synchronous) {
        _info = info;
        _failed = false;
      } else {
        setState(() {
          _info = info;
          _failed = false;
        });
      }
      previous?.dispose();
    },
    onError: (error, stack) => setState(() => _failed = true),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(_RectImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.provider != oldWidget.provider) _resolve();
  }

  void _resolve() {
    final next = widget.provider.resolve(createLocalImageConfiguration(context));
    if (_stream != null && _stream!.key == next.key) return;
    _stream?.removeListener(_listener);
    _info?.dispose();
    _info = null;
    _failed = false;
    _stream = next;
    next.addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _info?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final rect = widget.sourceRect;
    if (info != null) {
      return ExtendedRawImage(
        image: info.image,
        width: rect?.width,
        height: rect?.height,
        fit: BoxFit.fill,
        sourceRect: rect,
      );
    }
    return Center(
      child: _failed
          ? const Icon(Icons.error)
          : const CupertinoActivityIndicator(),
    );
  }
}

class _ExtendedImageRectState extends State<ExtendedImageRect> {
  Map<String, String> _httpHeaders = {};
  int _retry = 0;

  @override
  void initState() {
    super.initState();
    _httpHeaders = {
      'Cookie': Global.profile.user.cookie,
      'host': Uri.parse(widget.url).host,
      'User-Agent': EHConst.CHROME_USER_AGENT,
      'Accept-Encoding': 'gzip, deflate, br'
    };
    if (widget.httpHeaders != null) {
      _httpHeaders.addAll(widget.httpHeaders!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
        key: ValueKey((widget.url, _retry)),
        cacheManager: imageCacheManager(ser: null),
        imageBuilder: (context, imageProvider) => _RectImage(
          provider: imageProvider,
          sourceRect: widget.sourceRect,
        ),
        httpHeaders: _httpHeaders,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        imageUrl: widget.url.handleUrl,
        placeholder: (BuildContext context, String url) {
          return Center(
            child: Container(
              alignment: Alignment.center,
              color: CupertinoDynamicColor.resolve(
                  CupertinoColors.systemGrey5.withOpacity(0.2), context),
              child: const CupertinoActivityIndicator(),
            ),
          );
        },
        errorWidget: (
          BuildContext context,
          String url,
          dynamic error,
        ) {
          logger.e('error: ${error.runtimeType}, $error');
          return GestureDetector(
            behavior: HitTestBehavior.deferToChild,
            onTap: () => setState(() => _retry++),
            child: Container(
              alignment: Alignment.center,
              child: const Icon(
                Icons.error,
                color: Colors.red,
              ),
            ),
          );
        });
  }
}
