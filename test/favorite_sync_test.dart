import 'dart:async';

import 'package:dio/dio.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/controller/localfav_controller.dart';
import 'package:eros_fe/common/controller/mysql_controller.dart';
import 'package:eros_fe/common/controller/tag_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/controller/webdav_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/network/app_dio/http_transformer.dart';
import 'package:eros_fe/pages/controller/fav_controller.dart';
import 'package:eros_fe/pages/controller/favorite_sel_controller.dart';
import 'package:eros_fe/pages/tab/controller/default_tabview_controller.dart';
import 'package:eros_fe/pages/tab/controller/favorite/favorite_sublist_controller.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/pages/tab/fetch_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Empty extends GetxController
    implements MysqlController, WebdavController, TagController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Tabs extends GetxController implements TabHomeController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Search extends DefaultTabViewController {
  @override
  String get currToplist => '15';
  @override
  String get curFavcat => 'a';
  @override
  FetchListClient getFetchListClient(FetchParams params) =>
      _Client(params..galleryListType = GalleryListType.favorite, page('6'));
}

class _User extends UserController {
  @override
  int generation = 0;
  @override
  // Skip persistent profile and plugin initialization in host tests.
  // ignore: must_call_super
  void onInit() {}
}

class _Settings extends EhSettingService {
  @override
  // Skip persistent profile and plugin initialization in host tests.
  // ignore: must_call_super
  void onInit() {}
}

class _Local extends LocalFavController {
  @override
  // Skip persistent profile and plugin initialization in host tests.
  // ignore: must_call_super
  void onInit() {}
}

class _Selector extends FavoriteSelectorController {
  int refreshes = 0;
  @override
  Future<void> refreshCounts() async {
    refreshes++;
  }

  @override
  void moveFavorite(String previous, String next) =>
      fail('unexpected count delta');
  @override
  // Skip persistent profile and plugin initialization in host tests.
  // ignore: must_call_super
  void onInit() {}
  @override
  List<Favcat> get favcatList => const [Favcat(favId: '2', favTitle: 'Two')];
}

GalleryList page(String id) => GalleryList(
  gallerys: [GalleryProvider(gid: '42', favcat: id)],
);

class _Client extends FetchListClient {
  _Client(FetchParams params, this.result) : super(fetchParams: params);
  final GalleryList result;
  @override
  Future<GalleryList?> fetch() async => result;
}

class _List extends FavoriteSubListController {
  _List() {
    favcat = 'a';
  }
  GalleryList result = page('2');
  @override
  Future<GalleryList?> requestFavoriteResults(
    String category,
    bool refresh,
    CancelToken? token,
  ) async => result;
  @override
  FetchListClient getFetchListClient(FetchParams params) =>
      _Client(params, result);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GalleryCacheController cache;
  late LocalFavController local;
  const row = GalleryProvider(gid: '42', favcat: 'l', localFav: true);
  GalleryProvider current() => cache.resolveFavorite(row);

  setUp(() {
    Get.put(LocaleService());
    Get.put<EhSettingService>(_Settings());
    Get.put<UserController>(_User());
    Get.put<TagController>(_Empty());
    Get.put<WebdavController>(_Empty());
    Get.put<MysqlController>(_Empty());
    local = Get.put<LocalFavController>(_Local());
    local.loacalFavs.add(row);
    Get.put<FavoriteSelectorController>(_Selector());
    cache = Get.put(GalleryCacheController());
    Get.put(FavController());
  });
  tearDown(Get.reset);

  test('first load, next, previous and jump update the local row', () async {
    final list = _List();
    await list.fetchData();
    expect(current().favTitle, 'Two');
    list.result = page('3');
    await list.fetchMoreData();
    expect(current().favcat, '3');
    list.result = page('4');
    await list.fetchPrevData();
    expect(current().favcat, '4');
    list.result = page('5');
    await list.fetchDataFrom(page: 9);
    expect(current().favcat, '5');
    list.result = page('');
    await list.fetchData(refresh: true);
    expect(current().favcat, '5');
    list.result = page('1');
    cachedFavoriteResponse[list.result] = true;
    await list.fetchData();
    expect(current().favcat, '5');
  });

  test(
    'favorite search pagination uses the same membership ordering',
    () async {
      Get.put<TabHomeController>(_Tabs());
      final search = _Search()..cats = 0;
      await search.fetchMoreData();
      expect(current().favcat, '6');
    },
  );

  test(
    'detail refresh requests a snapshot instead of applying another delta',
    () {
      local.removeFavByGid('42');
      final selector = Get.find<FavoriteSelectorController>() as _Selector;
      final favorites = Get.find<FavController>();
      favorites.syncRefresh('42', '2', '', '', cache.beginFavoriteRead());
      expect(selector.refreshes, 1);
      expect(current().favcat, '');
      favorites.syncRefresh('42', '', '', '', cache.beginFavoriteRead());
      expect(selector.refreshes, 1);
    },
  );

  test('URL and stale metadata retain a newer list membership', () async {
    const url = GalleryProvider(gid: '42', token: 'token');
    final initial = cache.resolveFavorite(url);
    expect(initial.favcat, 'l');
    final detail = cache.beginFavoriteRead();
    final metadata = Completer<GalleryProvider>();
    final pending = metadata.future.then(
      (data) => cache.preserveFavorite(data, initial),
    );
    await _List().fetchData();
    expect(cache.favoriteVersion('42'), greaterThan(detail));
    metadata.complete(const GalleryProvider(gid: '42', filecount: '7'));
    final merged = await pending;
    expect(merged.filecount, '7');
    expect(merged.favcat, '2');
    expect(merged.localFav, isTrue);
    expect(cache.resolveFavorite(url).favcat, '2');
    expect(cache.preserveFavorite(row, url).favTitle, 'Two');
    expect(cache.preserveFavorite(row, initial).favcat, '2');
  });

  test('an unrelated mutation does not invalidate this gallery read', () async {
    final list = _List();
    final pending = list.fetchFavoritePage(
      list.cancelToken,
      () async => page('3'),
    );
    cache.updateFavorite('43', '1', 'One', false);
    await pending;
    expect(current().favcat, '3');
  });

  for (final newestFirst in [false, true]) {
    test('independent reads, newest first = $newestFirst', () async {
      final a = _List(), b = _List();
      final first = Completer<GalleryList>(), second = Completer<GalleryList>();
      final older = a.fetchFavoritePage(a.cancelToken, () => first.future);
      final newer = b.fetchFavoritePage(b.cancelToken, () => second.future);
      if (newestFirst) {
        second.complete(page('2'));
        await newer;
      }
      first.complete(page('1'));
      await older;
      if (!newestFirst) {
        second.complete(page('2'));
        await newer;
      }
      expect(current().favcat, '2');
    });
  }

  test(
    'cancellation, another session and confirmed removal fence old pages',
    () async {
      final list = _List();
      Future<GalleryList?> start() =>
          list.fetchFavoritePage(list.cancelToken, () async => page('1'));
      final cancelled = start();
      list.cancelToken!.cancel();
      expect(await cancelled, isNull);
      list.cancelToken = CancelToken();
      final oldSession = start();
      (Get.find<UserController>() as _User).generation++;
      expect(await oldSession, isNull);
      final pending = start();
      local.removeFavByGid('42');
      cache.updateFavorite('42', '', '', false);
      await pending;
      expect(current().favcat, '');
      expect(current().localFav, isFalse);
    },
  );

  test('legacy local records never supply an unconfirmed network category', () {
    for (final value in [null, '', '2']) {
      final legacy = GalleryProvider(gid: '42', favcat: value);
      expect(LocalFavController.localRecord(legacy).favcat, 'l');
      expect(cache.resolveFavorite(legacy).localFav, isTrue);
      expect(cache.resolveFavorite(legacy).favcat, 'l');
    }
  });
}
