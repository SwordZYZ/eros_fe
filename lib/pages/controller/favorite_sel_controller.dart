import 'package:eros_fe/common/controller/localfav_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/tab/fetch_list.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class FavoriteSelectorController extends GetxController
    with StateMixin<List<Favcat>> {
  FavoriteSelectorController();

  final UserController userController = Get.find();

  final _favcatList = <Favcat>[].obs;
  int _categoryRequest = 0;
  int _appliedCategoryRequest = 0;

  List<Favcat> get favcatList => userController.isLogin
      ? _favcatList.value
      : [
          Favcat(
              favTitle: L10n.current.local_favorite,
              favId: 'l',
              totNum: _localFavController.loacalFavs.length)
        ];

  final LocalFavController _localFavController = Get.find();

  int get _allNetworkFavcatCount {
    int _totnum = 0;
    for (final Favcat favcat in _favcatList) {
      if (favcat.favId != 'a' && favcat.favId != 'l') {
        _totnum += favcat.totNum ?? 0;
      }
    }
    return _totnum;
  }

  @override
  void onInit() {
    super.onInit();
    _initFavItemBeans();
    change(_favcatList, status: RxStatus.success());

    final request = beginCategoryRequest();
    _fetchFavCatList().then((List<Favcat> value) {
      applyCategoryResponse(request, value);
    }, onError: (err) {
      if (!isClosed && request == _categoryRequest) {
        change(null, status: RxStatus.error('$err'));
      }
    });

    ever<List<Favcat>>(_favcatList, (value) {
      Global.profile = Global.profile
          .copyWith(user: Global.profile.user.copyWith(favcat: value.oN));
      Global.saveProfile();
    });
  }

  FavoriteSession? _categorySession;

  int beginCategoryRequest() {
    final session = favoriteSession();
    if (session != _categorySession) {
      _appliedCategoryRequest = _categoryRequest;
      _categorySession = session;
    }
    return ++_categoryRequest;
  }

  void applyCategoryResponse(int request, List<Favcat> categories) {
    if (isClosed ||
        _categorySession != favoriteSession() ||
        request <= _appliedCategoryRequest) {
      return;
    }
    if (categories.isNotEmpty) {
      _appliedCategoryRequest = request;
    }
    addAllFavList(categories);
  }

  Future<void> refreshCounts() async {
    final request = beginCategoryRequest();
    try {
      final categories = await _fetchFavCatList();
      applyCategoryResponse(request, categories);
    } catch (_) {
      // Preserve the last snapshot. A detail response cannot tell us totals.
      logger.w('Could not refresh favorite counts');
    }
  }

  void moveFavorite(String previous, String next) {
    if (previous == next) return;
    if (previous != 'l' && previous.isNotEmpty) decrease(previous);
    if (next != 'l' && next.isNotEmpty) increase(next);
  }

  void increase(String favId) => _adjust(favId, 1);

  void decrease(String favId) => _adjust(favId, -1);

  void _adjust(String id, int delta) {
    final index = _favcatList.indexWhere((fav) => fav.favId == id);
    if (index < 0 || id == 'a') return;
    final fav = _favcatList[index];
    final count = (fav.totNum ?? 0) + delta;
    _appliedCategoryRequest = ++_categoryRequest;
    addAllFavList([fav.copyWith(totNum: (count < 0 ? 0 : count).oN)]);
  }

  void addAllFavList(List<Favcat> list, {bool isUpdate = true}) {
    for (final fav in list) {
      final _index =
          _favcatList.indexWhere((element) => element.favId == fav.favId);
      if (_index > -1) {
        _favcatList[_index] = fav;
      }
    }

    final _indexAll = _favcatList.indexWhere((element) => element.favId == 'a');
    if (_indexAll > -1) {
      _favcatList[_indexAll] =
          _favcatList[_indexAll].copyWith(totNum: _allNetworkFavcatCount.oN);
    }

    final _indexLocal =
        _favcatList.indexWhere((element) => element.favId == 'l');
    if (_indexLocal > -1) {
      _favcatList[_indexLocal] = _favcatList[_indexLocal]
          .copyWith(totNum: _localFavController.loacalFavs.length.oN);
    }

    if (isUpdate) {
      // logger.t(
      //     '_favcatList isUpdate  \n${_favcatList.map((e) => jsonEncode(e)).join('\n')}');
      change(_favcatList, status: RxStatus.success());
    }
  }

  Future<List<Favcat>> _fetchFavCatList() async {
    final rult = await getGallery(
      favcat: 'a',
      refresh: true,
      galleryListType: GalleryListType.favorite,
    );
    return rult?.favList ?? [];
  }

  void _initFavItemBeans() {
    final List<Favcat> favListFromSP = EHUtils.getFavListFromProfile();
    if (favListFromSP.isNotEmpty) {
      _favcatList.clear();
      _favcatList.addAll(favListFromSP);
      logger.t('_initFavItemBeans from sp');
    } else {
      _favcatList.clear();
      for (final Map<String, String> catmap in EHConst.favList) {
        final String favTitle = catmap['desc'] ?? '';
        final String favId = catmap['favcat'] ?? '';

        _favcatList.add(
          Favcat(favTitle: favTitle, favId: favId, totNum: 0),
        );
      }

      logger.t('_initFavItemBeans new');
    }

    if (!_favcatList.any((element) => element.favId == 'a')) {
      _favcatList.insert(
          0,
          Favcat(
              favTitle: L10n.current.all_Favorites,
              favId: 'a',
              totNum: _allNetworkFavcatCount));
    }
    if (!_favcatList.any((element) => element.favId == 'l')) {
      _favcatList.add(Favcat(
          favTitle: L10n.current.local_favorite,
          favId: 'l',
          totNum: _localFavController.loacalFavs.length));
    }
  }
}

class FavSelectorItemController extends GetxController {
  Rx<Color?> colorTap = const Color.fromARGB(0, 0, 0, 0).obs;

  void updateNormalColor() {
    colorTap.value = Colors.transparent;
  }

  void updatePressedColor() {
    colorTap.value = CupertinoDynamicColor.resolve(
        CupertinoColors.systemGrey4, Get.context!);
  }
}
