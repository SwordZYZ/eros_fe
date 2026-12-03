import 'package:archive_async/archive_async.dart';
import 'package:collection/collection.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/gallery/comm.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/gallery/gallery_repository.dart';
import 'package:eros_fe/pages/image_view/common.dart';
import 'package:eros_fe/pages/image_view/view/view_page.dart';
import 'package:eros_fe/pages/tab/controller/search_page_controller.dart';
import 'package:eros_fe/pages/tab/view/list/tab_base.dart';
import 'package:eros_fe/route/first_observer.dart';
import 'package:eros_fe/route/left_pane_navigator.dart';
import 'package:eros_fe/route/right_pane_navigator.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../pages/image_view/controller/view_controller.dart';

class NavigatorUtil {
  // 带搜索条件打开搜索
  static Future<void> goSearchPageWithParam({
    required String simpleSearch,
    bool replace = false,
    AdvanceSearch? advanceSearch,
  }) async {
    String _search = simpleSearch;
    if (simpleSearch.contains(':') &&
        EHConst.translateTagType.keys
            .contains(simpleSearch.split(':')[0].trim())) {
      final List<String> searArr = simpleSearch.split(':');
      String _end = '';
      if (searArr[0] != 'uploader') {
        _end = '\$';
      }
      _search = '${searArr[0]}:"${searArr[1]}$_end"';
    }

    await _openSearch(
      searchText: _search,
      advanceSearch: advanceSearch,
      replace: replace,
      navigatorId: isLayoutLarge ? 1 : null,
    );
  }

  /// 打开搜索页面 指定搜索类型
  static Future<void> goSearchPage({
    SearchType searchType = SearchType.normal,
    bool fromTabItem = true,
  }) async {
    logger.d('fromTabItem $fromTabItem');
    await _openSearch(
      searchType: searchType,
      navigatorId: LeftPaneNavigator.visibleId,
    );
  }

  static Future<void> _openSearch({
    String? searchText,
    SearchType searchType = SearchType.normal,
    AdvanceSearch? advanceSearch,
    bool replace = false,
    int? navigatorId,
  }) async {
    final tags = Get.find<ControllerTagService>();
    final tag = tags.pushSearchPageCtrl();
    final arguments = SearchRepository(
      routeTag: tag,
      searchText: searchText,
      searchType: searchType,
      advanceSearch: advanceSearch,
    );
    Get.lazyPut(() => SearchPageController(repository: arguments), tag: tag);
    try {
      if (replace) {
        await Get.offNamed(
          EHRoutes.search,
          arguments: arguments,
          preventDuplicates: false,
        );
      } else {
        await Get.toNamed(
          EHRoutes.search,
          arguments: arguments,
          id: navigatorId,
          preventDuplicates: false,
        );
      }
    } finally {
      tags.popSearchPageCtrl(tag);
      if (Get.isPrepared<SearchPageController>(tag: tag)) {
        Get.delete<SearchPageController>(tag: tag);
      }
    }
  }

  /// 转到画廊页面
  static Future<void> goGalleryPage({
    String? url,
    dynamic tabTag,
    GalleryProvider? galleryProvider,
    bool replace = false,
    bool forceReplace = false,
    bool withinGallery = false,
    Route<dynamic>? sourceRoute,
    bool Function()? canOpen,
    Future<GalleryImage?> Function(String) resolveImagePage = fetchImageInfoByApi,
  }) async {
    final source = sourceRoute ??
        (withinGallery
            ? RightPaneNavigator.pages.lastOrNull ??
                MainNavigatorObserver().history.lastOrNull
            : null);
    final sourceNavigator = source?.navigator;
    bool sourceIsCurrent() => (canOpen?.call() ?? true) &&
        (source == null ||
            (sourceNavigator != null &&
                identical(source.navigator, sourceNavigator) &&
                source.isCurrent));
    if (!sourceIsCurrent()) return;

    final topSecondRoute =
        SecondNavigatorObserver().history.lastOrNull?.settings.name;
    final topMainRoute =
        MainNavigatorObserver().history.lastOrNull?.settings.name;
    final fromRoot = sourceNavigator != null &&
        identical(sourceNavigator, Get.key.currentState);
    late final String? gid;

    logger.t('topMainRoute $topMainRoute');

    // url跳转方式
    if (url != null && url.isNotEmpty) {
      logger.d('goGalleryPage fromUrl $url');

      final RegExp regGalleryUrl =
          RegExp(r'https?://e[-x]hentai.org/g/([0-9]+)/[0-9a-z]+/?');
      final RegExp regGalleryPageUrl =
          RegExp(r'https?://e[-x]hentai.org/s/[0-9a-z]+/\d+-\d+/?');

      final GalleryRepository repository;
      if (regGalleryUrl.hasMatch(url)) {
        gid = regGalleryUrl.firstMatch(url)?[1];
        repository = GalleryRepository(url: url.linkRedirect);
      } else if (regGalleryPageUrl.hasMatch(url)) {
        final image = await resolveImagePage(url.linkRedirect);
        if (image == null || !sourceIsCurrent()) return;

        gid = image.gid;
        repository = GalleryRepository(
          url: '${Api.getBaseUrl()}/g/$gid/${image.token}',
          jumpSer: image.ser,
        );
      } else {
        return;
      }

      if (gid == null) return;
      if (fromRoot && Global.isIPad && !forceReplace &&
          !(replace && topMainRoute == EHRoutes.root)) {
        await _openRootGallery(gid, repository);
        return;
      }

      if (Global.isIPad &&
          Get.nestedKey(RightPaneNavigator.navigatorId)?.currentState != null &&
          !fromRoot &&
          !forceReplace &&
          !(replace && topMainRoute == EHRoutes.root)) {
        final top = RightPaneNavigator.pages.lastOrNull;
        if (top != null && _rightGalleryId(top) == gid) {
          final argument = top.settings.arguments;
          final tag = argument is GalleryPageLinkRoute ? argument.tag : gid;
          final page = repository.jumpSer;
          if (page != null && Get.isRegistered<GalleryPageController>(tag: tag)) {
            final pane = top.navigator?.context;
            final parentRoute = pane == null ? null : ModalRoute.of(pane);
            Get.find<GalleryPageController>(tag: tag).requestReadPage(
              page,
              canOpen: () => top.isCurrent &&
                  (parentRoute?.isCurrent ?? true) &&
                  sourceIsCurrent(),
            );
          }
          return;
        }
        if (repository.jumpSer case final page?) {
          await _openIPadGallery(
            gid,
            withinGallery: withinGallery,
            pageLink: (url: repository.url, page: page, canOpen: canOpen),
          );
        } else {
          Get.lazyReplace(() => repository, tag: gid, fenix: true);
          await _openIPadGallery(gid, withinGallery: withinGallery);
        }
        return;
      }

      Get.lazyReplace(() => repository, tag: gid, fenix: true);
      if (forceReplace || (replace && topMainRoute == EHRoutes.root)) {
        Get.find<ControllerTagService>().pushPageCtrl(gid: gid);
        await Get.offNamed(
          EHRoutes.galleryPage,
          preventDuplicates: false,
        );
        deletePageController();
        Get.find<ControllerTagService>().popPageCtrl();
      } else {
        if (!fromRoot && topSecondRoute == EHRoutes.galleryPage) {
          logger.d('topSecondRoute == EHRoutes.galleryPage');
          if (Get.isRegistered<GalleryPageController>(tag: pageCtrlTag) &&
              Get.find<GalleryPageController>(tag: pageCtrlTag).gState.gid ==
                  gid) {
            logger.d('same gallery');
            return;
          }
        }

        final tags = Get.find<ControllerTagService>();
        final entry = tags.pushPageCtrl(gid: gid);
        final pop = Get.toNamed(
          EHRoutes.galleryPage,
          id: isLayoutLarge && !fromRoot ? 2 : null,
          preventDuplicates: false,
        );
        final route = MainNavigatorObserver().history.lastOrNull;
        try {
          await pop;
          // The outgoing root detail still builds during its back transition.
          if (fromRoot &&
              route is TransitionRoute &&
              route.settings.name == EHRoutes.galleryPage) {
            await route.completed;
          }
        } finally {
          deletePageController();
          tags.popPageCtrl(entry: entry);
        }
      }
    } else {
      // item点击跳转方式
      logger.t('goGalleryPage fromItem tabTag=$tabTag');
      gid = galleryProvider?.gid;
      if (gid == null) return;

      if (fromRoot && Global.isIPad) {
        await _openRootGallery(
          gid,
          GalleryRepository(item: galleryProvider, tabTag: tabTag),
        );
        return;
      }
      Get.lazyReplace(
        () => GalleryRepository(item: galleryProvider, tabTag: tabTag),
        tag: gid,
        fenix: true,
      );

      // A root-level list covers the home panes, even when they are mounted.
      if (!fromRoot &&
          Global.isIPad &&
          Get.nestedKey(RightPaneNavigator.navigatorId)?.currentState != null) {
        await _openIPadGallery(gid);
        return;
      }

      // 不同显示模式下的跳转方式
      if (isLayoutLarge && !fromRoot) {
        //  大屏幕模式
        // pushPageCtrl 前获取当前的tag
        final curTag = pageCtrlTag;
        Get.find<ControllerTagService>().pushPageCtrl(gid: gid);
        logger.t('topSecondRoute: $topSecondRoute');
        // 如果当前已经打开了画廊页面
        if (topSecondRoute == EHRoutes.galleryPage) {
          logger.d('topSecondRoute == EHRoutes.galleryPage');
          logger.d(
              'curTag $curTag  isReg:${Get.isRegistered<GalleryPageController>(tag: curTag)}');
          if (Get.isRegistered<GalleryPageController>(tag: curTag) &&
              Get.find<GalleryPageController>(tag: curTag).gState.gid == gid) {
            logger.d('same gallery');
            Get.find<ControllerTagService>().popPageCtrl();
            return;
          } else {
            await Get.offNamed(
              EHRoutes.galleryPage,
              id: 2,
              preventDuplicates: true,
            );
          }
        } else if (topSecondRoute != EHRoutes.empty) {
          logger.d('Get.offNamed');
          await Get.offNamed(
            EHRoutes.galleryPage,
            id: 2,
            preventDuplicates: true,
          );
        } else {
          await Get.toNamed(
            EHRoutes.galleryPage,
            id: 2,
            preventDuplicates: true,
          );
        }
      } else {
        // 一般模式
        Get.find<ControllerTagService>().pushPageCtrl(gid: gid);
        await Get.toNamed(
          EHRoutes.galleryPage,
          preventDuplicates: false,
        );
        deletePageController();
        Get.find<ControllerTagService>().popPageCtrl();
      }
    }
    // deletePageController();
  }

  static int _nextRootGalleryTag = 0;

  static Future<void> _openRootGallery(
    String gid,
    GalleryRepository repository,
  ) async {
    final tag = 'root-gallery-$gid-${++_nextRootGalleryTag}';
    Get.put(repository, tag: tag);
    final tags = Get.find<ControllerTagService>();
    final entry = tags.pushPageCtrl(gid: gid, tag: tag);
    try {
      final pop = Get.toNamed(
        EHRoutes.galleryPage,
        arguments: tag,
        preventDuplicates: false,
      );
      final route = MainNavigatorObserver().history.lastOrNull;
      await pop;
      if (route is TransitionRoute && route.settings.arguments == tag) {
        await route.completed;
      }
    } finally {
      tags.popPageCtrl(entry: entry);
      deletePageController(tag: tag);
    }
  }

  static String? _rightGalleryId(Route<dynamic>? route) {
    if (route?.settings.name != EHRoutes.galleryPage) return null;
    final argument = route?.settings.arguments;
    return argument is GalleryPageLinkRoute ? argument.gid : argument as String?;
  }

  static int _nextRightGalleryTag = 0;

  static Future<void> _openIPadGallery(
    String gid, {
    bool withinGallery = false,
    ({String? url, int page, bool Function()? canOpen})? pageLink,
  }) async {
    if (_rightGalleryId(RightPaneNavigator.pages.lastOrNull) == gid) return;

    // A previously opened detail can leave a GetX factory under its gallery ID.
    // Give the new page link its own registration so its target page survives.
    final tag = pageLink == null
        ? gid
        : 'right-gallery-$gid-${++_nextRightGalleryTag}';
    final Object arguments = pageLink == null
        ? gid
        : (gid: gid, tag: tag, page: pageLink.page, canOpen: pageLink.canOpen);
    if (pageLink != null) {
      Get.put(GalleryRepository(url: pageLink.url), tag: tag);
    }
    final tags = Get.find<ControllerTagService>();
    final entry = tags.pushPageCtrl(gid: gid, tag: tag);
    try {
      final pop = withinGallery && RightPaneNavigator.pages.isNotEmpty
          ? Get.toNamed(
              EHRoutes.galleryPage,
              id: RightPaneNavigator.navigatorId,
              arguments: arguments,
              preventDuplicates: false,
            )
          : RightPaneNavigator.open(EHRoutes.galleryPage, arguments: arguments);
      final route = RightPaneNavigator.pages.lastOrNull;
      await pop;
      if (pageLink != null && route?.settings.arguments == arguments) {
        await route?.completed;
      }
    } finally {
      // Cross-flow replacement may remove an older route out of order.
      tags.popPageCtrl(entry: entry);
      if (pageLink != null) {
        deletePageController(tag: tag);
      }
    }
  }

  // 转到大图浏览
  static Future<void> goGalleryViewPage(
    int index,
    String gid, {
    String? galleryTag,
  }) async {
    // logger.d('goGalleryViewPage $index');
    // 命名路由方式
    await Get.toNamed(EHRoutes.galleryViewExt,
        arguments: ViewRepository(
          index: index,
          loadType: LoadFrom.gallery,
          gid: gid,
          galleryTag: galleryTag,
        ));
    Get.delete<ViewExtController>();
  }

  // 打开已下载任务阅读
  static Future<void> goGalleryViewPageFile(
      int index, List<String> pics, String gid) async {
    // 命名路由方式
    await Get.toNamed(EHRoutes.galleryViewExt,
        arguments: ViewRepository(
          index: index,
          files: pics,
          loadType: LoadFrom.download,
          gid: gid,
        ));
    Get.delete<ViewExtController>();
  }

  // 打开归档压缩包阅读
  static Future<void> goGalleryViewPageArchiver(
      int index, AsyncArchive asyncArchive, String gid) async {
    // 命名路由方式
    await Get.toNamed(EHRoutes.galleryViewExt,
        arguments: ViewRepository(
          index: index,
          asyncArchives: asyncArchive.files,
          loadType: LoadFrom.archiver,
          gid: gid,
        ));
    Get.delete<ViewExtController>();
  }

  static Future<void> goItemWidthSettingPage() async {
    final topFirstRoute =
        FirstNavigatorObserver().history.lastOrNull?.settings.name;

    if (topFirstRoute == EHRoutes.itemWidthSetting) {
      return;
    }

    Get.toNamed(
      EHRoutes.itemWidthSetting,
      id: isLayoutLarge ? 1 : null,
    );
  }
}
