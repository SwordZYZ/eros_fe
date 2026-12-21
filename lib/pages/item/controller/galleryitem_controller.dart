import 'dart:math';

import 'package:collection/collection.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/controller/history_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/component/setting_base.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/favorite_mutation.dart';
import 'package:eros_fe/network/request.dart' show favoriteSession;
import 'package:eros_fe/pages/controller/fav_controller.dart';
import 'package:eros_fe/pages/item/item_base.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';

class GalleryItemController extends GetxController {
  GalleryItemController._(this._card);

  static void bindToCard(GalleryProvider provider) {
    final tag = provider.gid;
    GalleryProvider resolved() => Get.isRegistered<GalleryCacheController>()
        ? Get.find<GalleryCacheController>().resolveFavorite(provider)
        : provider;
    if (Get.isRegistered<GalleryItemController>(tag: tag)) {
      final controller = Get.find<GalleryItemController>(tag: tag);
      final card = controller._card;
      if (identical(card.row, provider)) return;
      card.row = provider;
      final version = card.favoriteVersion;

      void publish() {
        if (!identical(card.row, provider)) return;
        card.provider.value = version == card.favoriteVersion
            ? resolved()
            : provider.copyWith(
                favTitle: card.provider.value.favTitle.oN,
                favcat: card.provider.value.favcat.oN,
                localFav: card.provider.value.localFav.oN,
              );
        Get.find<GalleryItemController>(tag: tag)._applyRatingValues(provider);
      }

      // The list delegate can bind rows during layout. Publish after the frame
      // so a mounted card's observers can rebuild safely.
      final scheduler = SchedulerBinding.instance;
      if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
        scheduler.addPostFrameCallback((_) => publish());
      } else {
        publish();
      }
      return;
    }

    // A right-pane route can dispose the instance while the left card is
    // still mounted. Keep its latest data with the factory that recreates it.
    final card = _GalleryCardData(provider, resolved());
    Get.lazyPut<GalleryItemController>(
      () => GalleryItemController._(card),
      tag: tag,
      fenix: true,
    );
  }

  final EhSettingService _ehSettingService = Get.find();
  final FavController _favDialogController = Get.find();
  final TabHomeController _tabHomeController = Get.find();
  final HistoryController _historyController = Get.find();

  late List<GalleryImage> firstPageImage;
  final _GalleryCardData _card;
  GalleryProvider get galleryProvider => _card.provider.value;

  bool get isFav => favCat.isNotEmpty;
  String get favCat {
    final category = galleryProvider.favcat ?? '';
    if (isNetworkFavoriteCategory(category)) return category;
    return localFav ? 'l' : '';
  }

  final _rating = 0.0.obs;
  double get rating => _rating.value;
  set rating(double val) => _rating.value = val;

  final _ratingFallBack = 0.0.obs;
  double get ratingFallBack => _ratingFallBack.value;
  set ratingFallBack(double val) => _ratingFallBack.value = val;

  final _colorRating = ''.obs;
  String get colorRating => _colorRating.value;
  set colorRating(String val) => _colorRating.value = val;

  @override
  void onInit() {
    super.onInit();
    logger.t(
        'init GalleryProviderController ${galleryProvider.gid}  ${galleryProvider.englishTitle}');
    _applyRatingValues(galleryProvider);
  }

  void _applyRatingValues(GalleryProvider provider) {
    rating = provider.rating ?? 0.00;
    colorRating = provider.colorRating ?? '';
    ratingFallBack = provider.ratingFallBack ?? 0.00;
    logger.t('ratingFB=$ratingFallBack');
  }

  int get tagLine => max(
          1,
          (getLimitSimpleTags(galleryProvider.simpleTags,
                          _ehSettingService.listViewTagLimit)
                      ?.length ??
                  0) /
              4)
      .round();

  /// 设置收藏夹
  void setFavTitleAndFavcat({String favTitle = '', String? favcat, bool? local}) {
    _card.favoriteVersion++;
    _card.provider.value = galleryProvider.copyWith(
      favTitle: favTitle.oN,
      favcat: (favcat ?? '').oN,
      localFav: local?.oN,
    );
  }

  String get title => galleryProvider.englishTitle ?? '';

  String titleFor(BuildContext context) {
    final provider = galleryProvider;
    if (context.dependOnInheritedWidgetOfExactType<GalleryCardTitleScope>() != null &&
        _ehSettingService.prefersJapaneseGalleryCards) {
      final title = Get.find<GalleryCacheController>().japaneseCardTitle(provider);
      if (title?.isNotEmpty ?? false) return title!;
    }
    return title;
  }

  Rx<Color?> colorTap = ehTheme.itemBackgroundColor.obs;

  /// 点击item
  void onTap(BuildContext context, dynamic tabTag) {
    logger.t('${galleryProvider.englishTitle} ');
    NavigatorUtil.goGalleryPage(
      galleryProvider: galleryProvider,
      tabTag: tabTag,
      sourceRoute: ModalRoute.of(context),
    );
  }

  void onTapDown(_) => _updatePressedColor();

  void onTapUp(_) {
    Future<void>.delayed(const Duration(milliseconds: 150), () {
      _updateNormalColor();
    });
  }

  void onTapCancel() => _updateNormalColor();

  void _updateNormalColor() {
    colorTap.value = ehTheme.itemBackgroundColor;
  }

  void _updatePressedColor() {
    // colorTap.value = CupertinoDynamicColor.resolve(
    //     CupertinoColors.systemGrey4, Get.context!);
    colorTap.value = getPressedColor(Get.context!);
  }

  set localFav(bool value) {
    _card.provider.value = galleryProvider.copyWith(localFav: value.oN);
    update();
  }

  bool get localFav => galleryProvider.localFav ?? false;

  void firstPutImage(List<GalleryImage> galleryImage) {
    if (galleryImage.isNotEmpty) {
      galleryProvider.copyWith(galleryImages: galleryImage.oN);
    }

    firstPageImage =
        galleryProvider.galleryImages?.sublist(0, galleryImage.length) ?? [];
  }

  /// 长按菜单
  Future<void> _showLongPressSheet() async {
    final BuildContext context = Get.overlayContext!;
    final curPage = Get.currentRoute;
    logger.t('curPage $curPage');
    final curTab = _tabHomeController.currRoute;
    logger.t('curTab $curTab');
    final topRoute = MainNavigatorObserver().history.lastOrNull?.settings.name;

    final isHistoryItem = curPage == EHRoutes.history ||
        topRoute == EHRoutes.history ||
        curTab == EHRoutes.history;
    logger.d('isHistoryItem $isHistoryItem');

    final target = (galleryProvider.gid, galleryProvider.token, favCat);
    final session = favoriteSession();
    bool stillCurrent() {
      if (!isClosed && session == favoriteSession() &&
          target == (galleryProvider.gid, galleryProvider.token, favCat)) {
        return true;
      }
      Get.back();
      showToast(L10n.current.favorite_update_failed);
      return false;
    }

    await showCupertinoModalPopup<void>(
        context: context,
        builder: (BuildContext context) {
          return CupertinoActionSheet(
            title: Text(title),
            cancelButton: CupertinoActionSheetAction(
                onPressed: () {
                  Get.back();
                },
                child: Text(L10n.of(context).cancel)),
            actions: <Widget>[
              if (target.$3.isEmpty)
                CupertinoActionSheetAction(
                  onPressed: () async {
                    if (!stillCurrent()) return;
                    if (galleryProvider.gid == null ||
                        galleryProvider.token == null) {
                      return;
                    }
                    Get.back();

                    try {
                      final value = await _favDialogController.addFav(
                          galleryProvider.gid!, galleryProvider.token!);
                      if (value == null) {
                        return;
                      }
                      showToast('successfully add');
                    } catch (e, stack) {
                      _favDialogController.showUpdateFailure(e, stack);
                    }
                  },
                  child: Text(L10n.of(context).add_to_favorites),
                ),
              if (target.$3.isNotEmpty)
                CupertinoActionSheetAction(
                  onPressed: () async {
                    if (!stillCurrent()) return;
                    if (galleryProvider.gid == null ||
                        galleryProvider.token == null) {
                      return;
                    }

                    try {
                      await _favDialogController.delFav(target.$3,
                          galleryProvider.gid!, galleryProvider.token!);
                    } catch (e, stack) {
                      _favDialogController.showUpdateFailure(e, stack);
                      return;
                    }
                    showToast('successfully deleted');

                    Get.back();
                  },
                  child: Text(L10n.of(context).remove_from_favorites),
                ),
              if (target.$3.isNotEmpty)
                CupertinoActionSheetAction(
                  onPressed: () async {
                    if (!stillCurrent()) return;
                    if (galleryProvider.gid == null ||
                        galleryProvider.token == null) {
                      return;
                    }
                    Get.back();

                    try {
                      final value = await _favDialogController.addFav(
                          galleryProvider.gid!, galleryProvider.token!,
                          oriFavcat: target.$3);
                      if (value != null) {
                        showToast('successfully changed');
                      }
                    } catch (e, stack) {
                      _favDialogController.showUpdateFailure(e, stack);
                    }
                  },
                  child: Text(L10n.of(context).change_to_favorites),
                ),
              if (isHistoryItem)
                CupertinoActionSheetAction(
                  onPressed: () {
                    if (galleryProvider.gid == null) {
                      return;
                    }
                    _historyController.removeHistory(galleryProvider.gid!);

                    Get.back();
                  },
                  child: Text(
                    L10n.of(context).delete,
                    style: TextStyle(
                      color: CupertinoDynamicColor.resolve(
                          CupertinoColors.destructiveRed, context),
                    ),
                  ),
                ),
            ],
          );
        });
  }

  void onLongPress() {
    vibrateUtil.heavy();
    _showLongPressSheet();
  }
}

class _GalleryCardData {
  _GalleryCardData(this.row, GalleryProvider initial) : provider = initial.obs;

  int favoriteVersion = 0;
  GalleryProvider row;
  final Rx<GalleryProvider> provider;
}

class GalleryCardTitleScope extends InheritedWidget {
  const GalleryCardTitleScope({super.key, required super.child});

  @override
  bool updateShouldNotify(GalleryCardTitleScope oldWidget) => false;
}
