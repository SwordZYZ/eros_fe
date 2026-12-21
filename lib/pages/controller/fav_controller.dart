import 'dart:async';

import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/controller/localfav_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/theme_colors.dart';
import 'package:eros_fe/extension.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/favcat.dart';
import 'package:eros_fe/models/gallery_provider.dart';
import 'package:eros_fe/network/favorite_mutation.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/gallery/view/gallery_favcat.dart';
import 'package:eros_fe/pages/item/controller/galleryitem_controller.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:eros_fe/utils/toast.dart';
import 'package:flutter/cupertino.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

import 'favorite_sel_controller.dart';

class FavController extends GetxController {
  final EhSettingService _ehSettingService = Get.find();
  final LocalFavController _localFavController = Get.find();

  final FavoriteSelectorController _favoriteSelectorController = Get.find();
  final _listeners = <void Function(String, String, String, bool)>{};

  VoidCallback listenFavorites(
    void Function(String, String, String, bool) listener,
  ) {
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  void syncRefresh(String gid, String previous, String category, String title, int read) {
    publish(gid, category, title, read: read);
    // A list response may already include this external change.
    if (previous != category &&
        (isNetworkFavoriteCategory(previous) || isNetworkFavoriteCategory(category))) {
      unawaited(_favoriteSelectorController.refreshCounts());
    }
  }

  void publish(String gid, String category, String title, {int? read}) {
    if (isNetworkFavoriteCategory(category) && title.trim().isEmpty) {
      title = _favoriteSelectorController.favcatList
          .firstWhereOrNull((item) => item.favId == category)?.favTitle ?? category;
    }
    final local = _localFavController.containsGid(gid);
    if (!isNetworkFavoriteCategory(category)) {
      category = local ? 'l' : '';
      title = local ? L10n.current.local_favorite : '';
    }
    if (Get.isRegistered<GalleryCacheController>()) {
      final accepted = Get.find<GalleryCacheController>().updateFavorite(
        gid,
        category,
        title,
        local,
        read: read,
      );
      if (!accepted) return;
    }
    if (Get.isRegistered<GalleryItemController>(tag: gid)) {
      Get.find<GalleryItemController>(
        tag: gid,
      ).setFavTitleAndFavcat(favTitle: title, favcat: category, local: local);
    }
    for (final listener in _listeners.toList()) {
      listener(gid, category, title, local);
    }
  }

  void showUpdateFailure(Object error, StackTrace stack) {
    final l = L10n.current;
    final failure = error is FavoriteMutationException ? error : null;
    logger.w(failure?.diagnostic ?? 'Favorite update failed');
    final message = switch (failure?.failure) {
      FavoriteMutationFailure.authentication => l.favorite_authentication,
      FavoriteMutationFailure.accountChanged => l.favorite_session_changed,
      FavoriteMutationFailure.busy => l.favorite_busy,
      FavoriteMutationFailure.rejected => l.favorite_rejected,
      _ => l.favorite_update_failed,
    };
    showToast(
      failure?.phase == FavoriteMutationPhase.confirmation &&
              failure?.failure != FavoriteMutationFailure.unconfirmed
          ? '$message ${l.favorite_update_failed}'
          : message,
    );
  }

  /// 添加收藏 Picker 形式
  Future<Favcat?> _showAddFavPicker(
    BuildContext context,
    List<Favcat> favList,
    TextEditingController note,
    ValueChanged<String> onChanged,
    String initial,
  ) async {
    final choices = favList.where((fav) => fav.favId != 'a').toList();

    final index = choices.indexWhere((fav) => fav.favId == initial);
    final picker = FixedExtentScrollController(
      initialItem: index < 0 ? 0 : index,
    );
    final List<Widget> _favPickerList = List<Widget>.from(
      choices.map(
        (Favcat e) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 4, bottom: 4),
              child: FaIcon(
                FontAwesomeIcons.solidHeart,
                color: ThemeColors.favColor[e.favId],
                size: 18,
              ),
            ),
            Text(e.favTitle),
          ],
        ),
      ),
    ).toList();

    return showCupertinoDialog<Favcat>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext context) {
        return CupertinoAlertDialog(
          title: GestureDetector(
            onLongPress: () {
              _ehSettingService.isFavPicker.value = false;
              showToast('切换样式');
            },
            child: Text(L10n.of(context).add_to_favorites),
          ),
          content: Container(
            child: Column(
              children: <Widget>[
                Container(
                  height: 250,
                  child: CupertinoPicker(
                    scrollController: picker,
                    itemExtent: 30,
                    onSelectedItemChanged: null,
                    children: _favPickerList,
                  ),
                ),
                CupertinoTextField(
                  controller: note,
                  onChanged: onChanged,
                  maxLines: null,
                  decoration: BoxDecoration(
                    color: ehTheme.favnoteTextFieldBackgroundColor,
                    borderRadius: const BorderRadius.all(Radius.circular(8.0)),
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            CupertinoDialogAction(
              child: Text(L10n.of(context).cancel),
              onPressed: () {
                Get.back();
              },
            ),
            CupertinoDialogAction(
              child: Text(L10n.of(context).ok),
              onPressed: () {
                // 返回数据
                Get.back(
                  result: choices[picker.selectedItem].copyWith(
                    note: note.text.oN,
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  /// 添加收藏 List形式
  Future<Favcat?> _showAddFavList(
    BuildContext context,
    List<Favcat> favList,
    TextEditingController note,
    ValueChanged<String> onChanged,
  ) async {
    final List<Widget> _favcatList = List<Widget>.from(
      favList
          .where((value) => value.favId != 'a')
          .map(
            (Favcat fav) => FavCatAddListItem(
              text: fav.favTitle,
              favcat: fav.favId,
              totNum: fav.totNum,
              onTap: () {
                // 返回数据
                Get.back(result: fav.copyWith(note: note.text.oN));
              },
            ),
          ),
    ).toList();

    logger.t(_favcatList.length);

    return showCupertinoDialog<Favcat?>(
      barrierDismissible: true,
      context: context,
      builder: (BuildContext context) {
        return CupertinoAlertDialog(
          title: GestureDetector(
            onLongPress: () {
              _ehSettingService.isFavPicker.value = true;
              showToast('切换样式');
            },
            child: Text(L10n.of(context).add_to_favorites),
          ),
          content: Container(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                ..._favcatList,
                CupertinoTextField(
                  controller: note,
                  onChanged: onChanged,
                  maxLines: null,
                  decoration: BoxDecoration(
                    color: ehTheme.favnoteTextFieldBackgroundColor,
                    borderRadius: const BorderRadius.all(Radius.circular(8.0)),
                  ),
                  placeholder: 'Favorites note',
                ).paddingOnly(top: 8.0),
              ],
            ),
          ),
          actions: <Widget>[
            CupertinoDialogAction(
              child: Text(L10n.of(context).cancel),
              onPressed: () {
                Get.back();
              },
            ),
          ],
        );
      },
    );
  }

  /// 点击收藏按钮处理
  Future<Favcat?> addFav(
    String gid,
    String token, {
    String oriFavcat = '',
    String oriFavnote = '',
  }) async {
    final String _lastFavcat = _ehSettingService.lastFavcat;

    // 添加到上次收藏夹
    if (oriFavcat.isEmpty &&
        _ehSettingService.isFavLongTap.value &&
        hasOnlineCategory(_lastFavcat)) {
      logger.t('添加到上次收藏夹');
      return addToLastFavcat(
        gid,
        token,
        _lastFavcat,
        oriFavcat: oriFavcat,
        oriFavnote: oriFavnote,
      );
    } else {
      // 手选收藏夹
      logger.t('手选收藏夹');
      return await selectToSave(gid, token, oriFavcat: oriFavcat);
    }
  }

  // 选择并收藏
  Future<Favcat?> selectToSave(
    String gid,
    String token, {
    String oriFavcat = '',
    VoidCallback? startLoading,
    GalleryProvider? gallery,
  }) async {
    final session = favoriteSession();
    final favList = _favoriteSelectorController.favcatList.toList();
    final note = TextEditingController();
    var edited = false;
    var selecting = true;
    var loaded = false;
    void onChanged(String _) => edited = true;
    if (favList.any((fav) => isNetworkFavoriteCategory(fav.favId))) {
      galleryGetFavorite(gid, token).then(
        (saved) {
          if (!selecting || edited || session != favoriteSession()) return;
          loaded = saved.favNote != null;
          note.text = saved.favNote ?? '';
        },
        onError: (Object _) {
          logger.w('Could not read favorites form');
        },
      );
    }

    final Favcat? result;
    try {
      result = _ehSettingService.isFavPicker.value
          ? await _showAddFavPicker(
              Get.context!,
              favList,
              note,
              onChanged,
              oriFavcat,
            )
          : await _showAddFavList(Get.context!, favList, note, onChanged);
    } finally {
      selecting = false;
    }
    if (result == null) return null;
    startLoading?.call();
    if (result.favId == 'l') {
      _localFavController.addLocalFav(
        gallery ?? Get.find<GalleryItemController>(tag: gid).galleryProvider,
      );
      _favoriteSelectorController.addAllFavList([]);
      final remote =
          session == favoriteSession() && isNetworkFavoriteCategory(oriFavcat)
          ? favList.firstWhereOrNull((fav) => fav.favId == oriFavcat)
          : null;
      publish(gid, remote?.favId ?? '', remote?.favTitle ?? '');
    } else {
      checkFavoriteSession(session);
      if (isNetworkFavoriteCategory(oriFavcat) && !edited && !loaded) {
        throw const FavoriteMutationException(
          FavoriteMutationFailure.unconfirmed,
        );
      }
      await _save(gid, token, oriFavcat, result, result.note ?? '');
    }
    return result;
  }

  bool hasOnlineCategory(String id) =>
      isNetworkFavoriteCategory(id) &&
      _favoriteSelectorController.favcatList.any((fav) => fav.favId == id);

  Future<void> _save(
    String gid,
    String token,
    String previous,
    Favcat? next,
    String note,
  ) async {
    final session = favoriteSession();
    final category = next?.favId ?? '';
    await galleryAddFavorite(
      gid,
      token,
      favcat: next?.favId ?? 'favdel',
      favnote: note,
    );
    checkFavoriteSession(session);
    if (next != null) _ehSettingService.lastFavcat = category;
    _favoriteSelectorController.moveFavorite(previous, category);
    publish(gid, category, next?.favTitle ?? '');
  }

  Future<Favcat> addToLastFavcat(
    String gid,
    String token,
    String lastFavcat, {
    String oriFavcat = '',
    String oriFavnote = '',
  }) async {
    final category = _favoriteSelectorController.favcatList.firstWhere(
      (fav) => fav.favId == lastFavcat && isNetworkFavoriteCategory(fav.favId),
    );
    await _save(gid, token, oriFavcat, category, oriFavnote);
    return category;
  }

  Future<void> delFav(String favcat, String gid, String token) async {
    if (isNetworkFavoriteCategory(favcat)) {
      await _save(gid, token, favcat, null, '');
    } else if (favcat == 'l') {
      _localFavController.removeFavByGid(gid);
      _favoriteSelectorController.addAllFavList([]);
      publish(gid, '', '');
    }
  }
}
