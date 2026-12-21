import 'dart:async';
import 'dart:convert';

import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/controller/localfav_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/const/const.dart' show EHConst;
import 'package:eros_fe/const/theme_colors.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/main.dart' as app;
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/pages/controller/favorite_sel_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_fav_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/gallery/gallery_repository.dart';
import 'package:eros_fe/pages/gallery/view/gallery_favcat.dart';
import 'package:eros_fe/pages/item/controller/galleryitem_controller.dart';
import 'package:eros_fe/pages/item/gallery_item.dart' show GalleryItemWidget;
import 'package:eros_fe/pages/item/gallery_item_flow.dart' show GalleryItemFlow;
import 'package:eros_fe/pages/item/gallery_item_flow_large.dart' show GalleryItemFlowLarge;
import 'package:eros_fe/pages/item/gallery_item_grid.dart' show GalleryItemGrid;
import 'package:eros_fe/pages/item/gallery_item_simple.dart' show GalleryItemSimpleWidget;
import 'package:eros_fe/pages/tab/controller/search_page_controller.dart';
import 'package:eros_fe/pages/tab/controller/favorite/favorite_sublist_controller.dart';
import 'package:eros_fe/pages/tab/view/home_page_large.dart';
import 'package:eros_fe/route/navigator_util.dart';
import 'package:eros_fe/widget/image/eh_cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:integration_test/integration_test.dart';
import 'package:oktoast/oktoast.dart';

import '../test/fixtures/favorite_server.dart';
import 'fixtures/ios_mlkit_images.dart';

void main() {
  // Navigator cancels the held pointer when the long press opens a dialog.
  // Let the live binding deliver that cancellation to the recognizer.
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.shouldPropagateDevicePointerEvents = true;

  testWidgets('iPad gallery confirms favorite changes before updating UI', (
    tester,
  ) async {
    final server = await FavoriteServer.start();
    addTearDown(server.close);
    final previousConfig = globalDioConfig;
    globalDioConfig = server.config;
    addTearDown(() => globalDioConfig = previousConfig);
    await app.main();

    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (finder.evaluate().isNotEmpty) {
          return;
        }
      }
      expect(finder, findsWidgets);
    }

    await waitFor(find.byType(TabHomeLarge));
    globalDioConfig = server.config;
    final user = Get.find<UserController>();
    final previousUser = user.user;
    // A test-only identity for the loopback server. No login or profile write.
    user.user = previousUser.value
        .copyWith(
          memberId: '123'.oN,
          passHash: '0123456789abcdef0123456789abcdef'.oN,
        )
        .obs;
    addTearDown(() => user.user = previousUser);
    final settings = Get.find<EhSettingService>();
    final selector = Get.find<FavoriteSelectorController>();
    final original = (
      settings.isFavLongTap.value,
      settings.isFavPicker.value,
      settings.lastFavcat,
    );
    addTearDown(() {
      settings.isFavLongTap.value = original.$1;
      settings.isFavPicker.value = original.$2;
      settings.lastFavcat = original.$3;
    });
    final gallery = await _seedGallery();
    server.cover = gallery.imgUrl;
    GalleryItemController.bindToCard(gallery);
    expect(Get.find<GalleryItemController>(tag: gallery.gid).favCat, isEmpty);
    GalleryItemController.bindToCard(
      gallery.copyWith(favcat: '2'.oN, favTitle: 'Category 2'.oN),
    );
    expect(Get.find<GalleryItemController>(tag: gallery.gid).favCat, '2');
    GalleryItemController.bindToCard(gallery);
    expect(Get.find<GalleryItemController>(tag: gallery.gid).favCat, isEmpty);
    NavigatorUtil.goGalleryPage(galleryProvider: gallery);
    final button = find.byType(GalleryFavButton);
    await waitFor(button);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.ensureVisible(button);
    expect(tester.takeException(), isNull);
    final controller = Get.find<GalleryFavController>(tag: gallery.gid);
    Map<String, int?> counts() => {
      for (final fav in selector.favcatList) fav.favId: fav.totNum,
    };

    final before = counts();
    var card = Get.find<GalleryItemController>(tag: gallery.gid);
    final cache = Get.find<GalleryCacheController>();
    cache.setGalleryProviderCache(gallery.gid, gallery);
    final staleRequest = selector.beginCategoryRequest();
    final staleCategories = selector.favcatList.toList();
    final emptyHeart = find.descendant(
      of: button,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is FaIcon && widget.icon == FontAwesomeIcons.heart.data,
      ),
    );
    final filledHeart = find.descendant(
      of: button,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is FaIcon && widget.icon == FontAwesomeIcons.solidHeart.data,
      ),
    );
    final failureToast = find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          (widget.data == L10n.current.favorite_update_failed ||
              widget.data == L10n.current.favorite_rejected),
    );
    Future<void> clearFailureToast() async {
      dismissAllToast();
      await tester.pumpAndSettle();
      expect(failureToast, findsNothing);
    }

    settings.isFavLongTap.value = true;
    settings.lastFavcat = '0';
    for (final mode in [FavoriteWrite.disconnect, FavoriteWrite.reject]) {
      server.response = mode;
      await tester.tap(button);
      await waitFor(failureToast);
      expect(controller.isLoading, isFalse);
      expect(emptyHeart, findsOneWidget);
      expect(counts(), before);
      expect(settings.lastFavcat, '0');
      expect(server.category, isNull);
      await clearFailureToast();
    }

    server.response = FavoriteWrite.accept;
    await tester.tap(button);
    await waitFor(filledHeart);
    expect(controller.favcat, '0');
    expect(server.category, '0');
    selector.applyCategoryResponse(staleRequest, staleCategories);
    expect(counts()['0'], (before['0'] ?? 0) + 1);
    expect(counts()['a'], (before['a'] ?? 0) + 1);
    expect(card.favCat, '0');
    expect(cache.getGalleryProviderCache(gallery.gid)?.favcat, '0');

    settings.isFavPicker.value = true;
    Future<void> chooseCategory({bool edit = false}) async {
      final release = Completer<void>();
      if (edit) server.beforePopup = () => release.future;
      final reads = server.reads;
      await waitFor(filledHeart.hitTestable());
      expect(controller.isLoading, isFalse);
      await tester.longPress(filledHeart);
      final picker = find.byType(CupertinoPicker).hitTestable();
      await waitFor(picker);
      final scroller = tester.widget<CupertinoPicker>(picker).scrollController!;
      scroller.jumpToItem(2);
      await tester.pump();
      if (edit) {
        final field = find.descendant(
          of: find.byType(CupertinoAlertDialog),
          matching: find.byType(CupertinoTextField),
        );
        final input = tester.widget<CupertinoTextField>(field);
        input.controller!.text = 'edited';
        input.onChanged!('edited');
        input.controller!.clear();
        input.onChanged!('');
        release.complete();
        server.beforePopup = null;
      }
      for (var i = 0; i < 40 && server.reads == reads; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 350));
      expect(scroller.selectedItem, 2);
      final confirm = find.text(L10n.current.ok).hitTestable();
      await waitFor(confirm);
      await tester.tap(confirm);
    }

    server.response = FavoriteWrite.reject;
    final afterAdd = counts();
    await chooseCategory();
    await waitFor(failureToast);
    expect(server.writes.last['favcat'], '2');
    expect(controller.favcat, '0');
    expect(counts(), afterAdd);
    expect(server.category, '0');
    await clearFailureToast();

    server.response = FavoriteWrite.accept;
    server.note = 'do not restore';
    await chooseCategory(edit: true);
    await waitFor(filledHeart);
    expect(server.writes.last['favcat'], '2');
    expect(controller.favcat, '2');
    expect(server.note, '');
    expect(card.favCat, '2');
    expect(settings.lastFavcat, '2');
    expect(server.category, '2');
    expect(counts()['0'], (afterAdd['0'] ?? 0) - 1);
    expect(counts()['2'], (afterAdd['2'] ?? 0) + 1);

    server.response = FavoriteWrite.reject;
    final afterMove = counts();
    await tester.tap(button);
    await waitFor(failureToast);
    expect(filledHeart, findsOneWidget);
    expect(counts(), afterMove);
    expect(server.category, '2');
    await clearFailureToast();

    server.response = FavoriteWrite.accept;
    await tester.tap(button);
    await waitFor(emptyHeart);
    expect(server.category, isNull);
    expect(counts()['2'], (afterMove['2'] ?? 0) - 1);

    settings.isFavLongTap.value = false;
    settings.isFavPicker.value = false;
    await tester.tap(button);
    final category = find
        .byWidgetPredicate(
          (widget) => widget is FavCatAddListItem && widget.favcat == '1',
        )
        .hitTestable();
    await waitFor(category);
    await tester.tap(category);
    await waitFor(filledHeart);
    expect(controller.favcat, '1');
    expect(server.category, '1');
    await tester.tap(button);
    await waitFor(emptyHeart);
    expect(server.category, isNull);

    var writeCount = server.writes.length;
    await tester.tap(button);
    final local = find.text(L10n.current.local_favorite);
    await waitFor(local);
    await tester.tap(local.last);
    await waitFor(filledHeart);
    expect(controller.favcat, 'l');
    expect(server.writes.length, writeCount);
    expect(counts()['l'], (before['l'] ?? 0) + 1);
    await tester.longPress(filledHeart);
    await waitFor(category);
    await tester.tap(category);
    await waitFor(filledHeart);
    expect(controller.favcat, '1');
    expect(counts()['l'], (before['l'] ?? 0) + 1);
    final localRow = Get.find<LocalFavController>().loacalFavs.firstWhere(
      (row) => row.gid == gallery.gid,
    );
    expect(localRow.favcat, 'l');
    GalleryItemController.bindToCard(localRow);
    expect(card.favCat, '1');
    expect(card.galleryProvider.localFav, isTrue);
    await Get.delete<GalleryItemController>(tag: gallery.gid, force: true);
    GalleryItemController.bindToCard(localRow.clone());
    card = Get.find<GalleryItemController>(tag: gallery.gid);
    expect(card.favCat, '1');
    card.onLongPress();
    final remove = find.text(L10n.current.remove_from_favorites);
    await waitFor(remove);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(remove.last);
    for (var i = 0; i < 50 && controller.favcat != 'l'; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 500));
    await waitFor(filledHeart);
    expect(server.writes.last['favcat'], 'favdel');
    expect(counts()['l'], (before['l'] ?? 0) + 1);
    expect(counts()['a'], before['a']);
    GalleryItemController.bindToCard(gallery);
    expect(controller.favcat, 'l');
    expect(card.favCat, 'l');
    expect(server.category, isNull);
    expect(server.writes.length, writeCount + 2);
    // Website changes must win before any detail refresh.
    server.listGid = gallery.gid;
    final online = FavoriteSubListController()..favcat = 'a';
    final legacy = gallery.copyWith(favcat: '8'.oN, localFav: false.oN);
    final cold = GalleryCacheController();
    expect(cold.resolveFavorite(legacy).favcat, 'l');
    expect(cold.resolveFavorite(legacy).localFav, isTrue);
    final search = SearchPageController()
      ..searchType = SearchType.favorite
      ..searchText = 'Test';
    final layouts = <Widget>[
      GalleryItemWidget(tabTag: 'normal', galleryProvider: gallery),
      GalleryItemSimpleWidget(tabTag: 'simple', galleryProvider: gallery),
      GalleryItemGrid(tabTag: 'grid', galleryProvider: gallery),
      GalleryItemFlow(tabTag: 'flow', galleryProvider: gallery),
      GalleryItemFlowLarge(tabTag: 'large', galleryProvider: gallery),
    ];
    // Match the real grid constraints and keep the five cards separate.
    final overlay = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: Align(
          alignment: Alignment.topLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: 950,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 400,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [layouts[0], layouts[1]],
                    ),
                  ),
                  SizedBox(
                    width: EHConst.gridMaxCrossAxisExtent,
                    child: AspectRatio(
                      aspectRatio: EHConst.gridChildAspectRatio,
                      child: layouts[2],
                    ),
                  ),
                  SizedBox(width: 200, child: layouts[3]),
                  SizedBox(width: 200, child: layouts[4]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(tester.element(button), rootOverlay: true).insert(overlay);
    addTearDown(() {
      if (overlay.mounted) overlay.remove();
    });
    Future<void> checkHearts(String? id) async {
      await tester.pump(const Duration(milliseconds: 150));
      for (final layout in layouts) {
        final hearts = find.descendant(of: find.byWidget(layout),
          matching: find.byWidgetPredicate((w) =>
              w is FaIcon && w.icon == FontAwesomeIcons.solidHeart.data));
        expect(hearts, id == null ? findsNothing : findsOneWidget,
            reason: '${layout.runtimeType} category $id');
        if (id != null) {
          expect(tester.widget<FaIcon>(hearts).color, ThemeColors.favColor[id]);
        }
      }
      expect(tester.takeException(), isNull);
      debugPrint('FR1 five layouts category=$id PASS');
    }
    await checkHearts('l');
    final lastCategory = settings.lastFavcat;
    card.onLongPress();
    await waitFor(remove);
    await tester.pump(const Duration(milliseconds: 500));
    for (final (id, load) in <(String, Future<GalleryList?> Function())>[
      ('2', () => online.fetchData()),
      ('1', () => search.fetchData(refresh: true)),
      ('2', () => online.fetchData(refresh: true)),
      ('1', online.fetchMoreData),
      ('2', online.fetchPrevData),
      ('1', () => online.fetchDataFrom(page: 1)),
    ]) {
      server.category = id;
      final response = await load();
      final fresh = response!.gallerys!.single;
      expect(fresh.favcat, id);
      await checkHearts(id);
      GalleryItemController.bindToCard(fresh);
      expect(card.favCat, id);
      GalleryItemController.bindToCard(localRow.clone());
      expect(card.favCat, id);
      expect(controller.favcat, id);
      expect(counts()['a'], 10);
      expect(settings.lastFavcat, lastCategory);
      expect(server.writes.length, writeCount + 2);
    }
    for (final newerFirst in [false, true]) {
      final other = FavoriteSubListController()..favcat = 'a';
      final a = Completer<GalleryList>(), b = Completer<GalleryList>();
      final older = online.fetchFavoritePage(online.cancelToken, () => a.future);
      final newer = other.fetchFavoritePage(other.cancelToken, () => b.future);
      GalleryList row(String id) => GalleryList(gallerys: [
        gallery.copyWith(favcat: id.oN, favTitle: ''.oN),
      ]);
      if (newerFirst) {
        b.complete(row('1'));
        await newer;
      }
      a.complete(row('2'));
      await older;
      if (!newerFirst) {
        b.complete(row('1'));
        await newer;
      }
      expect(card.favCat, '1');
      expect(card.galleryProvider.favTitle, 'Category 1');
      expect(controller.favcat, '1');
    }
    debugPrint('FR1 search, pages, legacy, ordered reads and title PASS');
    // The menu was opened for local removal. Its target changed in flight.
    await tester.tap(remove.last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(server.writes.length, writeCount + 2);
    expect(counts()['l'], (before['l'] ?? 0) + 1);
    expect(card.favCat, '1');
    card.onLongPress();
    await waitFor(remove);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(remove.last);
    for (var i = 0; i < 50 && controller.favcat != 'l'; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 500));
    expect(server.writes.length, writeCount + 3);
    expect(server.writes.last['favcat'], 'favdel');
    expect(card.favCat, 'l');
    expect(counts()['a'], 9);
    expect(counts()['l'], (before['l'] ?? 0) + 1);
    server.listGid = null;
    writeCount = server.writes.length;
    await tester.tap(button);
    await waitFor(emptyHeart);
    expect(server.writes.length, writeCount);
    expect(tester.takeException(), isNull);

    GalleryItemController.bindToCard(localRow.clone());
    expect(card.isFav, isFalse);
    await checkHearts(null);
    overlay.remove();
    await tester.pump();
    debugPrint('FR1 menu and deletion PASS');
    expect(card.favCat, isEmpty);
    final detail = Get.find<GalleryPageController>(tag: gallery.gid);
    settings.lastFavcat = '9';
    Future<void> expectTotals(int two, int one) async {
      for (var i = 0; i < 50 && (counts()['2'] != two || counts()['1'] != one); i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(counts()['2'], two);
      expect(counts()['1'], one);
      expect(counts()['a'], two + one);
      expect(settings.lastFavcat, '9');
    }

    server.category = '2';
    await selector.refreshCounts();
    await expectTotals(10, 0);
    await detail.handOnRefresh();
    await expectTotals(10, 0);
    await waitFor(filledHeart);
    expect(controller.favcat, '2');
    expect(settings.lastFavcat, '9');
    expect(card.favCat, '2');
    expect(cache.getGalleryProviderCache(gallery.gid)?.favcat, '2');
    server.failCounts = true;
    await selector.refreshCounts();
    await expectTotals(10, 0);
    server.failCounts = false;
    final pendingCounts = selector.beginCategoryRequest();
    final oldCounts = selector.favcatList.toList();
    server.category = '1';
    await detail.handOnRefresh();
    await expectTotals(9, 1);
    selector.applyCategoryResponse(pendingCounts, oldCounts);
    await expectTotals(9, 1);
    expect(card.favCat, '1');
    server.category = '2';
    await detail.handOnRefresh();
    await expectTotals(10, 0);
    server.category = null;
    await selector.refreshCounts();
    await expectTotals(9, 0);
    await detail.handOnRefresh();
    await waitFor(emptyHeart);
    expect(controller.favcat, isEmpty);
    expect(card.favCat, isEmpty);
    expect(cache.getGalleryProviderCache(gallery.gid)?.favcat, isEmpty);
    await expectTotals(9, 0);
    expect(server.writes.length, writeCount);
    expect(tester.takeException(), isNull);

    // Hold an empty detail response across a write from the other entry.
    final releaseDetail = Completer<void>();
    final started = Completer<void>();
    server.beforeDetail = () {
      server.beforeDetail = null;
      started.complete();
      return releaseDetail.future;
    };
    final pending = detail.handOnRefresh();
    await started.future.timeout(const Duration(seconds: 5));
    await controller.favController.addToLastFavcat(
      gallery.gid!,
      gallery.token!,
      '3',
    );
    releaseDetail.complete();
    await pending;
    await waitFor(filledHeart);
    expect(controller.favcat, '3');
    expect(card.favCat, '3');
    expect(cache.getGalleryProviderCache(gallery.gid)?.favcat, '3');
    expect(
      cache.getGalleryPageState(gallery.gid!)?.galleryProvider?.favcat,
      '3',
    );

    // Unknown icons must not overwrite the verified category.
    server.unknownIcon = true;
    await detail.handOnRefresh();
    expect(controller.favcat, '3');
    expect(card.favCat, '3');
    expect(cache.getGalleryProviderCache(gallery.gid)?.favcat, '3');
    server.unknownIcon = false;

    Get.back<void>(id: 2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(button, findsNothing);
    NavigatorUtil.goGalleryPage(galleryProvider: gallery);
    await waitFor(filledHeart);
    await tester.pump(const Duration(milliseconds: 700));
    expect(Get.find<GalleryFavController>(tag: gallery.gid).favcat, '3');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await waitFor(emptyHeart);
    expect(server.category, isNull);
    expect(server.writes.length, writeCount + 2);
    expect(counts()['a'], 9);

    Get.back<void>(id: 2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(button, findsNothing);
    expect(tester.takeException(), isNull);
    debugPrint(
      'IOS_FAVORITE button, category, count and server assertions PASS',
    );
  });
}

Future<GalleryProvider> _seedGallery() async {
  const gid = '950000005';
  const token = 'favoritefixture';
  const cover = 'https://fixture.invalid/favorite-cover.png';
  const image = GalleryImage(
    ser: 0,
    gid: gid,
    token: token,
    thumbUrl: cover,
    imageUrl: cover,
    thumbWidth: 264,
    thumbHeight: 264,
    href: 'https://fixture.invalid/s/favorite/1',
  );
  await imageCacheManager().putFile(
    cover,
    base64Decode(qrPngBase64),
    fileExtension: 'png',
    maxAge: const Duration(days: 1),
  );
  const gallery = GalleryProvider(
    gid: gid,
    token: token,
    url: '/g/$gid/$token/',
    imgUrl: cover,
    imgUrlL: cover,
    imgWidth: 264,
    imgHeight: 264,
    englishTitle: 'Favorite test gallery',
    japaneseTitle: '',
    category: 'misc',
    uploader: 'Test',
    posted: '2026-01-01 00:00',
    postTime: '2026-01-01 00:00',
    language: 'English',
    filecount: '1',
    rating: 4,
    ratingCount: '1',
    torrentcount: '0',
    filesize: 1048576,
    filesizeText: '1.00 MiB',
    visible: 'Yes',
    favoritedCount: '0',
    tagGroup: [],
    galleryComment: [],
    galleryImages: [image],
    chapter: [],
  );
  Get.find<GalleryCacheController>().addGalleryPageState(
    GalleryPageState()
      ..galleryRepository = GalleryRepository(item: gallery)
      ..galleryProvider = gallery
      ..firstPageImage = [image]
      ..images.add(image)
      ..enableRead = true
      ..currentImagePage = 0,
  );
  return gallery;
}
