import 'package:dio/dio.dart';
import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/download_controller.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/controller/history_controller.dart';
import 'package:eros_fe/common/controller/localfav_controller.dart';
import 'package:eros_fe/common/parser/eh_parser.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/route/right_pane_navigator.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/app_dio/http_transformer.dart' show cachedFavoriteResponse;
import 'package:eros_fe/network/app_dio/pdio.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/controller/fav_controller.dart';
import 'package:eros_fe/pages/gallery/gallery_repository.dart';
import 'package:eros_fe/pages/gallery/view/const.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';
import 'package:synchronized/synchronized.dart';

import 'all_thumbnails_controller.dart';
import 'gallery_fav_controller.dart';
import 'gallery_page_state.dart';
import 'taginfo_controller.dart';
import 'torrent_controller.dart';

const double kHeaderHeightOffset = kHeaderHeight + 52.0;

typedef ImageCallback = GalleryImage Function(GalleryImage image);

class GalleryPageController extends GetxController
    with StateMixin<GalleryProvider> {
  GalleryPageController({this.routeGid, this.routeScoped = false});

  final String? routeGid;
  final bool routeScoped;
  ({int page, bool Function()? canOpen})? _pendingJump;
  late final String galleryTag = routeGid ?? pageCtrlTag;

  late final GalleryPageState gState;

  // The route owns the primary scroll controller.
  ScrollController? _scrollController;
  ScrollController? get scrollController => _scrollController;

  set scrollController(ScrollController? controller) {
    if (identical(controller, _scrollController)) {
      return;
    }
    _scrollController?.removeListener(_onScroll);
    _scrollController = controller;
    _scrollController?.addListener(_onScroll);
  }

  // eh设置
  final EhSettingService _ehSettingService = Get.find();
  final HistoryController _historyController = Get.find();
  final GalleryCacheController _galleryCacheController = Get.find();
  DownloadController get _downloadController => Get.find();
  final CacheController _cacheController = Get.find();

  final imageLoadLock = Lock();

  @override
  void onInit() {
    super.onInit();

    logger.t('GalleryPageController $pageCtrlTag onInit');

    final tag = galleryTag;
    logger.d('>>>> get GalleryRepository tag $tag');
    final galleryRepository = Get.find<GalleryRepository>(tag: tag);
    final jumpPage = galleryRepository.jumpSer;
    if (jumpPage != null) {
      _pendingJump = (page: jumpPage, canOpen: null);
    }
    bool isStateFromCache = false;

    if (galleryRepository.url != null && galleryRepository.url!.isNotEmpty) {
      // url跳转
      // 解析gid等信息
      final RegExp urlRex =
          RegExp(r'(http?s://e[-x]hentai.org)?/g/(\d+)/(\w+)/?$');
      final RegExpMatch? urlRult =
          urlRex.firstMatch(galleryRepository.url ?? '');
      final String gid = urlRult?.group(2) ?? '';
      final String token = urlRult?.group(3) ?? '';

      if (!_loadDataFromCache(
        gid,
        galleryRepository,
        isStateFromCacheChange: (val) => isStateFromCache = val,
      )) {
        gState = GalleryPageState();
        gState.fromUrl = true;
        gState.galleryProvider = _galleryCacheController.resolveFavorite(
          GalleryProvider(url: galleryRepository.url, gid: gid, token: token),
        );
      }
    } else {
      if (!_loadDataFromCache(
        galleryRepository.item?.gid ?? '',
        galleryRepository,
        isStateFromCacheChange: (val) => isStateFromCache = val,
      )) {
        gState = GalleryPageState();
        gState.galleryProvider =
            _galleryCacheController.resolveFavorite(galleryRepository.item!);
      }
    }

    gState.hideNavigationBtn = true;

    if (!isStateFromCache) {
      logger.t('state new load');
      gState.galleryRepository = galleryRepository;
      _loadData();

      // 初始
      _galleryCacheController
          .listenGalleryCache(gState.galleryProvider?.gid ?? '')
          .listen((_galleryCache) =>
              gState.lastIndex = _galleryCache?.lastIndex ?? 0);
    } else {
      _showPendingJump();
    }
  }

  @override
  void onClose() {
    _pendingJump = null;
    scrollController = null;
    logger.t('onClose GalleryPageController $pageCtrlTag');
    super.onClose();
    // _galleryCacheController.addGalleryPageState(gState);
  }

  void _analytics(GalleryProvider? item) {}

  Future<void> _loadData({bool refresh = false, bool showError = true}) async {
    try {
      final GalleryProvider? _fetchItem = await _fetchData(refresh: refresh);
      logger.t('fetch end postTime ${_fetchItem?.postTime}');
      change(_fetchItem, status: RxStatus.success());
      _analytics(_fetchItem);
      time.showTime('change end');

      gState.enableRead = true;

      _showPendingJump();
    } catch (err, stack) {
      logger.e('$err\n$stack');
      String errMsg = err.toString();
      if (err is EhError) {
        errMsg = err.message;
      }
      if (showError) {
        change(null, status: RxStatus.error(errMsg));
      } else if (refresh && !isClosed) {
        showToast(L10n.current.gallery_refresh_failed);
      }
    }
  }

  /// 请求数据
  Future<GalleryProvider?> _fetchData({bool refresh = false}) async {
    try {
      final session = favoriteSession();
      final read = _galleryCacheController.beginFavoriteRead();
      gState.hideNavigationBtn = true;

      if (gState.galleryProvider != null &&
          (gState.galleryProvider?.filecount == null ||
              (gState.galleryProvider?.filecount?.isEmpty ?? true))) {
        final metadata = await fetchGalleryMetadata(
            gState.galleryProvider!,
            refresh: refresh);
        checkFavoriteSession(session);
        gState.galleryProvider = _galleryCacheController.preserveFavorite(
          metadata, gState.galleryProvider,
        );

        logger.t('fetch end postTime ${gState.galleryProvider?.postTime}');
      }

      // 检查画廊是否包含在本地收藏中
      final bool _localFav = _isInLocalFav(gState.galleryProvider?.gid ?? '0');
      gState.galleryProvider =
          gState.galleryProvider?.copyWith(localFav: _localFav.oN);

      final String? _oriColorRating = gState.galleryProvider?.colorRating;
      final String? _oriRatingCount = gState.galleryProvider?.ratingCount;
      final double? _oriRatingFallBack = gState.galleryProvider?.ratingFallBack;
      final bool? _oriIsRatinged = gState.galleryProvider?.isRatinged;

      time.showTime('start get galleryProvider');

      late final GalleryProvider? fetchedGalleryProvider;
      // 从内存缓存中加载
      final providerCache = _galleryCacheController
          .getGalleryProviderCache(gState.galleryProvider?.gid);

      if (!refresh && providerCache != null) {
        fetchedGalleryProvider = providerCache;
      } else {
        // 网络请求画廊数据
        fetchedGalleryProvider = await fetchGalleryDetail(
          url: gState.galleryProvider?.url ?? '',
          refresh: refresh,
        );

        logger.t('^^ postTime ${fetchedGalleryProvider?.postTime}');

        await 200.milliseconds.delay();
      }

      time.showTime('fetch galleryProvider end');

      checkFavoriteSession(session);
      if (fetchedGalleryProvider != null) {
        final current = gState.galleryProvider;
        final favorite = Get.isRegistered<GalleryFavController>(tag: galleryTag)
            ? Get.find<GalleryFavController>(tag: galleryTag)
            : null;
        final favoriteChanged =
            _galleryCacheController.favoriteVersion(gState.gid) > read ||
            (!refresh && providerCache != null) ||
            cachedFavoriteResponse[fetchedGalleryProvider] == true;
        final merged = current?.copyWithAll(fetchedGalleryProvider);
        if (fetchedGalleryProvider.favcat == null || favoriteChanged || (favorite?.isLoading ?? false)) {
          gState.galleryProvider = _galleryCacheController.preserveFavorite(
            merged ?? fetchedGalleryProvider, current,
          );
        } else {
          gState.galleryProvider = merged;
          final category = fetchedGalleryProvider.favcat!;
          final title = fetchedGalleryProvider.favTitle ?? '';
          if (refresh && favorite != null) {
            favorite.favController.syncRefresh(
                gState.gid, favorite.favcat, category, title, read);
          } else if (Get.isRegistered<FavController>()) {
            Get.find<FavController>().publish(gState.gid, category, title, read: read);
            if (merged != null) {
              gState.galleryProvider = _galleryCacheController.resolveFavorite(merged);
            }
          }
        }
        _galleryCacheController.setGalleryProviderCache(
            current?.gid, gState.galleryProvider);
      }

      gState.currentImagePage = 0;
      setImageAfterRequest(gState.galleryProvider?.galleryImages);

      // 评论
      gState.comments(gState.galleryProvider?.galleryComment);

      try {
        if (!refresh) {
          // Preserve the original rating fallback when first loading details.
          gState.galleryProvider = gState.galleryProvider?.copyWith(
            ratingFallBack:
                (gState.galleryProvider?.ratingFallBack ?? _oriRatingFallBack)
                    ?.oN,
            ratingCount:
                (gState.galleryProvider?.ratingCount ?? _oriRatingCount)?.oN,
            colorRating: _oriColorRating?.oN,
            // isRatinged: _oriIsRatinged,
          );
        }
      } catch (_) {}

      // 评分状态更新
      gState.isRatinged = gState.galleryProvider?.isRatinged ?? false;

      gState.galleryProvider = gState.galleryProvider?.copyWith(
        imgUrl:
            (gState.galleryProvider?.imgUrl ?? gState.galleryProvider?.imgUrlL)
                ?.oN,
      );

      // 加入历史
      final _galleryProvider = gState.galleryProvider;
      if (_galleryProvider != null && _galleryProvider.gid != null) {
        Future<void>.delayed(const Duration(milliseconds: 5000)).then((_) {
          _historyController.addHistory(_galleryProvider);
        });
      }

      update([GetIds.PAGE_VIEW_HEADER]);
      gState.itemController?.update([gState.gid]);
      return gState.galleryProvider;
    } on HttpException catch (e) {
      throw EhError(error: e.message);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        logger.e('data: ${e.response?.data}');
        final errMsg = parseErrGallery('${e.response?.data ?? ''}');
        logger.e('errMsg: $errMsg');
        throw EhError(error: errMsg);
      }
      rethrow;
    } catch (e, stack) {
      logger.e('解析数据异常\n' + e.toString() + '\n' + stack.toString());
      throw EhError(error: 'Parsing data error');
    }
  }

  @protected
  Future<GalleryProvider> fetchGalleryMetadata(
    GalleryProvider gallery, {
    required bool refresh,
  }) => Api.getMoreGalleryInfoOne(gallery, refresh: refresh);

  @protected
  Future<GalleryProvider?> fetchGalleryDetail({
    required String url,
    required bool refresh,
  }) => getGalleryDetail(url: url, refresh: refresh);

  bool _loadDataFromCache(
    String gid,
    GalleryRepository repository, {
    ValueChanged<bool>? isStateFromCacheChange,
  }) {
    final stateFromCache = _galleryCacheController.getGalleryPageState(gid);
    if (stateFromCache != null) {
      gState = routeScoped
          ? GalleryPageState.copyForRoute(stateFromCache, repository)
          : stateFromCache;
      final cached = gState.galleryProvider;
      if (cached != null) {
        gState.galleryProvider = _galleryCacheController.resolveFavorite(cached);
      }
      isStateFromCacheChange?.call(true);
      change(gState.galleryProvider, status: RxStatus.success());
      _analytics(gState.galleryProvider);

      // 加入历史
      final _galleryProvider = gState.galleryProvider;
      if (_galleryProvider != null && _galleryProvider.gid != null) {
        Future<void>.delayed(const Duration(milliseconds: 5000)).then((_) {
          _historyController.addHistory(_galleryProvider);
        });
      }
      return true;
    } else {
      return false;
    }
  }

  // 评分后更新ui和数据
  void afterRating({
    required double ratingUsr,
    required double ratingAvg,
    required int ratingCnt,
    required String colorRating,
  }) {
    gState.isRatinged = true;

    gState.galleryProvider = gState.galleryProvider?.copyWith(
      isRatinged: true.oN,
      ratingFallBack: ratingUsr.oN,
      rating: ratingAvg.oN,
      ratingCount: ratingCnt.toString().oN,
      colorRating: colorRating.oN,
    );

    // gState.itemController?.galleryProvider = gState.galleryProvider!;

    // logger.d('update GetIds.PAGE_VIEW_HEADER');
    update([GetIds.PAGE_VIEW_HEADER]);
    gState.itemController?.ratingFallBack =
        gState.galleryProvider?.ratingFallBack ?? 0.0;

    gState.itemController?.rating = gState.galleryProvider?.rating ?? 0.0;

    gState.itemController?.colorRating =
        gState.galleryProvider?.colorRating ?? '';

    gState.itemController?.update();
  }

  GalleryImage? uptImageBySer({
    required int ser,
    required ImageCallback imageCallback,
  }) {
    final int? _index =
        gState.images.indexWhere((GalleryImage element) => element.ser == ser);
    if (_index != null && _index >= 0) {
      final image = imageCallback(gState.images[_index]);

      // update showKey
      if (image.showKey != null &&
          image.showKey != gState.galleryProvider?.showKey) {
        logger.d('update showKey ${image.showKey}');
        gState.galleryProvider = gState.galleryProvider?.copyWith(
          showKey: image.showKey?.oN,
        );
      }

      gState.images[_index] = image;
      return image;
    }
    return null;
  }

  void setImageAfterRequest(List<GalleryImage>? images) {
    // 进行请求后图片对象存放
    if (images?.isNotEmpty ?? false) {
      gState.images(images);
    }

    // 存放第一页的图片对象
    gState.firstPageImage =
        gState.galleryProvider?.galleryImages?.sublist(0, images?.length) ?? [];
  }

  /// 添加缩略图对象
  void addAllImages(List<GalleryImage> galleryImages) {
    for (final GalleryImage _image in galleryImages) {
      final int index =
          gState.images.indexWhere((GalleryImage e) => e.ser == _image.ser);
      if (index != -1) {
        gState.images[index] = _image;
      } else {
        gState.images.add(_image);
      }
    }
  }

  void requestReadPage(int page, {bool Function()? canOpen}) {
    _pendingJump = (page: page, canOpen: canOpen);
    _showPendingJump();
  }

  bool _canReadPage(int page) =>
      !isClosed &&
      gState.enableRead &&
      page > 0 &&
      page <= (int.tryParse(gState.galleryProvider?.filecount ?? '') ?? 0);

  void _showPendingJump() {
    if (_pendingJump == null || isClosed || !gState.enableRead) {
      return;
    }
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      final jump = _pendingJump;
      if (jump == null || isClosed || !gState.enableRead) {
        return;
      }
      _pendingJump = null;
      if (_canReadPage(jump.page) &&
          pageCtrlTag == galleryTag &&
          (jump.canOpen?.call() ?? true)) {
        _showReadDialog(jump.page);
      }
    });
    binding.ensureVisualUpdate();
  }

  Future<void> _showReadDialog(int ser) async {
    await showCupertinoDialog<void>(
      context: Get.overlayContext!,
      barrierDismissible: true,
      builder: (context) {
        return CupertinoAlertDialog(
          // title: Text(L10n.of(context).jump_to_page),
          title: Text('${L10n.of(context).jump_to_page} $ser?'),
          // title: Text('Start reading on page $ser ?'),
          actions: [
            CupertinoDialogAction(
              child: Text(L10n.of(Get.context!).cancel),
              onPressed: () {
                Get.back();
              },
            ),
            CupertinoDialogAction(
              child: Text(
                L10n.of(Get.context!).ok,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              onPressed: () {
                Get.back();
                if (_canReadPage(ser)) {
                  NavigatorUtil.goGalleryViewPage(
                    ser - 1,
                    gState.gid,
                    galleryTag: galleryTag,
                  );
                }
              },
            ),
          ],
        );
      },
    );
  }

  // 刷新重载
  Future<void> _reloadData() async {
    gState.isRefresh = true;
    try {
      Get.find<TorrentController>(tag: galleryTag).isRefresh = true;
    } catch (e) {
      logger.e('$e');
    }
    await _loadData(refresh: true, showError: false);
  }

  Future<void> handOnRefresh() async {
    await _reloadData();
  }

  Future<void> handOnRefreshAfterErr() async {
    change(null, status: RxStatus.loading());
    await _loadData(refresh: true);
  }

  bool _isInLocalFav(String gid) {
    // 检查是否包含在本地收藏中
    final int index = Get.find<LocalFavController>()
        .loacalFavs
        .indexWhere((GalleryProvider element) {
      return element.gid == gid;
    });
    return index >= 0;
  }

  // 滚动控制器监听
  void _onScroll() {
    final controller = _scrollController;
    if (controller == null || !controller.hasClients) {
      return;
    }
    // logger.d('${scrollController?.offset}');
    try {
      if (controller.offset < kHeaderHeightOffset + kHeaderPaddingTop &&
          !gState.hideNavigationBtn) {
        gState.hideNavigationBtn = true;
      } else if (controller.offset >=
              kHeaderHeightOffset + kHeaderPaddingTop &&
          gState.hideNavigationBtn) {
        gState.hideNavigationBtn = false;
      }
    } catch (e, stack) {
      logger.e('$e, $stack');
    }
  }

  /// 拉取直到index的缩略图信息
  Future<void> showDialogFetchImageUntilIndex(
      BuildContext context, int index) async {
    return showCupertinoDialog<void>(
      context: context,
      builder: (BuildContext context) {
        Future<void>.delayed(const Duration(milliseconds: 0))
            .then((_) => loadPriviewUntilIndex(index))
            .whenComplete(() => Get.back());

        return Center(
          child: CupertinoPopupSurface(
            child: Container(
                height: 80,
                width: 80,
                alignment: Alignment.center,
                child: const CupertinoActivityIndicator(
                  radius: 20,
                )),
          ),
        );
      },
    );
  }

  /// 加载下一页缩略图
  Future<void> _loadMordPreview({CancelToken? cancelToken}) async {
    // 增加延时 避免build期间进行 setState
    await Future<void>.delayed(const Duration(milliseconds: 0));

    logger.d(
        '获取更多预览 ${gState.galleryProvider?.url} : ${gState.currentImagePage}');

    final List<GalleryImage> _moreGalleryImageList = await getGalleryImageList(
      gState.galleryProvider?.url ?? '',
      page: gState.currentImagePage + 1,
      cancelToken: cancelToken,
      refresh: gState.isRefresh,
    );

    gState.currentImagePage++;
    addAllImages(_moreGalleryImageList);
    if (Get.isRegistered<AllThumbnailsPageController>()) {
      Get.find<AllThumbnailsPageController>().update();
    }
  }

  /// 直接请求目的index所在的缩略图页
  Future<void> loadImagesForSer(int ser, {CancelToken? cancelToken}) async {
    // TODO(w): 优化重复触发

    //  计算index所在的页码
    final int flen = gState.firstPageImage.length;
    if (gState.filecount <= flen) {
      return;
    }

    final int page = (ser - 1) ~/ flen;
    logger.d('ser:$ser 所在页码为$page');

    gState.mapLoadImagesForSer.putIfAbsent(
        page,
        () => getGalleryImageList(
              gState.galleryProvider?.url ?? '',
              page: page,
              cancelToken: cancelToken,
              refresh: gState.isRefresh, // 刷新画廊后加载缩略图不能从缓存读取，否则在改变每页数量后加载画廊会出错
            ));

    final List<GalleryImage>? _moreImageList = await imageLoadLock
        .synchronized(() async => await gState.mapLoadImagesForSer[page]);

    if (_moreImageList != null) {
      addAllImages(_moreImageList);
    }
    if (Get.isRegistered<AllThumbnailsPageController>()) {
      Get.find<AllThumbnailsPageController>().update();
    }
    gState.mapLoadImagesForSer.remove(page);
  }

  // 按顺序翻页加载缩略图对象
  Future<bool> loadPriviewUntilIndex(int index) async {
    final List<GalleryImage>? _galleryImageList =
        gState.galleryProvider?.galleryImages;

    if (_galleryImageList == null) {
      return true;
    }

    while (index > _galleryImageList.length - 1) {
      logger.d(' index = $index ; len = ${_galleryImageList.length}');
      await _loadMordPreview();
    }
    return true;
  }

  /// 获取当前页的图片信息
  Future<GalleryImage?> fetchAndParserImageInfo(
    int itemSer, {
    CancelToken? cancelToken,
    bool changeSource = false,
    bool refresh = false,
  }) async {
    logger.t('fetchAndParserImageInfo $itemSer');
    try {
      /// 当前缩略图对象
      final GalleryImage? _curImages = gState.imageMap[itemSer];

      if (_curImages == null) {
        return null;
      }

      final String? _largeImageUrl = _curImages.imageUrl;

      // 大图url为空或者宽高信息为空的时候 都会解析获取
      if (_largeImageUrl != null &&
          _largeImageUrl.isNotEmpty &&
          _curImages.imageHeight != null &&
          _curImages.imageWidth != null) {
        return gState.imageMap[itemSer];
      } else {
        final String? _sourceId =
            changeSource ? gState.imageMap[itemSer]?.sourceId : '';

        final _showKey = gState.galleryProvider?.showKey;

        logger.t(
            'ser:$itemSer ,href: ${gState.imageMap[itemSer]?.href} , _sourceId: $_sourceId');

        try {
          if (changeSource) {
            logger.d('itemSer$itemSer 换源加载 start');
            // 删除旧缓存
            _cacheController.clearDioCache(
                path: gState.imageMap[itemSer]?.href ?? '');
          }

          // 请求当前页信息
          final GalleryImage? _image = await fetchImageInfoByApi(
            gState.imageMap[itemSer]?.href ?? '',
            sourceId: _sourceId,
            refresh: changeSource || refresh,
            showKey: _showKey,
          );

          logger.t('fetch _image ${_image?.toJson()}');

          if (_image?.showKey != null && _image?.showKey != _showKey) {
            logger.t('update showKey ${_image?.showKey}');
            gState.galleryProvider = gState.galleryProvider?.copyWith(
              showKey: _image?.showKey?.oN,
            );
          }

          // 换源加载
          if (changeSource) {
            logger.d('itemSer$itemSer 换源加载 ${_image?.imageUrl}');
          }

          if (_image == null) {
            return _curImages;
          }

          final __image = _curImages.copyWith(
            sourceId: _image.sourceId.oN,
            imageUrl: _image.imageUrl.oN,
            imageWidth: _image.imageWidth.oN,
            imageHeight: _image.imageHeight.oN,
            originImageUrl: _image.originImageUrl.oN,
            filename: _image.filename.oN,
            changeSource: changeSource.oN,
            errorInfo: ''.oN,
            tempPath: ''.oN,
            completeCache: false.oN,
            showKey: _image.showKey.oN,
          );

          return uptImageBySer(ser: itemSer, imageCallback: (image) => __image);
        } catch (_) {
          rethrow;
        }
      }
    } catch (e, stack) {
      logger.e('fetchAndParserImageInfo error\n$e \n $stack');
      rethrow;
    }
  }

  void downloadGallery(BuildContext context) {
    switch (_ehSettingService.downloadOrigType) {
      case DownloadOrigImageType.no:
        _downloadGallery();
        break;
      case DownloadOrigImageType.always:
        _downloadGallery(downloadOri: true);
        break;
      case DownloadOrigImageType.askMe:
        showCupertinoDialog(
            context: context,
            barrierDismissible: true,
            builder: (context) {
              return CupertinoAlertDialog(
                title: Text(L10n.of(context).image_download_type),
                // content: Text(L10n.of(context).download_ori_image_summary),
                actions: [
                  CupertinoDialogAction(
                    child: Text(L10n.of(context).resample_image),
                    onPressed: () {
                      Get.back();
                      _downloadGallery();
                    },
                  ),
                  CupertinoDialogAction(
                    child: Text(L10n.of(context).original_image),
                    onPressed: () {
                      Get.back();
                      _downloadGallery(downloadOri: true);
                    },
                  ),
                ],
              );
            });
        break;
    }
  }

  void _downloadGallery({bool downloadOri = false}) {
    _downloadController.downloadGallery(
      gid: int.parse(gState.gid),
      token: gState.galleryProvider?.token,
      url: gState.galleryProvider?.url ?? '',
      fileCount: int.parse(gState.galleryProvider?.filecount ?? '0'),
      title: gState.mainTitle,
      coverUrl: gState.galleryProvider?.imgUrl,
      rating: gState.galleryProvider?.rating,
      uploader: gState.galleryProvider?.uploader,
      category: gState.galleryProvider?.category,
      downloadOri: downloadOri,
      showKey: gState.galleryProvider?.showKey,
    );
  }

  Future<void> addTag(BuildContext context) async {
    final dynamic _rult = await Get.toNamed(
      EHRoutes.addTag,
      id: RightPaneNavigator.idFor(context),
    );
    if (_rult != null && _rult is String) {
      logger.t('addTag $_rult');
      final TagInfoController? controller =
          Get.put(TagInfoController(galleryTag: galleryTag), tag: galleryTag);
      controller?.tagVoteUp(_rult);
    }
  }
}
