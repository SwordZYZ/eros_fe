import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:eros_fe/common/controller/advance_search_controller.dart';
import 'package:eros_fe/common/controller/archiver_download_controller.dart';
import 'package:eros_fe/common/controller/avatar_controller.dart';
import 'package:eros_fe/common/controller/block_controller.dart';
import 'package:eros_fe/common/controller/download_controller.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/controller/history_controller.dart';
import 'package:eros_fe/common/controller/localfav_controller.dart';
import 'package:eros_fe/common/controller/quicksearch_controller.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/main.dart' as app;
import 'package:eros_fe/pages/gallery/controller/comment_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_fav_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/gallery/gallery_repository.dart';
import 'package:eros_fe/pages/gallery/view/add_tags_page.dart';
import 'package:eros_fe/pages/gallery/view/all_thumbnails_page.dart';
import 'package:eros_fe/pages/gallery/view/gallery_info_page.dart';
import 'package:eros_fe/pages/gallery/view/comment_page.dart';
import 'package:eros_fe/pages/gallery/view/gallery_widget.dart';
import 'package:eros_fe/pages/gallery/view/sliver/gallery_page.dart';
import 'package:eros_fe/pages/gallery/view/sliver/header_sliver.dart';
import 'package:eros_fe/pages/gallery/view/sliver/slivers.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/pages/image_view/view/view_page.dart';
import 'package:eros_fe/pages/controller/favorite_sel_controller.dart';
import 'package:eros_fe/pages/item/gallery_item.dart';
import 'package:eros_fe/pages/item/gallery_item_flow_large.dart';
import 'package:eros_fe/pages/setting/search_setting_page.dart';
import 'package:eros_fe/pages/tab/controller/download_view_controller.dart';
import 'package:eros_fe/pages/tab/controller/enum.dart' show PageState;
import 'package:eros_fe/pages/tab/controller/favorite/favorite_sublist_controller.dart';
import 'package:eros_fe/pages/tab/controller/group/custom_sublist_controller.dart';
import 'package:eros_fe/pages/tab/controller/group/custom_tabbar_controller.dart';
import 'package:eros_fe/pages/tab/controller/search_page_controller.dart';
import 'package:eros_fe/pages/tab/controller/search_image_controller.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/pages/tab/controller/toplist_controller.dart';
import 'package:eros_fe/pages/tab/fetch_list.dart'
    show FetchListClient, FetchParams, GalleryListType, PageType;
import 'package:eros_fe/pages/tab/view/download_page.dart';
import 'package:eros_fe/pages/tab/view/empty.dart';
import 'package:eros_fe/pages/tab/view/history_page.dart';
import 'package:eros_fe/pages/tab/view/list/gallery_viewport_center.dart';
import 'package:eros_fe/pages/tab/view/list/tab_base.dart';
import 'package:eros_fe/pages/tab/view/home_page_large.dart';
import 'package:eros_fe/pages/tab/view/quick_search_page.dart';
import 'package:eros_fe/pages/tab/view/resizable_split_view.dart';
import 'package:eros_fe/pages/tab/view/search_page.dart';
import 'package:eros_fe/pages/tab/view/tabbar/custom_profile_setting_page.dart';
import 'package:eros_fe/pages/tab/view/tabbar/custom_profiles_page.dart';
import 'package:eros_fe/pages/tab/view/tabbar/custom_tabbar_page.dart';
import 'package:eros_fe/route/left_pane_navigator.dart';
import 'package:eros_fe/route/right_pane_navigator.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:eros_fe/store/db/entity/tag_translat.dart';
import 'package:eros_fe/widget/cupertino/scroll_to_top_title.dart';
import 'package:eros_fe/widget/cupertino/window_aware_toolbar.dart';
import 'package:eros_fe/widget/cupertino/window_control_insets.dart';
import 'package:eros_fe/widget/image/eh_cached_network_image.dart' show imageCacheManager;
import 'package:eros_fe/widget/link_scroll_bar.dart';
import 'package:eros_fe/widget/rating_bar.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/scheduler.dart' as scheduler show timeDilation;
import 'package:flutter/services.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:html/parser.dart' as html;
import 'package:integration_test/integration_test.dart';
import 'package:keframe/keframe.dart';

import 'package:waterfall_flow/waterfall_flow.dart';

import 'fixtures/ios_mlkit_images.dart';

const _profileId = 'ipad-gallery-back-fixture';
const _coverUrl = 'https://fixture.invalid/ipad-gallery-back.png';
const _coldNarrow = bool.fromEnvironment('IOS_IPAD_GROUP_COLD_NARROW');
const _groupResize = bool.fromEnvironment('IOS_IPAD_GROUP_RESIZE');
const _rightPaneFlow = bool.fromEnvironment('IOS_IPAD_RIGHT_PANE_FLOW');
const _detailTitles = bool.fromEnvironment('IOS_IPAD_DETAIL_TITLES');
const _phoneLandscapeTitles = bool.fromEnvironment(
  'IOS_IPHONE_LANDSCAPE_DETAIL_TITLES',
);
const _blockedPagination = bool.fromEnvironment(
  'IOS_BLOCKED_GALLERY_PAGINATION',
);
const _returnCase = String.fromEnvironment('IOS_RETURN_CASE');
const _toolbarPilot = bool.fromEnvironment('IOS_IPAD_TOOLBAR_PILOT');
const _labelOrigins = bool.fromEnvironment('IOS_BACK_LABEL_ORIGINS');
const _resizeCenter = bool.fromEnvironment('IOS_GALLERY_RESIZE_CENTER');
const _resizeLargeWaterfall = bool.fromEnvironment(
  'IOS_GALLERY_RESIZE_LARGE_WATERFALL',
);
const _blockedTitle = 'ブロック対象のページ';

class _OfflineAvatar extends AvatarController {
  @override
  Future<User?> getUser(String userId) async => null;
}

class _OfflineQuickSearch extends QuickSearchController {
  @override
  Future<void> syncQuickSearch() async {}
}

class _FixtureTopList extends TopListViewController {
  _FixtureTopList(this.items);

  final List<GalleryProvider> items;

  @override
  Future<void> firstLoad() async => change(items, status: RxStatus.success());
}

class _FixtureList extends CustomSubListController {
  _FixtureList(this.items, {String profileId = _profileId})
    : super(profileUuid: profileId);

  final List<GalleryProvider> items;
  static final firstLoads = <String, int>{};

  @override
  Future<void> firstLoad() async {
    firstLoads.update(profileUuid, (count) => count + 1, ifAbsent: () => 1);
    change(items, status: RxStatus.success());
  }
}

class _PagedFixtureList extends _FixtureList {
  _PagedFixtureList(List<GalleryProvider> galleries)
    : secondPage = galleries[20].copyWith(japaneseTitle: _blockedTitle.oN),
      lastPage = galleries.last,
      super([
        for (final gallery in galleries.take(20))
          gallery.copyWith(japaneseTitle: (null as String?).oN),
      ]);

  final GalleryProvider secondPage;
  final GalleryProvider lastPage;
  final requests = <String>[];

  @override
  Future<void> firstLoad() async {
    canLoadMore = true;
    nextGid = 'page-2';
    await super.firstLoad();
  }

  @override
  Future<GalleryList?> fetchMoreData() async {
    requests.add(next);
    return switch (next) {
      'page-2' => GalleryList(gallerys: [secondPage], nextGid: 'page-3'),
      'page-3' => GalleryList(gallerys: [lastPage]),
      _ => throw StateError('Unexpected cursor: $next'),
    };
  }
}

class _OfflineGalleryCache extends GalleryCacheController {
  @override
  Future<GalleryCache?> getRemote(String gid) async => null;
}

class _GalleryDetailFixture extends GalleryPageController {
  _GalleryDetailFixture({
    required super.routeGid,
    super.routeScoped,
    this.metadata,
  });

  final GalleryProvider? metadata;
  final requests = <Completer<GalleryProvider?>>[];

  @override
  Future<GalleryProvider> fetchGalleryMetadata(
    GalleryProvider gallery, {
    required bool refresh,
  }) async =>
      metadata ?? await super.fetchGalleryMetadata(gallery, refresh: refresh);

  @override
  Future<GalleryProvider?> fetchGalleryDetail({
    required String url,
    required bool refresh,
  }) {
    final response = Completer<GalleryProvider?>();
    requests.add(response);
    return response.future;
  }
}

class _PagingFixtureSearch extends SearchPageController {
  _PagingFixtureSearch() : super(repository: const SearchRepository(searchType: SearchType.favorite));

  late Completer<GalleryImage?> imageResponse;
  @override
  Future<GalleryImage?> resolveGalleryImage(String url) => imageResponse.future;

  late GalleryList jumpResult;
  late GalleryList previousResult;
  final secondPage = Completer<GalleryList>();
  final thirdPage = Completer<GalleryList>();
  final requested = Completer<void>();
  final requestedThird = Completer<void>();
  final requestedInterrupted = Completer<void>();
  final interruptedPage = Completer<GalleryList>();
  final tailRequests = <String>[];
  final headRequests = <String>[];

  final tailQueries = <String?>[];
  final headQueries = <String?>[];
  final submittedQueries = <String?>[];
  final requests = <FetchParams>[];
  final heldPages = <String, Completer<GalleryList>>{};
  final heldHeads = <String, Completer<GalleryList>>{};
  final heldSubmissions = <String, Completer<GalleryList>>{};
  final suggestionRequests = <String>[];
  final suggestionResponses = <String, List<Completer<List<TagTranslat>>>>{};

  @override
  Future<List<TagTranslat>> fetchTagSuggestions(String term) async {
    suggestionRequests.add(term);
    final pending = suggestionResponses[term];
    if (pending == null || pending.isEmpty) return [];
    return pending.removeAt(0).future;
  }

  @override
  FetchListClient getFetchListClient(FetchParams params) {
    final client = super.getFetchListClient(params);
    return _SearchFixtureClient(fetchParams: client.fetchParams, onFetch: _fetch);
  }

  Future<GalleryList?> _fetch(FetchParams params) async {
    requests.add(params);
    if (params.pageType == PageType.prev) {
      headRequests.add(params.gid!);
      headQueries.add(params.searchText);
      final held = heldHeads[params.gid];
      if (held != null) return held.future;
      return previousResult;
    }
    final cursor = params.gid;
    if (params.pageType != PageType.next || cursor == null) {
      submittedQueries.add(params.searchText);
      final held = heldSubmissions[params.searchText];
      if (held != null) return held.future;
      return jumpResult;
    }

    tailRequests.add(cursor);
    tailQueries.add(params.searchText);
    final held = heldPages[cursor];
    if (held != null) return held.future;
    switch (cursor) {
      case 'page-2':
        if (!requested.isCompleted) requested.complete();
        return secondPage.future;
      case 'page-3':
        if (!requestedThird.isCompleted) requestedThird.complete();
        return thirdPage.future;
      case 'cycle-a':
        return GalleryList(gallerys: [jumpResult.gallerys!.last], nextGid: 'cycle-b');
      case 'cycle-b':
        return GalleryList(gallerys: [jumpResult.gallerys!.last], nextGid: 'cycle-a');
      case 'interrupted':
        requestedInterrupted.complete();
        return interruptedPage.future;
      default:
        throw StateError('Unexpected cursor: $cursor');
    }
  }
}

class _SearchFixtureClient extends FetchListClient {
  _SearchFixtureClient({required super.fetchParams, required this.onFetch});

  final Future<GalleryList?> Function(FetchParams) onFetch;

  @override
  Future<GalleryList?> fetch() => onFetch(fetchParams);
}

class _ImageSearchFixture extends SearchImageController {
  final responses = <String, Completer<GalleryList>>{};

  @override
  Future<GalleryList?> requestImageResults(String path, CancelToken token) =>
      responses[path]!.future;
}

class _FavoriteResponseFixture extends FavoriteSubListController {
  final responses = <String, Completer<GalleryList>>{};
  final requested = <String>[];

  @override
  Future<GalleryList?> requestFavoriteResults(
    String category,
    bool refresh,
    CancelToken? token,
  ) {
    requested.add(category);
    return responses[category]!.future;
  }
}

List<GalleryProvider> _seedGalleries() {
  final cache = Get.find<GalleryCacheController>();
  return List.generate(40, (index) {
    final gid = '${950003000 + index}';
    final image = GalleryImage(
      ser: 0,
      gid: gid,
      token: 'localfixture',
      thumbUrl: _coverUrl,
      imageUrl: _coverUrl,
      thumbWidth: 264,
      thumbHeight: 264,
      href: 'https://fixture.invalid/preview/$gid',
    );
    final gallery = GalleryProvider(
      gid: gid,
      token: 'localfixture',
      url: '/g/$gid/localfixture/',
      imgUrl: _coverUrl,
      imgUrlL: _coverUrl,
      imgWidth: 264,
      imgHeight: _resizeLargeWaterfall ? 220 + 28 * (index % 7) : 264,
      japaneseTitle: '日本語のテスト $index',
      englishTitle: 'Local gallery $index',
      category: 'misc',
      uploader: 'Local fixture',
      simpleTags: _resizeLargeWaterfall
          ? const [SimpleTag(text: 'fixture tag', translat: 'fixture tag')]
          : null,
      posted: '2026-01-01 00:00',
      language: 'English',
      filecount: '1',
      rating: 4,
      ratingCount: '1',
      torrentcount: '0',
      filesizeText: '1 MiB',
      visible: 'Yes',
      favoritedCount: '0',
      tagGroup: const [],
      galleryComment: [
        if (_rightPaneFlow && index == 1)
          GalleryComment(
            id: '2',
            name: 'Second gallery user',
            time: '2026-01-01 00:00',
            score: '7',
            textList: const ['Comment for gallery B'],
            element: html
                .parseFragment('<div>Comment for gallery B</div>')
                .children
                .single,
          ),
        if (_rightPaneFlow && index == 0)
          GalleryComment(
            id: '1',
            name: 'Fixture user',
            time: '2026-01-01 00:00',
            score: '5',
            textList: const ['Open fixture gallery'],
            element: html
                .parseFragment(
                  '<div><a href="https://e-hentai.org/g/950003001/localfixture/">Open fixture gallery</a></div>',
                )
                .children
                .single,
          ),
      ],
      galleryImages: [image],
    );
    cache.addGalleryPageState(
      GalleryPageState()
        ..galleryProvider = gallery
        ..comments.assignAll(gallery.galleryComment ?? [])
        ..firstPageImage = [image]
        ..currentImagePage = 0
        ..enableRead = true
        ..images.add(image)
        ..galleryRepository = GalleryRepository(
          item: gallery,
          tabTag: _profileId,
        ),
    );
    return gallery;
  });
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  const testName = _resizeLargeWaterfall
      ? 'large waterfall keeps full cards when rotation changes columns'
      : _resizeCenter
      ? 'gallery retains its viewport midpoint across resize'
      : _toolbarPilot
      ? 'history and comments share the window-aware toolbar'
      : _rightPaneFlow
      ? 'iPad right pane preserves navigation and replaces unrelated flows'
      : _blockedPagination
      ? 'gallery loads through fully blocked pages after title hydration'
      : _phoneLandscapeTitles
      ? 'iPhone landscape detail shows the optional subtitle below the bar'
      : _detailTitles
      ? 'iPad detail subtitle follows the Japanese title setting'
      : _groupResize
      ? 'iPad group editor and gallery survive window resize'
      : _coldNarrow
      ? 'iPad single-column launch switches configured groups'
      : 'iPad detail back preserves the left list position';
  testWidgets(testName, (tester) async {
    final physicalSize = tester.view.physicalSize;
    if (_resizeLargeWaterfall) {
      tester.view.physicalSize = const Size(640, 880) * tester.view.devicePixelRatio;
      addTearDown(tester.view.resetPhysicalSize);
    } else if (_resizeCenter) {
      final size = _returnCase == 'split'
          ? const Size(1030, 800)
          : const Size(390, 800);
      tester.view.physicalSize = size * tester.view.devicePixelRatio;
      addTearDown(tester.view.resetPhysicalSize);
    } else if (_toolbarPilot) {
      final size = _returnCase == 'split'
          ? const Size(1030, 800)
          : const Size(540, 800);
      tester.view.physicalSize = size * tester.view.devicePixelRatio;
      addTearDown(tester.view.resetPhysicalSize);
    } else if (_phoneLandscapeTitles) {
      tester.view.physicalSize =
          const Size(844, 390) * tester.view.devicePixelRatio;
      addTearDown(tester.view.resetPhysicalSize);
    } else if (_rightPaneFlow ||
        _groupResize ||
        _coldNarrow ||
        _returnCase == 'single') {
      final pixelRatio = tester.view.devicePixelRatio;
      const width = (_rightPaneFlow || _groupResize) ? 1030 : 540;
      tester.view.physicalSize = Size(width * pixelRatio, 800 * pixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
    } else if (physicalSize.width < physicalSize.height) {
      tester.view.physicalSize = Size(physicalSize.height, physicalSize.width);
      addTearDown(tester.view.resetPhysicalSize);
    }
    await app.main();
    if (_rightPaneFlow) {
      GetInstance().markAsDirty<AvatarController>();
      Get.put<AvatarController>(_OfflineAvatar(), permanent: true);
    }
    if (_returnCase.isNotEmpty || _phoneLandscapeTitles) {
      GetInstance().markAsDirty<QuickSearchController>();
      Get.put<QuickSearchController>(_OfflineQuickSearch(), permanent: true);
    }
    const initialGroupIndex = _groupResize ? 2 : 0;
    final groups = List.generate(
      5,
      (index) => CustomProfile(
        uuid: index == initialGroupIndex
            ? _profileId
            : 'ipad-gallery-back-fixture-$index',
        name: '测试 ${index + 1}',
        listModeValue: _resizeLargeWaterfall ? 'waterfallLarge' : 'list',
      ),
    );
    Global.profile = Global.profile.copyWith(
      customTabConfig: CustomTabConfig(
        profiles: groups,
        lastIndex: initialGroupIndex,
      ).oN,
    );
    final settings = Get.find<EhSettingService>();
    settings.tabletLayoutType =
        _resizeLargeWaterfall ? TabletLayout.never : TabletLayout.automatic;
    final showJapanese = settings.jpnTitleInGalleryPage;
    final showSubtitle = settings.showGallerySubtitle;
    final showCardJapanese = settings.jpnTitleInGalleryCards;
    settings.jpnTitleInGalleryPage = true;
    settings.showGallerySubtitle = true;
    settings.jpnTitleInGalleryCards = _blockedPagination;
    addTearDown(() {
      settings.jpnTitleInGalleryPage = showJapanese;
      settings.showGallerySubtitle = showSubtitle;
      settings.jpnTitleInGalleryCards = showCardJapanese;
    });
    final titleRequests = <List<List<String>>>[];
    final titleResponse = Completer<void>();
    if (_detailTitles || _blockedPagination) {
      final oldConfig = kDefEhConfig.toJson()..remove('showGallerySubtitle');
      expect(EhConfig.fromJson(oldConfig).effectiveShowGallerySubtitle, isTrue);
      expect(
        EhConfig.fromJson(kDefEhConfig.toJson()).effectiveShowGallerySubtitle,
        isFalse,
      );

      Get.replace<GalleryCacheController>(
        GalleryCacheController(
          fetchJapaneseTitles: (rows) async {
            titleRequests.add(rows);
            await titleResponse.future;
            return {
              for (final row in rows)
                row.first: _blockedPagination
                    ? _blockedTitle
                    : switch (row.first) {
                        '950003000' => '補完されたタイトル',
                        '950003002' => 'ブロック対象のタイトル',
                        _ => '',
                      },
            };
          },
        ),
      );
    }
    if (_toolbarPilot && _returnCase == 'split') {
      Get.replace<GalleryCacheController>(_OfflineGalleryCache());
    }
    final items = _seedGalleries();
    if (_detailTitles) {
      items[0] = items[0].copyWith(japaneseTitle: (null as String?).oN);
      items[1] = items[1].copyWith(japaneseTitle: (null as String?).oN);
      items[2] = items[2].copyWith(japaneseTitle: ''.oN);
    }
    if (_returnCase == 'single') {
      Get.find<LocalFavController>().loacalFavs.assignAll(items);
      GetInstance().markAsDirty<TopListViewController>();
      Get.lazyPut<TopListViewController>(() => _FixtureTopList(items));
    }
    if (_blockedPagination) {
      final rules = Get.find<BlockController>().ruleForTitle;
      final rule = BlockRule(blockType: 'title', ruleText: _blockedTitle);
      rules.add(rule);
      addTearDown(() => rules.remove(rule));
    }
    for (final group in groups) {
      Get.lazyPut<CustomSubListController>(
        () => _blockedPagination && group.uuid == _profileId
            ? _PagedFixtureList(items)
            : _FixtureList(
                group.uuid == _profileId ? items : [],
                profileId: group.uuid,
              ),
        tag: group.uuid,
      );
    }
    final cover = MemoryImage(base64Decode(qrPngBase64));
    final painting = PaintingBinding.instance;
    painting.imageCache.putIfAbsent(
      const CachedNetworkImageProvider(_coverUrl),
      () => cover.loadImage(cover, painting.instantiateImageCodecWithSize),
    );

    // FlutterSliverList does not expose its children through the onstage
    // visitor. Hit testing below still filters out clipped and cached cards.
    final cards = find.byType(
      _resizeLargeWaterfall ? GalleryItemFlowLarge : GalleryItemWidget,
      skipOffstage: false,
    );
    final gallery = find.byType(GalleryPage);
    final navigationBackButtons = find.byWidgetPredicate(
      (widget) =>
          widget is CupertinoNavigationBarBackButton ||
          widget.key == NavigationBackLabel.longTitleButtonKey,
    );
    final back = find.descendant(of: gallery, matching: navigationBackButtons);
    final detailActions = find.descendant(
      of: gallery,
      matching: find.byType(GalleryActions),
    );
    for (
      var frame = 0;
      frame < 150 && cards.hitTestable().evaluate().isEmpty;
      frame++
    ) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(cards, findsWidgets, reason: 'local list cards finished rendering');
    expect(cards.hitTestable(), findsWidgets);

    Future<void> settleNavigation() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
    }

    Future<void> waitForDetail({bool requireActions = true}) async {
      final ready = requireActions
          ? detailActions
          : find.descendant(of: gallery, matching: find.byType(GalleryTitle));
      await settleNavigation();
      for (var frame = 0; frame < 50 && ready.evaluate().isEmpty; frame++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(ready, findsOneWidget);
      expect(back, findsOneWidget);
      final original = find.descendant(
        of: gallery,
        matching: find.textContaining('Local gallery'),
      );
      final japanese = find.descendant(
        of: gallery,
        matching: find.textContaining('日本語のテスト'),
      );
      expect(original.hitTestable(), findsOneWidget);
      expect(japanese.hitTestable(), findsOneWidget);
      expect(
        tester.getBottomLeft(original).dy,
        lessThan(tester.getTopLeft(japanese).dy),
      );
    }

    Finder cardFinder(Element card) => find.byElementPredicate(
      (element) => identical(element, card),
      skipOffstage: false,
    );

    List<Element> visibleCards() =>
        cards.hitTestable().evaluate().toList()..sort((a, b) {
          double top(Element element) =>
              tester.getTopLeft(cardFinder(element)).dy;
          return top(a).compareTo(top(b));
        });

    ({String? gid, double y, double pixels}) location() {
      final card = visibleCards().first;
      return (
        gid: (card.widget as GalleryItemWidget).galleryProvider.gid,
        y: tester.getTopLeft(cardFinder(card)).dy,
        pixels: Scrollable.of(card, axis: Axis.vertical).position.pixels,
      );
    }

    expect(tester.takeException(), isNull, reason: 'fixture startup');

    if (_resizeLargeWaterfall) {
      final visible = find.byType(GalleryViewportCard).hitTestable();
      final position = Scrollable.of(
        visible.evaluate().first,
        axis: Axis.vertical,
      ).position;
      binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
      position.jumpTo(2200);
      await settleNavigation();
      final pane = find.ancestor(
        of: visible.first,
        matching: find.byType(GalleryViewportCenter),
      ).first;
      GalleryViewportCard nearestCard(Offset center) {
        double distanceToCard(Element element) {
          final rect = tester.getRect(cardFinder(element));
          return (center - Offset(
            center.dx.clamp(rect.left, rect.right),
            center.dy.clamp(rect.top, rect.bottom),
          )).distanceSquared;
        }

        final centralCards = visible.evaluate().toList()
          ..sort((a, b) {
            final byDistance = distanceToCard(a).compareTo(distanceToCard(b));
            return byDistance == 0
                ? (a.widget as GalleryViewportCard).index.compareTo(
                    (b.widget as GalleryViewportCard).index,
                  )
                : byDistance;
          });
        return centralCards.first.widget as GalleryViewportCard;
      }

      final originalGid = nearestCard(tester.getCenter(pane)).gid;
      final restored = find.byWidgetPredicate(
        (widget) => widget is GalleryViewportCard && widget.gid == originalGid,
      ).hitTestable();

      for (final size in [
        const Size(880, 640),
        const Size(640, 880),
        const Size(860, 880),
      ]) {
        tester.view.physicalSize = size * tester.view.devicePixelRatio;
        await tester.pump();
        expect(visible, findsWidgets, reason: 'visible cards after resizing to $size');
        for (final element in visible.evaluate()) {
          final trackedCard = element.widget as GalleryViewportCard;
          final content = find.descendant(
            of: cardFinder(element),
            matching: find.byType(GalleryItemFlowLarge),
          );
          expect(content, findsOneWidget,
              reason: 'card ${trackedCard.gid} must never become a full-card placeholder');
          expect(find.descendant(of: content, matching: find.text('fixture tag')),
              findsWidgets);
          expect(find.descendant(of: content, matching: find.textContaining('Local gallery')),
              findsOneWidget);
        }
        for (var frame = 0; frame < 16; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(restored, findsOneWidget, reason: 'original gallery remains on screen');
      }
      expect(tester.takeException(), isNull);
      debugPrint('LARGE_WATERFALL_ROTATION: first frame and gallery retention passed');
      settings.tabletLayoutType = TabletLayout.automatic;
      tester.view.physicalSize = const Size(1120, 760) * tester.view.devicePixelRatio;
      Get.find<LayoutServices>().sideProportion = 0;
      await settleNavigation();
      final handle = find.byKey(ResizableSplitView.handleKey);
      expect(handle, findsOneWidget);
      final splitPosition = Scrollable.of(
        visible.evaluate().first,
        axis: Axis.vertical,
      ).position;
      splitPosition.jumpTo(1600);
      await settleNavigation();
      final activeSliver = find.ancestor(
        of: visible.first,
        matching: find.byType(SliverWaterfallFlow),
      ).first;
      int columnCount() {
        final sliver = tester.renderObject<RenderSliverWaterfallFlow>(
          activeSliver,
        );
        return sliver.gridDelegate.getCrossAxisCount(sliver.constraints);
      }

      final splitPane = find.ancestor(
        of: visible.first,
        matching: find.byType(GalleryViewportCenter),
      ).first;
      final paneCenter = tester.getCenter(splitPane);
      final dragGid = nearestCard(paneCenter).gid;
      final dragCard = find.byWidgetPredicate(
        (widget) => widget is GalleryViewportCard && widget.gid == dragGid,
      );
      final initialRect = tester.getRect(dragCard);
      final anchorY = paneCenter.dy.clamp(initialRect.top, initialRect.bottom);
      final fraction = (anchorY - initialRect.top) / initialRect.height;

      void expectAnchor() {
        expect(dragCard.hitTestable(), findsOneWidget);
        final rect = tester.getRect(dragCard);
        expect(
          rect.top + rect.height * fraction,
          closeTo(anchorY, 1.0),
          reason: 'the retained card is aligned in the frame that reflows',
        );
      }

      final startingColumns = columnCount();
      final startX = tester.getCenter(handle).dx;
      final gesture = await tester.startGesture(tester.getCenter(handle));
      for (var frame = 0; frame < 6; frame++) {
        await gesture.moveBy(const Offset(30, 0));
        await tester.pump(const Duration(milliseconds: 16));
        expectAnchor();
      }
      final widerColumns = columnCount();
      expect(widerColumns, greaterThan(startingColumns));
      expect(tester.getCenter(handle).dx, greaterThan(startX + 150));
      final widerOffset = splitPosition.pixels;
      await tester.pump(const Duration(milliseconds: 300));
      expect(columnCount(), widerColumns);
      expect(splitPosition.pixels, closeTo(widerOffset, 0.5));
      expectAnchor();

      for (var frame = 0; frame < 6; frame++) {
        await gesture.moveBy(const Offset(-30, 0));
        await tester.pump(const Duration(milliseconds: 16));
        expectAnchor();
      }
      expect(columnCount(), startingColumns);
      final offsetBeforeRelease = splitPosition.pixels;
      await gesture.up();
      await settleNavigation();
      expect(splitPosition.pixels, closeTo(offsetBeforeRelease, 1.0));
      expectAnchor();
      expect(tester.takeException(), isNull);
      debugPrint('LARGE_WATERFALL_DIVIDER: live reflow in both directions; anchor holds before paint');
      return;
    }

    if (_resizeCenter) {
      final position = Scrollable.of(
        visibleCards().first,
        axis: Axis.vertical,
      ).position;
      position.jumpTo(830);
      await settleNavigation();
      final originalSize = tester.view.physicalSize;
      final originalOffset = position.pixels;
      final originalExtent = position.viewportDimension;
      final originalMidpoint = originalOffset + originalExtent / 2;
      final smaller = _returnCase == 'split'
          ? const Size(1030, 680)
          : const Size(800, 390);
      tester.view.physicalSize = smaller * tester.view.devicePixelRatio;
      await settleNavigation();
      expect(position.viewportDimension, lessThan(originalExtent));
      expect(position.pixels + position.viewportDimension / 2,
          closeTo(originalMidpoint, 1));
      tester.view.physicalSize = originalSize;
      await settleNavigation();
      expect(position.pixels, closeTo(originalOffset, 1));
      expect(tester.takeException(), isNull);
      debugPrint('GALLERY_RESIZE_CENTER $_returnCase: passed');
      return;
    }

    Future<void> sendStatusBarTap() async {
      const channel = SystemChannels.statusBar;
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('handleScrollToTop')),
        null,
      );
    }

    ScrollPosition listPosition(Finder page, Type listType) {
      final view = find.descendant(of: page, matching: find.byType(listType));
      final scrollable = find.descendant(
        of: view,
        matching: find.byWidgetPredicate(
          (widget) => widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      ).hitTestable();
      return tester.state<ScrollableState>(scrollable.first).position;
    }

    Future<void> tapTitleToTop(Finder page, ScrollPosition position) async {
      expect(position.pixels, greaterThan(position.minScrollExtent));
      await tester.tap(find.descendant(
        of: page,
        matching: find.byType(ScrollToTopTitle),
      ).hitTestable());
      await settleNavigation();
      expect(position.pixels, closeTo(position.minScrollExtent, 1));
    }

    Future<void> checkGalleryShare() async {
      final detailBar = find.byType(GalleryNavigationBar);
      final messenger = tester.binding.defaultBinaryMessenger;
      const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
      MethodCall? nativeShare;
      messenger.setMockMethodCallHandler(shareChannel, (call) async {
        nativeShare = call;
        return 'fixture-share';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(shareChannel, null));
      final detailShare = find.descendant(
        of: detailBar,
        matching: find.byIcon(CupertinoIcons.share),
      ).hitTestable();
      expect(detailShare, findsOneWidget);
      await tester.tap(detailShare);
      await settleNavigation();
      expect(nativeShare?.method, 'share');
      final shareArguments = nativeShare!.arguments as Map;
      expect(shareArguments['uri'], contains('/localfixture'));
      expect(shareArguments['originWidth'], greaterThan(0));
      expect(shareArguments['originHeight'], greaterThan(0));
      debugPrint('I2 anchored gallery link share passed');
    }

    final split = find.byKey(ResizableSplitView.handleKey);
    if (_toolbarPilot) {
      const isSplit = _returnCase == 'split';
      expect(split, isSplit ? findsOneWidget : findsNothing);
      expect(Global.isIPad, isTrue);

      Future<void> resize(bool splitMode) async {
        final size = splitMode ? const Size(1030, 800) : const Size(540, 800);
        tester.view.physicalSize = size * tester.view.devicePixelRatio;
        await settleNavigation();
        expect(split, splitMode ? findsOneWidget : findsNothing);
      }
      final showComments = settings.showComments;
      final onlyUploader = settings.showOnlyUploaderComment;
      final hideTopBar = settings.hideTopBarOnScroll;
      settings.showComments = true;
      settings.showOnlyUploaderComment = false;
      settings.hideTopBarOnScroll = false;
      addTearDown(() {
        settings.showComments = showComments;
        settings.showOnlyUploaderComment = onlyUploader;
        settings.hideTopBarOnScroll = hideTopBar;
      });

      const channel = MethodChannel('eros_fe/window_layout');
      final messenger = tester.binding.defaultBinaryMessenger;
      Future<void> setInset(double inset) async {
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'windowControlInsets');
          return {'left': inset, 'right': 0.0};
        });
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(
            const MethodCall('windowLayoutChanged'),
          ),
          null,
        );
        await tester.pump();
        await tester.pump();
      }

      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await setInset(48);
      expect(WindowControlInsets.of(visibleCards().first).left, 48);

      const term = 'Saved query for pre-I4 regression';
      final savedSearches = Get.find<QuickSearchController>().searchTextList;
      final originalSearches = savedSearches.toList();
      savedSearches.assignAll([term]);
      addTearDown(() => savedSearches.assignAll(originalSearches));
      final settingsNavigatorId = isSplit ? RightPaneNavigator.navigatorId : null;
      unawaited(Get.toNamed<void>(EHRoutes.searchSetting, id: settingsNavigatorId));
      await settleNavigation();
      final searchSettings = find.byType(SearchSettingPage);
      await tester.tap(find.descendant(
        of: searchSettings,
        matching: find.text(L10n.current.quick_search),
      ).hitTestable());
      await settleNavigation();
      final quickSearch = find.byType(QuickSearchListPage);
      final savedTerm = find.byKey(const ValueKey(term));
      final savedTermTile = find.descendant(
        of: savedTerm,
        matching: find.byType(CupertinoListTile),
      );
      final savedTermChevron = find.descendant(
        of: savedTerm,
        matching: find.byType(CupertinoListTileChevron),
      );
      final managementRoute = ModalRoute.of(tester.element(quickSearch))!;
      expect(savedTermChevron, findsNothing);
      expect(tester.widget<CupertinoListTile>(savedTermTile).onTap, isNull);
      await tester.tap(savedTerm.hitTestable());
      await settleNavigation();
      expect(ModalRoute.of(tester.element(quickSearch)), same(managementRoute));
      expect(managementRoute.isCurrent, isTrue);
      expect(savedSearches, [term]);
      final deleteAction = find.descendant(
        of: savedTerm,
        matching: find.byIcon(CupertinoIcons.delete),
      ).hitTestable();
      expect(deleteAction, findsNothing);
      await tester.drag(
        savedTerm,
        Offset(-tester.getSize(savedTerm).width * 0.4, 0),
      );
      await settleNavigation();
      expect(deleteAction, findsOneWidget);
      managementRoute.navigator!.pop();
      await settleNavigation();
      expect(searchSettings.hitTestable(), findsOneWidget);
      Navigator.of(tester.element(searchSettings)).pop();
      await settleNavigation();
      debugPrint('Quick-search management: no row tap action; swipe reveals Delete');

      unawaited(NavigatorUtil.goSearchPage());
      await settleNavigation();
      final pickerSearch = find.byType(GallerySearchPage);
      final pickerRoute = ModalRoute.of(tester.element(pickerSearch))!;
      final pickerController = Get.find<SearchPageController>(tag: searchPageCtrlTag);
      final pickerButton = find.descendant(
        of: pickerSearch,
        matching: find.byIcon(FontAwesomeIcons.listUl.data),
      ).hitTestable();
      expect(pickerController.autofocus, isTrue);
      await tester.tap(pickerButton);
      await settleNavigation();
      expect(quickSearch.hitTestable(), findsOneWidget);
      expect(pickerController.autofocus, isFalse);
      expect(pickerController.searchFocusNode.hasFocus, isFalse);
      expect(tester.view.viewInsets.bottom, 0);
      expect(pickerController.searchFocusNode.canRequestFocus, isFalse);
      Navigator.of(tester.element(quickSearch)).pop();
      await settleNavigation();
      expect(pickerRoute.isCurrent, isTrue);
      expect(pickerController.searchTextController.text, isEmpty);
      expect(pickerController.searchFocusNode.hasFocus, isFalse);
      expect(pickerController.searchFocusNode.canRequestFocus, isTrue);
      expect(tester.view.viewInsets.bottom, 0);

      await tester.tap(pickerButton);
      await settleNavigation();
      expect(pickerController.searchFocusNode.hasFocus, isFalse);
      expect(tester.view.viewInsets.bottom, 0);
      expect(savedTermChevron, findsOneWidget);
      expect(tester.widget<CupertinoListTile>(savedTermTile).onTap, isNotNull);
      await tester.tap(savedTerm.hitTestable());
      await settleNavigation();
      expect(quickSearch, findsNothing);
      expect(pickerRoute.isCurrent, isTrue);
      expect(pickerController.searchTextController.text, '$term ');
      expect(pickerController.searchFocusNode.hasFocus, isTrue);
      pickerRoute.navigator!.pop();
      await settleNavigation();
      debugPrint('Pre-I4: picker keeps the keyboard hidden until a query is selected');

      Finder toolbarOn(Finder page) =>
          find.descendant(of: page, matching: find.byType(WindowAwareToolbar));
      Finder titleOn(Finder bar, String label) =>
          find.descendant(of: bar, matching: find.text(label)).hitTestable();
      Finder backOn(Finder bar) => find
          .descendant(
            of: bar,
            matching: navigationBackButtons,
          )
          .hitTestable();
      void checkToolbar(Finder bar, Finder title, double inset) {
        final back = backOn(bar);
        final visibleBar = find.ancestor(of: back, matching: bar);
        expect(visibleBar, findsOneWidget);
        expect(
          tester.getCenter(title).dx,
          closeTo(tester.getCenter(visibleBar).dx, 0.5),
        );
        final safeLeft = MediaQuery.paddingOf(tester.element(visibleBar)).left;
        expect(
          tester.getTopLeft(back).dx - tester.getTopLeft(visibleBar).dx,
          closeTo(safeLeft + inset, 0.5),
        );
      }

      final entries = Get.find<HistoryController>().histories;
      final originalEntries = entries.toList();
      entries
        ..clear()
        ..addAll([
          for (final (index, item) in items.indexed)
            item.copyWith(lastViewTime: (items.length - index).oN),
        ]);
      addTearDown(
        () => entries
          ..clear()
          ..addAll(originalEntries),
      );
      final tabs = Get.find<TabHomeController>().tabMap;
      final originalTabs = Map<String, bool>.of(tabs);
      addTearDown(() => tabs.assignAll(originalTabs));
      tabs[EHRoutes.history] = false;
      tabs[EHRoutes.download] = false;
      await settleNavigation();
      await tester.tap(find.byIcon(CupertinoIcons.ellipsis_circle).hitTestable());
      await settleNavigation();
      await tester.tap(find.text(L10n.current.tab_history).hitTestable());
      await settleNavigation();
      final history = find.byType(HistoryTab);
      final historyRoute = ModalRoute.of(tester.element(history))!;
      expect(
        historyRoute.navigator,
        same(Get.nestedKey(LeftPaneNavigator.navigatorId)?.currentState),
      );
      final historyBar = toolbarOn(history);
      final historyTitle = titleOn(historyBar, L10n.current.tab_history);
      checkToolbar(historyBar, historyTitle, 48);
      await setInset(0);
      checkToolbar(historyBar, historyTitle, 0);
      await setInset(48);
      checkToolbar(historyBar, historyTitle, 48);

      final scroll = listPosition(history, CustomScrollView);
      scroll.jumpTo(12);
      await settleNavigation();
      for (final splitMode in [!isSplit, isSplit]) {
        await resize(splitMode);
        expect(ModalRoute.of(tester.element(history)), same(historyRoute));
        expect(listPosition(history, CustomScrollView), same(scroll));
        expect(scroll.pixels, closeTo(12, 0.5));
        await sendStatusBarTap();
        await settleNavigation();
        expect(scroll.pixels, closeTo(12, 0.5));
        checkToolbar(historyBar, historyTitle, 48);
        final caption = find.descendant(
          of: backOn(historyBar),
          matching: find.text(L10n.current.tab_gallery),
        );
        expect(caption, splitMode ? findsNothing : findsOneWidget);
      }
      final fixedTitleY = tester.getCenter(historyTitle).dy;
      scroll.jumpTo(400);
      await settleNavigation();
      expect(scroll.pixels, closeTo(400, 1));
      expect(tester.getCenter(historyTitle).dy, closeTo(fixedTitleY, 0.5));
      await tester.tap(historyTitle);
      await settleNavigation();
      expect(scroll.pixels, closeTo(0, 0.5));
      settings.hideTopBarOnScroll = true;
      await settleNavigation();
      expect(listPosition(history, CustomScrollView), same(scroll));
      checkToolbar(historyBar, historyTitle, 48);
      scroll.jumpTo(400);
      await settleNavigation();
      expect(historyTitle, findsNothing);
      settings.hideTopBarOnScroll = false;
      await settleNavigation();
      expect(listPosition(history, CustomScrollView), same(scroll));
      expect(scroll.pixels, closeTo(400, 1));
      checkToolbar(historyBar, historyTitle, 48);
      await tester.tap(backOn(historyBar));
      await settleNavigation();
      expect(history, findsNothing);
      debugPrint(
        'TOOLBAR_PILOT $_returnCase history center, insets, taps and scroll setting passed',
      );

      await tester.tap(cardFinder(visibleCards().first));
      await waitForDetail();
      final detailBar = find.byType(GalleryNavigationBar);
      final detailCover = find.descendant(
        of: detailBar,
        matching: find.byType(NavigationBarImage),
      );
      expect(tester.getCenter(detailCover).dx, closeTo(tester.getCenter(gallery).dx, 0.5));
      await checkGalleryShare();
      debugPrint('I2 gallery thumbnail center and anchored share passed');
      if (isSplit) {
        final openedDetail = tester.element(gallery);
        final headerTitle = find.byType(GalleryTitle);
        final headerCover = find.byType(CoverImage);
        final subtitle = find.descendant(
          of: gallery,
          matching: find.textContaining('Local gallery'),
        ).hitTestable();
        final originalViewport = tester.view.physicalSize;
        try {
          for (final showSubtitle in [true, false]) {
            settings.showGallerySubtitle = showSubtitle;
            double? titleY;
            double? coverY;
            double? subtitleY;
            for (final width in [801.0, 800.0, 799.0, 801.0]) {
              tester.view.physicalSize =
                  Size(width, 800) * tester.view.devicePixelRatio;
              await settleNavigation();
              expect(split, findsOneWidget);
              expect(tester.element(gallery), same(openedDetail));
              expect(subtitle, showSubtitle ? findsOneWidget : findsNothing);
              final currentTitleY = tester.getTopLeft(headerTitle).dy;
              final currentCoverY = tester.getTopLeft(headerCover).dy;
              expect(currentTitleY, closeTo(titleY ??= currentTitleY, 1));
              expect(currentCoverY, closeTo(coverY ??= currentCoverY, 1));
              if (showSubtitle) {
                final currentSubtitleY = tester.getTopLeft(subtitle).dy;
                expect(currentSubtitleY, closeTo(subtitleY ??= currentSubtitleY, 1));
              }
            }
          }
        } finally {
          settings.showGallerySubtitle = true;
          tester.view.physicalSize = originalViewport;
          await settleNavigation();
        }
        debugPrint('Pre-I4: gallery header stays in place across a square split window');

        final layout = Get.find<LayoutServices>();
        final previousProportion = layout.sideProportion;
        final favorites = Get.find<GalleryFavController>(tag: pageCtrlTag);
        final previousCategory = favorites.favcat;
        final previousTitle = favorites.favTitle;
        favorites.setFav('0', 'Favorites with a long category name');
        await tester.drag(split, const Offset(540, 0));
        await settleNavigation();
        expect(tester.getSize(gallery).width, closeTo(320, 1));
        final header = find.byType(GalleryHeaderSliver);
        final readButton = find.descendant(
          of: header,
          matching: find.byType(CupertinoButton),
        );
        final favoriteHeart = find.descendant(
          of: header,
          matching: find.byWidgetPredicate(
            (widget) => widget is FaIcon &&
                widget.icon == FontAwesomeIcons.solidHeart.data &&
                widget.size == 28,
          ),
        );
        expect(readButton.hitTestable(at: const Alignment(0.9, 0)), findsOneWidget);
        expect(tester.getCenter(favoriteHeart).dy, lessThan(tester.getCenter(readButton).dy));
        expect(tester.getTopRight(favoriteHeart).dx, closeTo(tester.getTopRight(readButton).dx, 1));
        favorites.setFav(previousCategory, previousTitle);
        layout.sideProportion = previousProportion;
        await settleNavigation();
      }
      final detailRoute = ModalRoute.of(tester.element(gallery))!;
      final horizontalThumbnails = settings.horizontalThumbnails;
      settings.horizontalThumbnails = true;
      addTearDown(() => settings.horizontalThumbnails = horizontalThumbnails);
      for (final (route, page, label) in [
        (EHRoutes.galleryInfo, GalleryInfoPage, 'Gallery info'),
        (EHRoutes.galleryAllThumbnails, AllThumbnailsPage, L10n.current.all_thumbnails),
        (EHRoutes.addTag, AddTagPage, L10n.current.add_tags),
      ]) {
        Get.toNamed<void>(route, id: RightPaneNavigator.navigatorId);
        await settleNavigation();
        final toolbar = toolbarOn(find.byType(page));
        final title = titleOn(toolbar, label);
        checkToolbar(toolbar, title, isSplit ? 0 : 48);
        await resize(!isSplit);
        checkToolbar(toolbar, title, isSplit ? 48 : 0);
        await resize(isSplit);
        await tester.tap(backOn(toolbar));
        await waitForDetail();
        expect(ModalRoute.of(tester.element(gallery)), same(detailRoute));
      }
      debugPrint('I2 gallery subpage center, resize and return passed');

      final commentsLabel = L10n.current.gallery_comments;
      final link = find.descendant(
        of: gallery,
        matching: find.text(commentsLabel),
      );
      if (link.hitTestable().evaluate().isEmpty) {
        final detailScroll = find
            .descendant(
              of: gallery,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Scrollable &&
                    widget.axisDirection == AxisDirection.down,
              ),
            )
            .first;
        await tester.scrollUntilVisible(
          link,
          130,
          scrollable: detailScroll,
          maxScrolls: 20,
        );
      }
      await settleNavigation();
      expect(link.hitTestable(), findsOneWidget);
      final comment = find.byType(CommentPage);
      final commentBar = toolbarOn(comment);
      final commentTitle = titleOn(commentBar, commentsLabel);
      const expectedInset = isSplit ? 0.0 : 48.0;
      final labelBack = L10n.current.back;
      final paneLeft = tester.getTopLeft(gallery).dx;
      final visibleButtons = find.byElementPredicate((element) {
        final widget = element.widget;
        if (widget is! CupertinoNavigationBarBackButton ||
            widget.previousPageTitle != labelBack) {
          return false;
        }
        var visible = true;
        element.visitAncestorElements((ancestor) {
          final widget = ancestor.widget;
          visible = widget is! Visibility || widget.visible;
          return visible;
        });
        return visible;
      });

      Future<void> sampleCommentTransition() async {
        await tester.pump();
        var foundIntermediateFrame = false;
        for (var frame = 0; frame < 12; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          for (final button in visibleButtons.evaluate()) {
            final rect = tester.getRect(
              find.byElementPredicate((e) => identical(e, button)),
            );
            expect(
              rect.left,
              greaterThanOrEqualTo(paneLeft + expectedInset - 0.5),
            );
            foundIntermediateFrame |=
                button.findAncestorWidgetOfExactType<WindowAwareToolbar>() ==
                    null ||
                ModalRoute.of(button)?.animation?.isAnimating == true;
          }
        }
        expect(
          foundIntermediateFrame,
          isTrue,
          reason: 'sampled a visible button during the page transition',
        );
        await settleNavigation();
      }

      Future<void> checkCommentTransition(Finder action) async {
        // Slow the live simulator animation so the assertions sample it while
        // the transition is still active on a busy host.
        final previousDilation = scheduler.timeDilation;
        scheduler.timeDilation = 2;
        try {
          await tester.tap(action);
          await sampleCommentTransition();
        } finally {
          scheduler.timeDilation = previousDilation;
        }
      }

      await checkCommentTransition(link.hitTestable());
      checkToolbar(commentBar, commentTitle, expectedInset);
      await setInset(0);
      checkToolbar(commentBar, commentTitle, 0);
      await setInset(48);
      checkToolbar(commentBar, commentTitle, expectedInset);
      final commentRoute = ModalRoute.of(tester.element(comment))!;
      expect(
        commentRoute.navigator,
        same(Get.nestedKey(RightPaneNavigator.navigatorId)?.currentState),
      );
      for (final splitMode in [!isSplit, isSplit]) {
        await resize(splitMode);
        expect(ModalRoute.of(tester.element(comment)), same(commentRoute));
        checkToolbar(commentBar, commentTitle, splitMode ? 0 : 48);
      }
      await checkCommentTransition(backOn(commentBar));
      expect(comment, findsNothing);
      expect(gallery, findsOneWidget);
      expect(tester.takeException(), isNull);
      debugPrint(
        'TOOLBAR_PILOT $_returnCase comments center, insets, transition and tap passed',
      );
      await tester.tap(back.hitTestable());
      await settleNavigation();
      final layout = Get.find<LayoutServices>();
      final splitProportion = layout.sideProportion;
      layout.sideProportion = 0;
      addTearDown(() => layout.sideProportion = splitProportion);
      unawaited(NavigatorUtil.goSearchPage(searchType: SearchType.favorite));
      GetInstance().markAsDirty<SearchPageController>(tag: searchPageCtrlTag);
      final paging = Get.put<SearchPageController>(
        _PagingFixtureSearch(),
        tag: searchPageCtrlTag,
      ) as _PagingFixtureSearch;
      await settleNavigation();
      final search = find.byType(GallerySearchPage);
      if (isSplit) {
        expect(tester.getSize(search).width, ResizableSplitView.minimumIPadLeftWidth);
      }
      paging.searchFocusNode.unfocus();
      paging.listType = ListType.gallery;
      const firstPageCount = 32;
      final firstPage = [
        for (final (index, item) in items.take(firstPageCount).indexed)
          item.copyWith(
            favcat: '0'.oN,
            translated: (index.isEven ? 'ZH' : 'JP').oN,
            filecount: '8000'.oN,
            postTime: '2026-12-01 21:45'.oN,
          ),
      ];
      paging.jumpResult = GalleryList(
        gallerys: firstPage,
        prevGid: 'page-before',
        nextGid: 'page-2',
        maxPage: 10,
      );
      final earlier = firstPage.first.copyWith(gid: '960000001'.oN);
      paging.previousResult = GalleryList(
        gallerys: [earlier, firstPage.first],
        prevGid: 'page-earlier',
        nextGid: 'tail-from-previous-page',
      );
      const queryA = 'fixture query A';
      const queryB = 'fixture query B';
      final advanced = Get.find<AdvanceSearchController>();
      final initialCategories = settings.catFilter.value;
      final initialEnabled = advanced.enableAdvance;
      final initialAdvanced = advanced.advanceSearch.value;
      const galleryCategories = 1;
      const newCategories = 2;
      const galleryAdvanced = AdvanceSearch(requireGalleryTorrent: true);
      const newAdvanced = AdvanceSearch(browseExpungedGalleries: true);
      addTearDown(() {
        settings.catFilter.value = initialCategories;
        advanced.enableAdvance = initialEnabled;
        advanced.advanceSearch.value = initialAdvanced;
      });
      paging.searchType = SearchType.normal;
      settings.catFilter.value = galleryCategories;
      advanced.enableAdvance = true;
      advanced.advanceSearch.value = galleryAdvanced;
      paging.searchTextController.text = queryA;
      await paging.onEditingComplete();
      await paging.loadFrom(jump: '2026-12-01');
      expect(paging.submittedQueries, [queryA, queryA]);
      await settleNavigation();

      GalleryProvider providerOf(Element card) =>
          (card.widget as GalleryItemWidget).galleryProvider;

      // Measure an explicit ZH sample, with JP as an additional overlap check.
      for (final language in ['ZH', 'JP']) {
        final card = cardFinder(
          visibleCards().firstWhere(
            (card) => providerOf(card).translated == language,
          ),
        );
        Finder inCard(Finder child) => find.descendant(of: card, matching: child);
        final stars = inCard(find.byType(StaticRatingBar, skipOffstage: false));
        final label = inCard(find.text(language, skipOffstage: false));
        final pages = inCard(find.text('8000', skipOffstage: false));
        final heart = inCard(
          find.byWidgetPredicate(
            (widget) =>
                widget is FaIcon &&
                widget.icon == FontAwesomeIcons.solidHeart.data,
            skipOffstage: false,
          ),
        );
        final date = inCard(find.text('2026-12-01 21:45', skipOffstage: false));
        final rightEdge = tester.getTopRight(card).dx;
        expect(tester.getTopRight(date).dx, lessThanOrEqualTo(rightEdge));
        expect(
          tester.renderObject<RenderParagraph>(date).didExceedMaxLines,
          isFalse,
        );
        expect(tester.getTopRight(pages).dx, lessThanOrEqualTo(rightEdge));
        expect(tester.getTopRight(label).dx, lessThan(tester.getTopLeft(pages).dx));

        final starGap = tester.getTopLeft(heart).dx - tester.getTopRight(stars).dx;
        final languageGap = tester.getTopLeft(label).dx - tester.getTopRight(heart).dx;
        debugPrint(
          'FAVORITE_CARD ${tester.getSize(search).width}pt $language 8000 '
          'starGap=$starGap languageGap=$languageGap',
        );
        expect(starGap, greaterThan(0));
        expect(languageGap, greaterThan(0));
        if (isSplit && language == 'ZH') {
          final rating = tester.widget<StaticRatingBar>(stars);
          expect(rating.count, 5);
          final renderedWidth = tester.getTopRight(stars).dx -
              tester.getTopLeft(stars).dx;
          expect(renderedWidth, closeTo(rating.count * rating.size, 1));
          expect(
            starGap,
            closeTo(languageGap, 2.5),
            reason: 'minimum left pane gaps',
          );
        }
      }

      await paging.onRefresh();
      await settleNavigation();
      expect(paging.headRequests, ['page-before']);
      expect(paging.headQueries, [queryA]);
      expect(paging.prev, 'page-earlier');
      expect(paging.next, 'page-2');
      expect(paging.state!.first.gid, earlier.gid);
      expect(paging.state, hasLength(firstPageCount + 1));

      final searchPosition = listPosition(search, CustomScrollView);
      expect(searchPosition.maxScrollExtent, greaterThan(180));
      // Visit the full first page so the list actually reuses off-screen
      // elements when the next page arrives. The last item requests it.
      for (var step = 0; step < 60 && !paging.requested.isCompleted; step++) {
        final nextOffset =
            (searchPosition.pixels + searchPosition.viewportDimension / 2)
                .clamp(0.0, searchPosition.maxScrollExtent);
        if (nextOffset == searchPosition.pixels) {
          break;
        }
        searchPosition.jumpTo(nextOffset);
        await tester.pump(const Duration(milliseconds: 16));
      }
      for (var i = 0; i < 12 && !paging.requested.isCompleted; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(paging.requested.isCompleted, isTrue);

      final filterButton = find.descendant(
        of: search,
        matching: find.byWidgetPredicate(
          (widget) => widget is FaIcon && widget.icon == FontAwesomeIcons.filter.data,
        ),
      );
      await tester.tap(filterButton.hitTestable());
      await settleNavigation();
      final scopeControl = find.byType(CupertinoSlidingSegmentedControl<SearchType>);
      expect(scopeControl, findsOneWidget);
      await tester.tap(
        find.descendant(
          of: scopeControl,
          matching: find.text(L10n.current.tab_favorite),
        ),
      );
      settings.catFilter.value = newCategories;
      advanced.advanceSearch.value = newAdvanced;
      Navigator.of(tester.element(scopeControl)).pop();
      await settleNavigation();
      expect(paging.searchType, SearchType.favorite);
      expect(paging.placeholderText, '${L10n.current.search} ${L10n.current.tab_gallery}');

      searchPosition.jumpTo(searchPosition.maxScrollExtent);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final savedOffset = searchPosition.pixels;
      final before = {
        for (final card in visibleCards())
          providerOf(card).gid: tester.getTopLeft(cardFinder(card)).dy,
      };
      expect(before, isNotEmpty);
      final appended = items.skip(firstPageCount).toList();
      final appendedIds = appended.map((item) => item.gid).toSet();
      paging.searchTextController.text = queryB;
      paging.secondPage.complete(
        GalleryList(
          gallerys: [firstPage.first, firstPage.last],
          nextGid: 'page-3',
          prevGid: 'tail-must-not-change-head',
        ),
      );
      for (var frame = 0; frame < 12 && !paging.requestedThird.isCompleted; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(paging.requestedThird.isCompleted, isTrue);
      expect(paging.tailRequests, ['page-2', 'page-3']);
      final continuations = paging.requests.where(
        (request) => ['page-2', 'page-3'].contains(request.gid),
      );
      for (final request in continuations) {
        expect(request.galleryListType, GalleryListType.gallery);
        expect(request.searchType, SearchType.normal);
        expect(request.cats, galleryCategories);
        expect(request.advanceSearch, galleryAdvanced);
      }
      expect(paging.searchTextController.text, queryB);
      expect(paging.submittedQueries, [queryA, queryA]);
      expect(
        paging.tailQueries,
        [queryA, queryA],
        reason: 'a draft edit must not change the query of automatic continuation',
      );
      // Return the input to the submitted text before checking visible cards.
      paging.searchTextController.text = queryA;
      expect(paging.state, hasLength(firstPageCount + 1));
      paging.thirdPage.complete(
        GalleryList(
          gallerys: [firstPage.last, ...appended],
          prevGid: 'tail-must-not-change-head',
        ),
      );

      var sawAppendedCard = false;
      for (var frame = 0; frame < 16; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        // The lazy list can refine measured card heights by a few pixels.
        expect(searchPosition.pixels, closeTo(savedOffset, 4));
        final visible = <String?, double>{};
        for (final card in visibleCards()) {
          final renderedId = providerOf(card).gid;
          final wrapper = card
              .findAncestorWidgetOfExactType<FrameSeparateWidget>()!;
          final expectedId =
              (wrapper.child as GalleryItemWidget).galleryProvider.gid;
          expect(
            renderedId,
            expectedId,
            reason: 'no recycled gallery in frame $frame',
          );
          visible[renderedId] = tester.getTopLeft(cardFinder(card)).dy;
          sawAppendedCard |= appendedIds.contains(renderedId);
        }
        for (final entry in before.entries) {
          expect(
            visible[entry.key],
            closeTo(entry.value, 4),
            reason: 'keep ${entry.key} in frame $frame',
          );
        }
      }
      expect(sawAppendedCard, isTrue);
      expect(paging.state!.map((item) => item.gid), [
        earlier.gid,
        ...items.map((item) => item.gid),
      ]);
      expect(paging.prev, 'page-earlier');
      expect(paging.maxPage, 10);
      expect(paging.keepPosition, isFalse);

      paging.nextGid = 'cycle-a';
      await paging.loadDataMore();
      expect(paging.tailRequests, ['page-2', 'page-3', 'cycle-a', 'cycle-b']);
      expect(paging.next, isEmpty);
      expect(paging.canLoadData, isTrue);

      paging.nextGid = 'interrupted';
      final inFlight = paging.loadDataMore();
      await paging.requestedInterrupted.future.timeout(const Duration(seconds: 5));
      final oldToken = paging.cancelToken!;
      final replacement = firstPage.take(4).toList();
      paging.jumpResult = GalleryList(gallerys: replacement, nextGid: 'new-tail');
      final arrow = find.descendant(
        of: search,
        matching: find.byWidgetPredicate(
          (widget) => widget is FaIcon &&
              widget.icon == FontAwesomeIcons.circleArrowRight.data,
        ),
      );
      paging.searchTextController.text = 'https://e-hentai.org/g/950003000/localfixture/';
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      expect(arrow, findsOneWidget);
      final rightRouteBefore = RightPaneNavigator.pages.lastOrNull;
      paging.searchTextController.text = queryB;
      paging.jumpToGallery();
      await paging.onEditingComplete();
      await tester.pump();
      expect(arrow, findsNothing);
      expect(RightPaneNavigator.pages.lastOrNull, same(rightRouteBefore));
      expect(paging.submittedQueries, [queryA, queryA, queryB]);
      expect(paging.requests.last.galleryListType, GalleryListType.favorite);
      expect(paging.requests.last.cats, newCategories);
      expect(paging.requests.last.advanceSearch, newAdvanced);
      expect(oldToken.isCancelled, isTrue);
      paging.interruptedPage.complete(
        GalleryList(gallerys: appended, nextGid: 'old-tail'),
      );
      await inFlight;
      expect(paging.state, replacement);
      expect(paging.next, 'new-tail');
      debugPrint(
        'I2 pagination used submitted A for both cursors after editing draft B, '
        'then used B only on submission. Scope and filters stayed with their '
        'cursors, and replacing a gallery link immediately removed the arrow.',
      );

      for (final failOldRequest in [false, true]) {
        final suffix = failOldRequest ? 'failure' : 'success';
        final oldQuery = 'old head $suffix';
        final newQuery = 'new head $suffix';
        final tailCursor = 'held-tail-$suffix';
        final oldHead = paging.heldSubmissions[oldQuery] = Completer();
        final newTail = paging.heldPages[tailCursor] = Completer();
        paging.searchTextController.text = oldQuery;
        final oldRequest = paging.onEditingComplete();
        expect(paging.submittedQueries.last, oldQuery);

        paging.jumpResult = GalleryList(gallerys: replacement, nextGid: tailCursor);
        paging.searchTextController.text = newQuery;
        await paging.onEditingComplete();
        final newRequest = paging.loadDataMore();
        for (var frame = 0; frame < 12 && !paging.tailRequests.contains(tailCursor); frame++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(paging.tailRequests.last, tailCursor);
        expect(paging.pageState, PageState.LoadingMore);

        if (failOldRequest) {
          oldHead.completeError(EhError(error: 'stale first page'));
        } else {
          oldHead.complete(GalleryList(gallerys: [earlier], nextGid: 'stale-tail'));
        }
        await oldRequest;
        expect(paging.pageState, PageState.LoadingMore, reason: suffix);
        expect(paging.next, tailCursor);
        expect(paging.state, replacement);

        newTail.complete(GalleryList(gallerys: [appended.first]));
        await newRequest;
        await tester.pump();
        expect(paging.pageState, PageState.None);
        expect(paging.next, isEmpty);
        expect(paging.state, [...replacement, appended.first]);
      }
      debugPrint('I2 stale first-page success and error preserve the active continuation');

      final field = find.descendant(
        of: search,
        matching: find.byType(CupertinoTextField),
      );

      Future<void> submitFromKeyboard(String text) async {
        await tester.tap(field.hitTestable());
        await tester.pump();
        await tester.enterText(field, text);
        await tester.pump(const Duration(milliseconds: 550));
        expect(paging.searchTextController.text, text);
        expect(paging.searchFocusNode.hasFocus, isTrue);
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pump();
      }

      for (final type in [SearchType.normal, SearchType.favorite]) {
        paging.searchType = type;
        final first = 'keyboard ${type.name} A';
        final second = 'keyboard ${type.name} B';
        final pending = paging.heldSubmissions[first] = Completer();
        paging.jumpResult = GalleryList(gallerys: replacement);
        await submitFromKeyboard(first);
        expect(paging.submittedQueries.last, first);
        final firstToken = paging.cancelToken!;
        paging.clearText();
        expect(firstToken.isCancelled, isFalse);
        await submitFromKeyboard(second);
        expect(firstToken.isCancelled, isTrue);
        expect(paging.submittedQueries.last, second);
        expect(paging.requests.last.searchType, type);
        expect(paging.status.isSuccess, isTrue);
        expect(paging.state, replacement);
        pending.complete(GalleryList(gallerys: [earlier]));
        await tester.pump();
        expect(paging.state, replacement);
        await paging.onRefresh();
        expect(paging.submittedQueries.last, second);
      }
      debugPrint('I2 keyboard: second query replaces the first in both scopes');

      const failedQuery = 'keyboard failed refresh';
      final firstAttempt = paging.heldSubmissions[failedQuery] = Completer();
      await submitFromKeyboard(failedQuery);
      expect(paging.status.isLoading, isTrue);
      final refreshAttempt = paging.heldSubmissions[failedQuery] = Completer();
      final failedRefresh = paging.onRefresh();
      expect(paging.submittedQueries.last, failedQuery);
      refreshAttempt.completeError(const FormatException('controlled refresh failure'));
      await failedRefresh;
      expect(paging.status.isError, isTrue);
      firstAttempt.complete(GalleryList(gallerys: [earlier]));
      await tester.pump();
      expect(paging.status.isError, isTrue);
      paging.heldSubmissions.remove(failedQuery);
      await submitFromKeyboard(failedQuery);
      expect(paging.status.isSuccess, isTrue);
      debugPrint('I2 failed refresh of the active search stops loading and can retry');

      await tester.tap(field.hitTestable());
      await tester.pump();
      await tester.enterText(field, 'https://e-hentai.org/g/950003000/localfixture/');
      await tester.pump(const Duration(milliseconds: 550));
      await tester.tap(arrow.hitTestable());
      await settleNavigation();
      expect(RightPaneNavigator.pages.lastOrNull?.settings.arguments, items.first.gid);
      await tester.tap(back.hitTestable());
      await settleNavigation();

      final requestCount = paging.submittedQueries.length;
      await submitFromKeyboard('https://e-hentai.org/g/950003001/localfixture/');
      await settleNavigation();
      expect(RightPaneNavigator.pages.lastOrNull?.settings.arguments, items[1].gid);
      expect(paging.submittedQueries, hasLength(requestCount));
      await tester.tap(back.hitTestable());
      await settleNavigation();
      paging.searchFocusNode.unfocus();
      debugPrint('I2 gallery link: arrow and keyboard both opened the detail');

      paging.jumpResult = GalleryList(
        gallerys: firstPage,
        prevGid: 'retry-head',
        nextGid: 'slow-tail',
        maxPage: 10,
      );
      await paging.loadFrom(jump: '2026-12-03');
      final slowTail = paging.heldPages['slow-tail'] = Completer();
      final headFailure = paging.heldHeads['retry-head'] = Completer();
      final tailRequest = paging.loadDataMore();
      await tester.pump(const Duration(milliseconds: 200));
      expect(paging.pageState, PageState.LoadingMore);
      final tailToken = paging.cancelToken!;
      final refresh = paging.onRefresh();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tailToken.isCancelled, isTrue);
      expect(paging.pageState, PageState.LoadingPrev);
      expect(paging.headRequests.last, 'retry-head');
      headFailure.completeError(const FormatException('controlled prepend failure'));
      await refresh;
      expect(paging.pageState, PageState.LoadingException);
      slowTail.complete(GalleryList(gallerys: [appended.last]));
      await tailRequest;
      expect(paging.state, firstPage);

      final tailCount = paging.tailRequests.length;
      await paging.loadDataMore();
      expect(paging.tailRequests, hasLength(tailCount));

      final firstFailedRefresh = paging.heldSubmissions[paging.searchText] =
          Completer();
      final firstRefresh = paging.reloadData();
      final secondFailedRefresh = paging.heldSubmissions[paging.searchText] =
          Completer();
      final secondRefresh = paging.reloadData();
      expect(paging.pageState, PageState.Loading);
      secondFailedRefresh.completeError(const FormatException('refresh failed'));
      await secondRefresh;
      firstFailedRefresh.completeError(const FormatException('stale refresh failed'));
      await firstRefresh;
      paging.heldSubmissions.remove(paging.searchText);
      expect(paging.pageState, PageState.LoadingException);
      expect(paging.prev, 'retry-head');
      expect(paging.next, 'slow-tail');
      expect(paging.state, firstPage);
      await paging.loadDataMore();
      expect(paging.tailRequests, hasLength(tailCount));

      paging.heldHeads.remove('retry-head');
      paging.previousResult = GalleryList(gallerys: [earlier]);
      await paging.retryPageLoad();
      expect(paging.headRequests.where((cursor) => cursor == 'retry-head'), hasLength(2));
      expect(paging.pageState, PageState.None);
      expect(paging.state, [earlier, ...firstPage]);
      expect(paging.next, 'slow-tail');

      final reloadFailure = paging.heldSubmissions[paging.searchText] = Completer();
      final reload = paging.reloadData();
      expect(paging.next, 'slow-tail');
      reloadFailure.completeError(const FormatException('controlled refresh failure'));
      await reload;
      paging.heldSubmissions.remove(paging.searchText);
      expect(paging.state, [earlier, ...firstPage]);
      expect(paging.next, 'slow-tail');
      expect(paging.maxPage, 10);
      final retryTail = paging.heldPages['slow-tail'] = Completer();
      final continuation = paging.loadDataMore();
      await tester.pump(const Duration(milliseconds: 200));
      expect(paging.pageState, PageState.LoadingMore);
      retryTail.complete(GalleryList(gallerys: [appended.last]));
      await continuation;
      await tester.pump();
      expect(paging.state, [earlier, ...firstPage, appended.last]);
      debugPrint('I2 slow cancellation, prepend retry direction, and failed refresh passed');

      final imageSearch = _ImageSearchFixture();
      for (final oldFails in [false, true]) {
        final oldImage = imageSearch.responses['old'] = Completer();
        final newImage = imageSearch.responses['new'] = Completer();
        imageSearch.imagePath = 'old';
        final oldRequest = imageSearch.startSearch();
        imageSearch.imagePath = 'new';
        final newRequest = oldFails ? imageSearch.onRefresh() : imageSearch.startSearch();
        newImage.complete(GalleryList(gallerys: replacement, nextGid: 'image-tail'));
        await newRequest;
        if (oldFails) {
          oldImage.completeError(EhError(error: 'stale image failure'));
        } else {
          oldImage.complete(GalleryList(gallerys: [earlier], nextGid: 'stale-image-tail'));
        }
        await oldRequest;
        expect(imageSearch.state, replacement);
        expect(imageSearch.next, 'image-tail');
        expect(imageSearch.pageState, PageState.None);
        expect(imageSearch.status.isSuccess, isTrue);
      }
      imageSearch.onClose();
      debugPrint('I2 stale image search success and error cannot replace newer results');

      final favorites = _FavoriteResponseFixture()..favcat = '0';
      final oldFavorite = favorites.responses['0'] = Completer();
      final newFavorite = favorites.responses['1'] = Completer();
      final selector = Get.find<FavoriteSelectorController>();
      final originalCategory = selector.state!.firstWhere((category) => category.favId == '0');
      addTearDown(() => selector.addAllFavList([originalCategory]));
      final oldFavoriteRequest = favorites.fetchData();
      await tester.pump();
      favorites.favcat = '1';
      final newFavoriteRequest = favorites.fetchData();
      await tester.pump();
      expect(favorites.requested, ['0', '1']);
      final freshCategory = Favcat(favId: '0', favTitle: 'Fresh fixture', totNum: 3);
      final staleCategory = Favcat(favId: '0', favTitle: 'Stale fixture', totNum: 7);
      newFavorite.complete(GalleryList(favList: [freshCategory]));
      await newFavoriteRequest;
      oldFavorite.complete(GalleryList(favList: [staleCategory]));
      expect(await oldFavoriteRequest, isNull);
      expect(selector.state!.firstWhere((category) => category.favId == '0'), freshCategory);
      favorites.onClose();

      final categoryA = _FavoriteResponseFixture()..favcat = '0';
      final categoryB = _FavoriteResponseFixture()..favcat = '1';
      final responseA = categoryA.responses['0'] = Completer();
      final responseB = categoryB.responses['1'] = Completer();
      final requestA = categoryA.fetchData();
      await tester.pump();
      final requestB = categoryB.fetchData();
      await tester.pump();
      expect(categoryA.requested, ['0']);
      expect(categoryB.requested, ['1']);
      final categoryFromB = Favcat(favId: '0', favTitle: 'New across categories', totNum: 5);
      responseB.complete(GalleryList(favList: [categoryFromB]));
      await requestB;
      responseA.complete(GalleryList(
        gallerys: [earlier],
        favList: [staleCategory],
      ));
      expect((await requestA)!.gallerys, [earlier]);
      expect(selector.state!.firstWhere((category) => category.favId == '0'), categoryFromB);
      categoryA.onClose();
      categoryB.onClose();
      debugPrint('I2 shared favorite metadata ignores a late response from another category');

      Favcat currentCategory() =>
          selector.state!.firstWhere((category) => category.favId == '0');
      final mutationFixture = _FavoriteResponseFixture()..favcat = '0';
      for (final addFavorite in [true, false]) {
        final beforeChange = currentCategory();
        final pending = mutationFixture.responses['0'] = Completer();
        final pendingRequest = mutationFixture.fetchData();
        await tester.pump();
        if (addFavorite) {
          selector.increase('0');
        } else {
          selector.decrease('0');
        }
        final updatedCount = beforeChange.totNum! + (addFavorite ? 1 : -1);
        expect(currentCategory().totNum, updatedCount);
        pending.complete(GalleryList(
          gallerys: [earlier],
          favList: [beforeChange],
        ));
        expect((await pendingRequest)!.gallerys, [earlier]);
        expect(currentCategory().totNum, updatedCount);
      }
      final fresh = mutationFixture.responses['0'] = Completer();
      final freshRequest = mutationFixture.fetchData();
      await tester.pump();
      fresh.complete(GalleryList(favList: [freshCategory]));
      await freshRequest;
      expect(currentCategory(), freshCategory);
      mutationFixture.onClose();
      debugPrint('I2 held favorite snapshots preserve add/remove counts and fresh snapshots apply');

      final firstA = Completer<List<TagTranslat>>();
      final latestA = Completer<List<TagTranslat>>();
      final pendingB = Completer<List<TagTranslat>>();
      paging.suggestionRequests.clear();
      paging.suggestionResponses['alpha'] = [firstA, latestA];
      paging.suggestionResponses['bravo'] = [pendingB];
      Future<void> editDraft(String text) async {
        paging.searchTextController.text = text;
        await tester.pump(const Duration(milliseconds: 550));
      }

      await editDraft('alpha');
      await editDraft('bravo');
      await editDraft('alpha');
      expect(paging.suggestionRequests, ['alpha', 'bravo', 'alpha']);
      final currentTag = TagTranslat(namespace: 'artist', key: 'current');
      latestA.complete([currentTag]);
      await tester.pump();
      expect(paging.qryTags, [currentTag]);
      firstA.complete([TagTranslat(namespace: 'artist', key: 'outdated')]);
      await tester.pump();
      expect(paging.qryTags, [currentTag]);
      paging.searchTextController.selection = const TextSelection.collapsed(offset: 0);
      await tester.pump(const Duration(milliseconds: 550));
      expect(paging.suggestionRequests, ['alpha', 'bravo', 'alpha']);

      await editDraft('https://e-hentai.org/g/950003000/localfixture/');
      expect(paging.qryTags, isEmpty);
      expect(arrow, findsOneWidget);
      final linkDraft = paging.searchTextController.text;
      paging.addQryTag(currentTag);
      expect(paging.searchTextController.text, linkDraft);
      pendingB.complete([TagTranslat(namespace: 'artist', key: 'stale-link')]);
      await tester.pump();
      expect(paging.qryTags, isEmpty);
      expect(paging.suggestionRequests, ['alpha', 'bravo', 'alpha']);
      debugPrint('I2 suggestions follow the input version and clear when a gallery link is entered');

      const imageLink = 'https://e-hentai.org/s/localfixture/950003000-2';
      final source = ModalRoute.of(tester.element(search))!;
      final oldLink = paging.imageResponse = Completer<GalleryImage?>();
      paging.searchTextController.text = imageLink;
      final pendingLink = paging.jumpToGallery(sourceRoute: source);
      paging.searchTextController.text = queryB;
      await paging.onEditingComplete(sourceRoute: source);
      oldLink.complete(GalleryImage(gid: items.first.gid, token: items.first.token, ser: 2));
      await pendingLink;
      await tester.pump();
      expect(gallery.hitTestable(), findsNothing);
      expect(paging.searchText, queryB);

      final failedLink = paging.imageResponse = Completer<GalleryImage?>();
      paging.searchTextController.text = imageLink;
      final pendingFailure = paging.onEditingComplete(sourceRoute: source);
      failedLink.completeError(const FormatException('controlled link failure'));
      await pendingFailure;
      await tester.pump();
      expect(find.text(L10n.current.list_load_more_fail), findsOneWidget);
      expect(paging.searchTextController.text, imageLink);
      debugPrint('Review: superseded /s/ response ignored and current failure shown');

      final linkedGallery = items.first;
      final linkedGid = linkedGallery.gid!;
      final jumpPrompt = find.text('${L10n.current.jump_to_page} 2?');
      final readyGallery = linkedGallery.copyWith(
        filecount: '2'.oN,
        showKey: 'fixture'.oN,
        galleryImages: [
          for (final page in [1, 2])
            linkedGallery.galleryImages!.first.copyWith(ser: page, largeThumb: true.oN),
        ].oN,
      );
      final galleryCache = Get.find<GalleryCacheController>();
      if (isSplit) {
        final imageDirectory = await Directory.systemTemp.createTemp('review-reader-');
        addTearDown(() => imageDirectory.delete(recursive: true));
        final imageFile = File('${imageDirectory.path}/page.png');
        final png = base64Decode(qrPngBase64);
        await imageFile.writeAsBytes(png);
        await imageCacheManager().putFile(_coverUrl, png, fileExtension: 'png');
        final offlineGallery = readyGallery.copyWith(galleryImages: [
          for (final image in readyGallery.galleryImages!)
            image.copyWith(
              filePath: imageFile.path.oN,
              imageWidth: 264.0.oN,
              imageHeight: 264.0.oN,
              completeCache: true.oN,
            ),
        ].oN);
        galleryCache.pageStateList.removeWhere((state) => state.gid == linkedGid);
        galleryCache.setGalleryProviderCache(linkedGid, null);
        unawaited(NavigatorUtil.goGalleryPage(
          galleryProvider: linkedGallery.copyWith(filecount: '0'.oN),
        ));
        final detail = _GalleryDetailFixture(routeGid: linkedGid);
        GetInstance().markAsDirty<GalleryPageController>(tag: linkedGid);
        Get.lazyPut<GalleryPageController>(() => detail, tag: linkedGid);
        await settleNavigation();
        expect(detail.gState.enableRead, isFalse);
        final rightRoute = RightPaneNavigator.pages.last;

        paging.imageResponse = Completer<GalleryImage?>()..complete(
          GalleryImage(gid: linkedGid, token: linkedGallery.token, ser: 2),
        );
        await paging.onEditingComplete(sourceRoute: source);
        await settleNavigation();
        expect(jumpPrompt, findsNothing);
        expect(find.byType(ViewPage), findsNothing);
        expect(RightPaneNavigator.pages.last, same(rightRoute));

        detail.requests.single.completeError(const FormatException('fixture detail failure'));
        await settleNavigation();
        expect(detail.status.isError, isTrue);
        expect(jumpPrompt, findsNothing);

        final retry = detail.handOnRefresh();
        detail.requests.last.complete(offlineGallery);
        await retry;
        await settleNavigation();
        expect(jumpPrompt, findsOneWidget);
        // The extended-image page-spacing layout asserts in Flutter debug mode.
        final initialPageInterval = settings.showPageInterval.value;
        settings.showPageInterval.value = false;
        addTearDown(() => settings.showPageInterval.value = initialPageInterval);
        await tester.tap(find.widgetWithText(CupertinoDialogAction, L10n.current.ok));
        await settleNavigation();
        expect(find.byType(ViewPage).hitTestable(), findsOneWidget);
        final reader = Get.find<ViewExtController>().vState;
        expect(reader.galleryPageController, same(detail));
        expect(reader.fileCount, 2);
        expect(reader.currentItemIndex, 1);
        Navigator.of(tester.element(find.byType(ViewPage))).pop();
        await settleNavigation();
        expect(RightPaneNavigator.pages.last, same(rightRoute));
        expect(jumpPrompt, findsNothing);
        debugPrint('Review P2: split view waits through a detail load failure and opens the reader at page 2');

        rightRoute.navigator!.pop();
        await settleNavigation();
        expect(RightPaneNavigator.pages, isEmpty);
        expect(Get.isRegistered<GalleryRepository>(tag: linkedGid), isTrue);

        galleryCache.pageStateList.removeWhere((state) => state.gid == linkedGid);
        galleryCache.setGalleryProviderCache(linkedGid, null);
        final imageResponse = paging.imageResponse = Completer<GalleryImage?>();
        await submitFromKeyboard(imageLink);
        expect(RightPaneNavigator.pages, isEmpty);

        // Install the offline controller after the real route is pushed and
        // before its view constructs the controller for the new tag.
        final framePolicy = binding.framePolicy;
        late final PageRoute<dynamic> loadingRoute;
        late final _GalleryDetailFixture loadingDetail;
        try {
          binding.framePolicy =
              LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
          imageResponse.complete(
            GalleryImage(gid: linkedGid, token: linkedGallery.token, ser: 2),
          );
          await Future<void>.delayed(Duration.zero);
          loadingRoute = RightPaneNavigator.pages.single;
          final link = loadingRoute.settings.arguments as GalleryPageLinkRoute;
          loadingDetail = _GalleryDetailFixture(
            routeGid: link.tag,
            routeScoped: true,
            metadata: offlineGallery,
          );
          Get.lazyPut<GalleryPageController>(() => loadingDetail, tag: link.tag);
        } finally {
          binding.framePolicy = framePolicy;
        }
        await settleNavigation();
        expect(loadingDetail.requests, hasLength(1));
        expect(loadingDetail.gState.enableRead, isFalse);
        expect(jumpPrompt, findsNothing);

        await submitFromKeyboard(queryB);
        expect(paging.searchText, queryB);
        expect(RightPaneNavigator.pages.single, same(loadingRoute));
        loadingDetail.requests.single.complete(offlineGallery);
        await settleNavigation();
        expect(loadingDetail.gState.enableRead, isTrue);
        expect(
          jumpPrompt,
          findsNothing,
          reason: 'the new search superseded the link',
        );
        expect(find.byType(ViewPage), findsNothing);
        debugPrint('Review P2: a newer search suppresses a pending jump in a freshly opened right pane');
        loadingRoute.navigator!.pop();
        await settleNavigation();
        expect(RightPaneNavigator.pages, isEmpty);

        galleryCache.addGalleryPageState(
          GalleryPageState()
            ..galleryRepository = GalleryRepository(item: offlineGallery)
            ..galleryProvider = offlineGallery
            ..firstPageImage = offlineGallery.galleryImages!
            ..images.assignAll(offlineGallery.galleryImages!)
            ..enableRead = true,
        );

        // Model the search page's initial autofocus with its keyboard open.
        paging.autofocus = true;
        await submitFromKeyboard(imageLink);
        await settleNavigation();
        expect(jumpPrompt, findsOneWidget);
        expect(paging.autofocus, isFalse);
        expect(paging.searchFocusNode.hasFocus, isFalse);
        expect(tester.view.viewInsets.bottom, 0);

        await tester.tap(find.widgetWithText(CupertinoDialogAction, L10n.current.ok));
        await settleNavigation();
        final reopenedReader = Get.find<ViewExtController>().vState;
        expect(reopenedReader.currentItemIndex, 1);
        expect(paging.searchFocusNode.hasFocus, isFalse);
        expect(tester.view.viewInsets.bottom, 0);
        Navigator.of(tester.element(find.byType(ViewPage))).pop();
        await settleNavigation();
        expect(paging.searchFocusNode.hasFocus, isFalse);
        expect(tester.view.viewInsets.bottom, 0);
        await tester.tap(field.hitTestable());
        await tester.pump();
        expect(paging.searchFocusNode.hasFocus, isTrue);
        debugPrint('Review: closed right pane reopens at page 2 and the keyboard stays dismissed');

      } else {
        galleryCache.getGalleryPageState(linkedGid)!.galleryProvider = readyGallery;
        final parentTag = searchPageCtrlTag;
        unawaited(NavigatorUtil.goGalleryPage(galleryProvider: linkedGallery));
        await settleNavigation();
        final rightController = Get.find<GalleryPageController>(tag: items.first.gid);
        final rightScroll = rightController.scrollController;
        unawaited(NavigatorUtil.goSearchPageWithParam(simpleSearch: ''));
        await settleNavigation();
        final rootNavigator = Get.key.currentState!;
        final rootField = find.byType(CupertinoTextField).hitTestable();
        expect(rootField, findsOneWidget);
        await tester.enterText(rootField, linkDraft);
        await tester.pump();
        final rootSearchRoute = ModalRoute.of(tester.element(rootField))!;
        unawaited(NavigatorUtil.goGalleryPage(
          url: imageLink,
          sourceRoute: rootSearchRoute,
          resolveImagePage: (_) async => GalleryImage(
            gid: items.first.gid,
            token: items.first.token,
            ser: 2,
          ),
        ));
        await settleNavigation();
        expect(jumpPrompt, findsOneWidget);
        rootNavigator.pop();
        await settleNavigation();
        expect(
          ModalRoute.of(tester.element(gallery.hitTestable()))?.navigator,
          same(rootNavigator),
        );
        final rootController = Get.find<GalleryPageController>(tag: pageCtrlTag);
        expect(rootController, isNot(same(rightController)));
        expect(rootController.gState, isNot(same(rightController.gState)));
        expect(Get.find<ControllerTagService>().currGid, items.first.gid);
        expect(rightController.scrollController, same(rightScroll));
        rootNavigator.pop();
        await settleNavigation();

        expect(rightController.scrollController, same(rightScroll));
        unawaited(NavigatorUtil.goGalleryPage(
          galleryProvider: linkedGallery,
          sourceRoute: rootSearchRoute,
        ));
        final refreshTag = pageCtrlTag;
        expect(refreshTag, isNot(linkedGid));
        final refreshDetail = _GalleryDetailFixture(routeGid: refreshTag, routeScoped: true);
        Get.lazyPut<GalleryPageController>(() => refreshDetail, tag: refreshTag);
        await settleNavigation();
        final rootFavorite = Get.find<GalleryFavController>(tag: refreshTag);
        final rightFavorite = Get.find<GalleryFavController>(tag: linkedGid);
        final rightCategory = rightFavorite.favcat;
        final rightTitle = rightFavorite.favTitle;
        final refresh = refreshDetail.handOnRefresh();
        refreshDetail.requests.single.complete(
          readyGallery.copyWith(favcat: '3'.oN, favTitle: 'Fetched favorite'.oN),
        );
        await refresh;
        await settleNavigation();
        expect(rootFavorite.favcat, '3');
        expect(rootFavorite.favTitle, 'Fetched favorite');
        expect(rightFavorite.favcat, rightCategory);
        expect(rightFavorite.favTitle, rightTitle);
        expect(rightController.gState.galleryProvider?.favcat ?? '', rightCategory);
        rootNavigator.pop();
        await settleNavigation();
        debugPrint('Review P2: root detail refresh updates its own favorite while the right pane retains its favorite');

        final retiringSearch = Get.find<SearchPageController>(tag: searchPageCtrlTag);
        rootNavigator.pop();
        // Reopen before the previous route's reverse transition disposes it.
        unawaited(NavigatorUtil.goSearchPageWithParam(simpleSearch: 'reopen fixture'));
        await tester.pump();
        final reopenedTag = searchPageCtrlTag;
        final reopenedSearch = Get.find<SearchPageController>(tag: reopenedTag);
        expect(reopenedSearch, isNot(same(retiringSearch)));
        expect(reopenedSearch.repository.searchText, 'reopen fixture');
        await tester.pump();
        // Keep this navigation regression independent of the live search API.
        reopenedSearch.searchTextController.clear();
        await settleNavigation();
        expect(retiringSearch.isClosed, isTrue);
        expect(reopenedSearch.isClosed, isFalse);
        expect(
          ModalRoute.of(tester.element(find.byType(GallerySearchPage).hitTestable()))
              ?.navigator,
          same(rootNavigator),
        );
        rootNavigator.pop();
        await settleNavigation();
        expect(rightController.scrollController, same(rightScroll));
        Get.nestedKey(RightPaneNavigator.navigatorId)!.currentState!.pop();
        await settleNavigation();
        expect(Get.find<SearchPageController>(tag: parentTag), same(paging));
        expect(paging.isClosed, isFalse);
        debugPrint('Review: root gallery state stays separate and rapid search reopen keeps its parameters');
      }
      return;
    }
    if (_blockedPagination) {
      final fixture =
          Get.find<CustomSubListController>(tag: _profileId)
              as _PagedFixtureList;
      expect(titleRequests.expand((rows) => rows), hasLength(20));
      expect(
        find.text('Local gallery 0', skipOffstage: false).hitTestable(),
        findsOneWidget,
      );
      expect(fixture.requests, isEmpty);

      titleResponse.complete();
      final lastCard = find.text(
        fixture.lastPage.japaneseTitle!,
        skipOffstage: false,
      );
      for (
        var frame = 0;
        frame < 30 && lastCard.hitTestable().evaluate().isEmpty;
        frame++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await settleNavigation();
      expect(fixture.requests, ['page-2', 'page-3']);
      expect(fixture.next, isEmpty);
      expect(lastCard.hitTestable(), findsOneWidget);
      expect(cards.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      return;
    }
    if (_phoneLandscapeTitles) {
      expect(Global.isIPad, isFalse);
      expect(split, findsNothing);
      await tester.tap(cardFinder(visibleCards().first));
      await waitForDetail(requireActions: false);
      final openedDetail = tester.element(gallery);
      expect(MediaQuery.orientationOf(openedDetail), Orientation.landscape);

      settings.showGallerySubtitle = false;
      await tester.pump();
      expect(
        find.descendant(
          of: gallery,
          matching: find.textContaining('Local gallery'),
        ),
        findsNothing,
      );
      settings.showGallerySubtitle = true;
      await waitForDetail(requireActions: false);
      expect(tester.element(gallery), same(openedDetail));
      await checkGalleryShare();

      Get.back<void>();
      await settleNavigation();
      expect(gallery, findsNothing);

      // The landscape detail fixture is separate from search with a keyboard.
      tester.view.resetPhysicalSize();
      tester.view.padding = FakeViewPadding(
        top: 24 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetPadding);
      final searches = Get.find<QuickSearchController>().searchTextList;
      final previousSearches = searches.toList();
      addTearDown(() => searches.assignAll(previousSearches));
      searches.assignAll(List.generate(40, (i) => 'Fixture search $i'));
      unawaited(NavigatorUtil.goSearchPage());
      await settleNavigation();
      final search = find.byType(GallerySearchPage);
      final searchController = Get.find<SearchPageController>(
        tag: searchPageCtrlTag,
      );
      searchController.searchFocusNode.unfocus();
      await settleNavigation();
      await tester.tap(find.descendant(
        of: search,
        matching: find.byIcon(FontAwesomeIcons.listUl.data),
      ).hitTestable());
      await settleNavigation();
      final quickSearch = find.byType(QuickSearchListPage);
      expect(
        ModalRoute.of(tester.element(quickSearch))?.navigator,
        same(Get.key.currentState),
      );
      final position = listPosition(quickSearch, CustomScrollView);
      position.jumpTo(400);
      await settleNavigation();
      await tapTitleToTop(quickSearch, position);
      position.jumpTo(400);
      await settleNavigation();
      expect(position.pixels, closeTo(400, 1));
      await sendStatusBarTap();
      await settleNavigation();
      expect(position.pixels, closeTo(0, 1));
      await tester.tap(find.descendant(
        of: quickSearch,
        matching: find.byKey(const ValueKey('Fixture search 0')),
      ).hitTestable());
      await settleNavigation();
      expect(quickSearch, findsNothing);
      expect(search.hitTestable(), findsOneWidget);
      expect(searchController.searchTextController.text, 'Fixture search 0 ');
      debugPrint('N3_EXPLICIT_TOP iPhone quick search title, status bar and selection');
      expect(tester.takeException(), isNull);
      return;
    }
    if (_detailTitles) {
      final pixelRatio = tester.view.devicePixelRatio;
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.physicalSize = Size(1030 * pixelRatio, 800 * pixelRatio);
      await settleNavigation();
      expect(titleRequests, isEmpty);
      Get.toNamed<void>(EHRoutes.layoutSetting, id: 2);
      await settleNavigation();
      final labels = L10n.current;
      Finder row(String label) => find.ancestor(
        of: find.text(label),
        matching: find.byType(EhCupertinoListTile),
      );
      Finder setting(String label) => find.descendant(
        of: row(label),
        matching: find.byType(CupertinoSwitch),
      );
      final parent = setting(labels.japanese_title_in_gallery);
      final child = setting(labels.japanese_title_in_gallery_cards);
      final subtitleToggle = setting(labels.show_gallery_subtitle);
      Finder cardTitle(String title) =>
          find.text(title, skipOffstage: false).hitTestable();
      final originalPosition = location();
      final blockController = Get.find<BlockController>();
      final previousRules = blockController.ruleForTitle.toList();
      addTearDown(() => blockController.ruleForTitle.assignAll(previousRules));
      const japaneseOnlyRule = BlockRule(
        blockType: 'title',
        ruleText: 'ブロック対象',
      );
      blockController.ruleForTitle.add(japaneseOnlyRule);
      expect(
        tester.getTopLeft(child).dx,
        closeTo(tester.getTopLeft(parent).dx, 1),
      );
      expect(
        tester.getTopLeft(find.text(labels.japanese_title_in_gallery_cards)).dx,
        greaterThan(
          tester.getTopLeft(find.text(labels.japanese_title_in_gallery)).dx,
        ),
      );
      expect(
        tester.getTopLeft(subtitleToggle).dy,
        greaterThan(tester.getTopLeft(child).dy),
      );
      await tester.tap(child);
      await settleNavigation();
      expect(settings.jpnTitleInGalleryCards, isTrue);
      expect(titleRequests, [
        [
          ['950003000', 'localfixture'],
          ['950003001', 'localfixture'],
          ['950003002', 'localfixture'],
        ],
      ]);
      expect(cardTitle('Local gallery 2'), findsOneWidget);
      titleResponse.complete();
      await settleNavigation();
      expect(cardTitle('Local gallery 2'), findsNothing);
      expect(cardTitle('ブロック対象のタイトル'), findsNothing);
      await tester.tap(parent);
      await settleNavigation();
      expect(tester.widget<CupertinoSwitch>(child).onChanged, isNull);
      expect(tester.widget<CupertinoSwitch>(child).value, isTrue);
      expect(
        tester.widget<CupertinoSwitch>(subtitleToggle).onChanged,
        isNotNull,
      );
      expect(cardTitle('Local gallery 0'), findsOneWidget);
      expect(cardTitle('Local gallery 2'), findsNothing);
      await tester.tap(parent);
      await settleNavigation();
      expect(cardTitle('補完されたタイトル'), findsOneWidget);
      expect(cardTitle('Local gallery 1'), findsOneWidget);
      expect(titleRequests, hasLength(1));
      expect(location(), originalPosition);
      blockController.ruleForTitle.remove(japaneseOnlyRule);
      await settleNavigation();
      expect(cardTitle('ブロック対象のタイトル'), findsOneWidget);
      await tester.tap(child);
      await settleNavigation();
      Get.back<void>(id: 2);
      await settleNavigation();
      for (final viewport in [
        const Size(1030, 800),
        const Size(540, 800),
        const Size(800, 540),
      ]) {
        tester.view.physicalSize = viewport * pixelRatio;
        await settleNavigation();
        expect(split, viewport.width == 1030 ? findsOneWidget : findsNothing);
        await tester.tap(cardFinder(visibleCards().first));
        await waitForDetail();
        final openedDetail = tester.element(gallery);
        final mainTitle = find.descendant(
          of: gallery,
          matching: find.byType(GalleryTitle),
        );

        void checkTitles({required bool showJapanese}) {
          expect(tester.element(gallery), same(openedDetail));
          final mainPrefix = showJapanese ? '日本語のテスト' : 'Local gallery';
          expect(
            tester.widget<GalleryTitle>(mainTitle).title,
            startsWith(mainPrefix),
          );
          final originalTitle = find
              .descendant(
                of: gallery,
                matching: find.textContaining('Local gallery'),
              )
              .hitTestable();
          expect(originalTitle, findsOneWidget);
          if (showJapanese) {
            expect(
              tester.getBottomLeft(originalTitle).dy,
              lessThan(tester.getTopLeft(mainTitle).dy),
            );
          } else {
            expect(
              find.descendant(
                of: gallery,
                matching: find.textContaining('日本語のテスト'),
              ),
              findsNothing,
            );
          }
        }

        checkTitles(showJapanese: true);
        settings.showGallerySubtitle = false;
        settings.jpnTitleInGalleryPage = false;
        await tester.pump();
        checkTitles(showJapanese: false);
        settings.showGallerySubtitle = true;
        await tester.pump();
        expect(
          tester.widget<GalleryTitle>(mainTitle).title,
          startsWith('Local gallery'),
        );
        final japaneseSubtitle = find
            .descendant(of: gallery, matching: find.textContaining('日本語のテスト'))
            .hitTestable();
        expect(japaneseSubtitle, findsOneWidget);
        expect(
          tester.getBottomLeft(japaneseSubtitle).dy,
          lessThan(tester.getTopLeft(mainTitle).dy),
        );
        settings.jpnTitleInGalleryPage = true;
        await tester.pump();
        checkTitles(showJapanese: true);
        expect(tester.takeException(), isNull);
        await tester.tap(back.hitTestable());
        await settleNavigation();
        expect(gallery, findsNothing);
      }
      return;
    }
    if (_returnCase.isNotEmpty) {
      expect(split, _returnCase == 'split' ? findsOneWidget : findsNothing);
      final failures = <String>[];

      Future<void> checkMenuPageResize(
        Finder page,
        ScrollPosition position,
        String label,
      ) async {
        final element = tester.element(page);
        final route = ModalRoute.of(element)!;
        expect(route.navigator, same(Get.nestedKey(1)?.currentState));
        final narrow = tester.view.physicalSize;
        final narrowWidth = tester.getSize(page).width;
        final initialOffset = position.pixels;
        expect(initialOffset, greaterThan(0));
        try {
          tester.view.physicalSize =
              const Size(1030, 800) * tester.view.devicePixelRatio;
          await settleNavigation();
          expect(split, findsOneWidget);
          expect(find.byType(EmptyPage), findsOneWidget);
          expect(tester.element(page), same(element));
          expect(ModalRoute.of(tester.element(page)), same(route));
          expect(
            tester.getTopRight(page).dx,
            lessThanOrEqualTo(tester.getTopLeft(split).dx + 1),
          );
          expect(position.pixels, closeTo(initialOffset, 1));
          await sendStatusBarTap();
          await settleNavigation();
          expect(position.pixels, closeTo(initialOffset, 1));
        } finally {
          tester.view.physicalSize = narrow;
          await settleNavigation();
        }
        expect(split, findsNothing);
        expect(tester.element(page), same(element));
        expect(tester.getSize(page).width, closeTo(narrowWidth, 1));
        expect(position.pixels, closeTo(initialOffset, 1));
        debugPrint('N3_MENU_RESIZE $label offset=${position.pixels}');
      }

      Future<void> openSingleHiddenTab(String route) async {
        Get.find<TabHomeController>().tabMap.assignAll({
          for (final tab in kTabNameList) tab: tab != route,
        });
        await settleNavigation();
        final icon = tabPages.iconDatas[route]!.data;
        final button = find.byWidgetPredicate(
          (widget) => widget is FaIcon && widget.icon == icon,
        ).hitTestable();
        expect(button, findsOneWidget);
        await tester.tap(button);
        await settleNavigation();
      }

      Future<void> checkDetailReturn(
        String name, {
        bool viaLink = false,
        String? destination,
        NavigatorState? detailNavigator,
      }) async {
        await tester.drag(
          cardFinder(visibleCards().last),
          const Offset(0, -850),
        );
        await settleNavigation();
        final before = location();
        expect(before.pixels, greaterThan(0), reason: name);
        final visible = visibleCards();
        expect(visible.length, greaterThan(1));
        final linkTarget =
            (visible.last.widget as GalleryItemWidget).galleryProvider.gid;
        await tester.tap(cardFinder(visible.first));
        await waitForDetail();
        if (detailNavigator != null) {
          expect(
            ModalRoute.of(tester.element(gallery))?.navigator,
            same(detailNavigator),
          );
        }
        if (destination != null) {
          expect(
            find.descendant(
              of: back.hitTestable(),
              matching: find.text(destination),
            ),
            findsOneWidget,
          );
          debugPrint('N2_BACK_LABEL $name -> $destination');
        }
        if (viaLink) {
          NavigatorUtil.goGalleryPage(
            url: 'https://e-hentai.org/g/$linkTarget/localfixture/',
            withinGallery: true,
          );
          await waitForDetail();
          expect(
            find.descendant(
              of: gallery,
              matching: find.text(
                'Local gallery ${int.parse(linkTarget!) - 950003000}',
              ),
            ),
            findsOneWidget,
          );
          await tester.tap(back.hitTestable());
          await waitForDetail();
        }
        await tester.tap(back.hitTestable());
        await settleNavigation();
        expect(gallery, findsNothing);
        final afterBack = location();
        await sendStatusBarTap();
        await settleNavigation();
        final afterEvent = location();
        debugPrint(
          'IPAD_STATUS_BAR_RETURN $name before=$before '
          'afterBack=$afterBack afterEvent=$afterEvent',
        );
        if ([afterBack, afterEvent].any(
          (point) =>
              point.gid != before.gid ||
              (point.y - before.y).abs() > 1 ||
              (point.pixels - before.pixels).abs() > 1,
        )) {
          failures.add(name);
        }
      }

      if (_returnCase == 'single' && !_labelOrigins) {
        final entries = Get.find<HistoryController>().histories;
        entries
          ..clear()
          ..addAll([
            for (final (index, item) in items.indexed)
              item.copyWith(lastViewTime: (items.length - index).oN),
          ]);
        final tabMap = Get.find<TabHomeController>().tabMap;
        final previousTabs = Map<String, bool>.of(tabMap);
        addTearDown(() => tabMap.assignAll(previousTabs));
        tabMap[EHRoutes.history] = false;
        tabMap[EHRoutes.download] = false;
        await settleNavigation();
        final menu = find.byIcon(CupertinoIcons.ellipsis_circle).hitTestable();
        expect(menu, findsOneWidget);
        await tester.tap(menu);
        await settleNavigation();
        final historyLabel = L10n.current.tab_history;
        await tester.tap(find.text(historyLabel).hitTestable());
        await settleNavigation();
        final history = find.byType(HistoryTab);
        expect(history, findsOneWidget);
        final historyRoute = ModalRoute.of(tester.element(history))!;
        final historyPosition = listPosition(history, CustomScrollView);
        historyPosition.jumpTo(400);
        await settleNavigation();
        await checkMenuPageResize(history, historyPosition, 'history from More');
        await checkDetailReturn(
          'single history menu',
          destination: historyLabel,
          detailNavigator: Get.nestedKey(RightPaneNavigator.navigatorId)
              ?.currentState,
        );
        expect(RightPaneNavigator.pages, isEmpty);
        expect(ModalRoute.of(tester.element(history)), same(historyRoute));
        expect(historyRoute.isCurrent, isTrue);

        Future<void> closeHistory() async {
          final position = listPosition(history, CustomScrollView);
          position.jumpTo(0);
          await settleNavigation();
          final historyBack = find.descendant(
            of: history,
            matching: navigationBackButtons,
          );
          await tester.tap(historyBack.hitTestable());
          await settleNavigation();
          expect(history, findsNothing);
        }

        await closeHistory();
        await openSingleHiddenTab(EHRoutes.history);
        final shortcutPosition = listPosition(history, CustomScrollView);
        shortcutPosition.jumpTo(400);
        await settleNavigation();
        await checkMenuPageResize(history, shortcutPosition, 'history shortcut');
        await closeHistory();
        tabMap.assignAll(previousTabs);
        await settleNavigation();
      }
      if (_returnCase == 'single') {
        await checkDetailReturn(
          'single gallery',
          destination: L10n.current.tab_gallery,
        );
        final galleryTab = find.descendant(
          of: find.byType(CupertinoTabBar),
          matching: find.text(L10n.current.tab_gallery),
        );
        await tester.tap(galleryTab.hitTestable());
        await settleNavigation();
        expect(location().pixels, closeTo(0, 1), reason: 'explicit tab top');
      }
      for (final type
          in _labelOrigins
              ? const <SearchType>[]
              : [SearchType.normal, SearchType.favorite]) {
        NavigatorUtil.goSearchPage(searchType: type);
        await settleNavigation();
        final search = find.byType(GallerySearchPage);
        expect(search, findsOneWidget);
        final controller = Get.find<SearchPageController>(
          tag: searchPageCtrlTag,
        );
        controller.searchFocusNode.unfocus();
        controller.listType = ListType.gallery;
        controller.change(items, status: RxStatus.success());
        await settleNavigation();
        await checkDetailReturn(
          '$_returnCase ${type.name} search',
          viaLink: _returnCase == 'split' && type == SearchType.normal,
        );
        await tapTitleToTop(search, listPosition(search, CustomScrollView));
        if (type == SearchType.normal) {
          const term = 'Fixture resize selection';
          final searches = Get.find<QuickSearchController>().searchTextList;
          final previousSearches = searches.toList();
          final originalSize = tester.view.physicalSize;
          const wasSplit = _returnCase == 'split';
          const resizedWidth = wasSplit ? 540.0 : 1030.0;
          final searchElement = tester.element(search);
          final searchRoute = ModalRoute.of(searchElement)!;
          final leftNavigator =
              Get.nestedKey(LeftPaneNavigator.navigatorId)?.currentState;
          expect(leftNavigator, isNotNull);
          expect(searchRoute.navigator, same(leftNavigator));

          final quickSearch = find.byType(QuickSearchListPage);
          final quickSearchButton = find.descendant(
            of: search,
            matching: find.byIcon(FontAwesomeIcons.listUl.data),
          ).hitTestable();

          try {
            searches.assignAll([
              term,
              for (var i = 0; i < 40; i++) 'Fixture resize search $i',
            ]);
            await tester.tap(quickSearchButton);
            await settleNavigation();
            final quickSearchRoute = ModalRoute.of(tester.element(quickSearch))!;
            expect(quickSearchRoute.navigator, same(leftNavigator));
            expect(RightPaneNavigator.pages, isEmpty);
            final position = listPosition(quickSearch, CustomScrollView);
            position.jumpTo(400);
            await settleNavigation();

            tester.view.physicalSize =
                const Size(resizedWidth, 800) * tester.view.devicePixelRatio;
            await settleNavigation();
            expect(
              ModalRoute.of(tester.element(quickSearch)),
              same(quickSearchRoute),
            );
            expect(listPosition(quickSearch, CustomScrollView), same(position));
            expect(position.pixels, closeTo(400, 1));
            if (wasSplit) {
              expect(split, findsNothing);
              expect(tester.getSize(quickSearch).width, closeTo(resizedWidth, 1));
            } else {
              expect(split, findsOneWidget);
              expect(find.byType(EmptyPage), findsOneWidget);
              expect(
                tester.getTopRight(quickSearch).dx,
                lessThanOrEqualTo(tester.getTopLeft(split).dx + 1),
              );
            }

            position.jumpTo(0);
            await settleNavigation();
            await tester.tap(find.descendant(
              of: quickSearch,
              matching: find.byKey(const ValueKey(term)),
            ).hitTestable());
            await settleNavigation();
            expect(quickSearch, findsNothing);
            expect(tester.element(search), same(searchElement));
            expect(searchRoute.isCurrent, isTrue);
            expect(RightPaneNavigator.pages, isEmpty);
            expect(controller.searchTextController.text, '$term ');
            expect(
              controller.searchTextController.selection.baseOffset,
              term.length + 1,
            );
            debugPrint(
              'N3_QUICK_SEARCH_LEFT $_returnCase retained route and offset, '
              'original search received term',
            );
          } finally {
            tester.view.physicalSize = originalSize;
            searches.assignAll(previousSearches);
            await settleNavigation();
          }
          controller.searchFocusNode.unfocus();
          await settleNavigation();
        }
        final searchBack = find.descendant(
          of: search,
          matching: navigationBackButtons,
        );
        await tester.tap(searchBack.hitTestable());
        await settleNavigation();
        expect(search, findsNothing);
      }
      if (_returnCase == 'single') {
        for (final (name, label) in [
          ('favorites', L10n.current.tab_favorite),
          ('ranking', L10n.current.tab_toplist),
        ]) {
          final tab = find.descendant(
            of: find.byType(CupertinoTabBar),
            matching: find.text(label),
          );
          await tester.tap(tab.hitTestable());
          await settleNavigation();
          await checkDetailReturn(
            'single $name',
            destination: name == 'ranking'
                ? Get.find<TopListViewController>().getTopListTitle
                : L10n.current.tab_favorite,
          );
        }
      }
      if (!_labelOrigins) {
        Future<void> checkListStatusBar(
          ScrollPosition position,
          String label,
        ) async {
          position.jumpTo(400);
          await settleNavigation();
          expect(position.pixels, closeTo(400, 1), reason: label);
          await sendStatusBarTap();
          await settleNavigation();
          expect(position.pixels, closeTo(400, 1), reason: label);
          debugPrint('N3_STATUS_BAR $label offset=${position.pixels}');
        }

        final quickSearches = Get.find<QuickSearchController>().searchTextList;
        final previousSearches = quickSearches.toList();
        quickSearches.assignAll(List.generate(40, (i) => 'Fixture search $i'));
        addTearDown(() => quickSearches.assignAll(previousSearches));
        const quickSearchNavigator = _returnCase == 'split'
            ? RightPaneNavigator.navigatorId
            : null;
        unawaited(Get.toNamed(EHRoutes.quickSearch, id: quickSearchNavigator));
        await settleNavigation();
        final quickSearch = find.byType(QuickSearchListPage);
        final quickPosition = listPosition(quickSearch, CustomScrollView);
        await checkListStatusBar(quickPosition, 'quick search');
        await tapTitleToTop(quickSearch, quickPosition);
        Get.back(id: quickSearchNavigator);
        await settleNavigation();

        if (_returnCase == 'single') {
          final tasks = Get.find<DownloadController>().dState.galleryTaskMap;
          final previousTasks = Map.of(tasks);
          addTearDown(() => tasks.assignAll(previousTasks));
          tasks.assignAll({
            for (final (i, item) in items.indexed)
              int.parse(item.gid!): GalleryTask(
                gid: int.parse(item.gid!),
                token: item.token!,
                title: 'Fixture download $i',
                dirPath: null,
                fileCount: 1,
                addTime: i,
              ),
          });
          final archives = Get.find<ArchiverDownloadController>().archiverTaskMap;
          final previousArchives = Map.of(archives);
          addTearDown(() => archives
            ..clear()
            ..addAll(previousArchives));
          archives
            ..clear()
            ..addEntries([
              for (var i = 0; i < 40; i++)
                MapEntry(
                  'fixture-archive-$i',
                  DownloadArchiverTaskInfo(
                    tag: 'fixture-archive-$i',
                    title: 'Fixture archive $i',
                  ),
                ),
            ]);
          final downloads = Get.find<DownloadViewController>();
          expect(
            GetInstance().getInstanceInfo<DownloadViewController>().isPermanent,
            isTrue,
          );
          final previousType = downloads.viewType;
          addTearDown(() => downloads.viewType = previousType);
          downloads.viewType = DownloadType.gallery;
          Finder bottomTab(String label) => find.descendant(
            of: find.byType(CupertinoTabBar),
            matching: find.text(label),
          ).hitTestable();
          final galleryDownloads = find.byType(DownloadGalleryView);
          final segments = find.byType(
            CupertinoSlidingSegmentedControl<DownloadType>,
          );
          Finder segment(String label) => find.descendant(
            of: segments,
            matching: find.text(label),
          ).hitTestable();
          final gallerySegment = segment(L10n.current.tab_gallery);
          final archiverSegment = segment(L10n.current.p_Archiver);
          final downloadLabel = L10n.current.tab_download;

          await tester.tap(bottomTab(L10n.current.tab_gallery));
          await settleNavigation();
          final tabMap = Get.find<TabHomeController>().tabMap;
          final previousTabs = Map<String, bool>.of(tabMap);
          addTearDown(() => tabMap.assignAll(previousTabs));
          tabMap[EHRoutes.history] = false;
          tabMap[EHRoutes.download] = false;
          await settleNavigation();
          await tester.tap(
            find.byIcon(CupertinoIcons.ellipsis_circle).hitTestable(),
          );
          await settleNavigation();
          await tester.tap(find.text(downloadLabel).hitTestable());
          await settleNavigation();
          final downloadPage = find.byType(DownloadTab);
          final downloadBack = find.descendant(
            of: downloadPage,
            matching: navigationBackButtons,
          ).hitTestable();
          final menuPosition = listPosition(galleryDownloads, ListView);
          await checkListStatusBar(menuPosition, 'downloads from More');
          await checkMenuPageResize(
            downloadPage, menuPosition, 'downloads from More',
          );
          await tester.tap(gallerySegment);
          await settleNavigation();
          expect(menuPosition.pixels, closeTo(0, 1));
          await tester.tap(downloadBack);
          await settleNavigation();
          expect(galleryDownloads, findsNothing);

          await openSingleHiddenTab(EHRoutes.download);
          final shortcutPosition = listPosition(galleryDownloads, ListView);
          shortcutPosition.jumpTo(400);
          await settleNavigation();
          await checkMenuPageResize(
            downloadPage, shortcutPosition, 'downloads shortcut',
          );
          await tester.tap(downloadBack);
          await settleNavigation();
          expect(galleryDownloads, findsNothing);
          tabMap.assignAll(previousTabs);
          await settleNavigation();

          final downloadTab = bottomTab(downloadLabel);
          await tester.tap(downloadTab);
          await settleNavigation();
          expect(Get.find<DownloadViewController>(), same(downloads));
          final galleryPosition = listPosition(galleryDownloads, ListView);
          await checkListStatusBar(galleryPosition, 'downloads tab');
          await tester.tap(gallerySegment);
          await settleNavigation();
          expect(galleryPosition.pixels, closeTo(0, 1));
          expect(downloads.viewType, DownloadType.gallery);
          final hideOnScroll = settings.hideTopBarOnScroll;
          addTearDown(() => settings.hideTopBarOnScroll = hideOnScroll);
          settings.hideTopBarOnScroll = true;
          await settleNavigation();
          await tester.drag(galleryDownloads, const Offset(0, -300));
          await settleNavigation();
          expect(galleryPosition.pixels, greaterThan(80));
          expect(gallerySegment, findsNothing);
          galleryPosition.jumpTo(galleryPosition.maxScrollExtent - 50);
          await tester.pump();
          await tester.fling(galleryDownloads, const Offset(0, -250), 1200);
          await settleNavigation();
          expect(gallerySegment, findsNothing, reason: 'bottom rebound keeps the toolbar hidden');
          await tester.drag(galleryDownloads, const Offset(0, 60));
          await settleNavigation();
          expect(gallerySegment, findsOneWidget);
          expect(listPosition(galleryDownloads, ListView), same(galleryPosition));
          galleryPosition.jumpTo(400);
          await tester.pump();
          await tester.drag(galleryDownloads, const Offset(0, -250));
          await settleNavigation();
          expect(gallerySegment, findsNothing);
          final notificationContext = galleryPosition.context.notificationContext!;
          ScrollMetricsNotification(
            metrics: FixedScrollMetrics(
              minScrollExtent: 0,
              maxScrollExtent: 0,
              pixels: 0,
              viewportDimension: galleryPosition.viewportDimension,
              axisDirection: AxisDirection.down,
              devicePixelRatio: galleryPosition.devicePixelRatio,
            ),
            context: notificationContext,
          ).dispatch(notificationContext);
          await settleNavigation();
          expect(gallerySegment, findsOneWidget);
          debugPrint('I2 download toolbar returns when layout removes the scroll range');
          settings.hideTopBarOnScroll = false;
          await settleNavigation();
          expect(gallerySegment, findsOneWidget);
          debugPrint('I2 download toolbar follows scroll toggle, list retained');
          galleryPosition.jumpTo(400);

          await tester.tap(archiverSegment);
          await settleNavigation();
          expect(downloads.viewType, DownloadType.archiver);
          final archivePosition = listPosition(
            find.byType(DownloadArchiverView),
            AnimatedList,
          );
          archivePosition.jumpTo(500);
          await settleNavigation();
          await tester.dragFrom(
            tester.getCenter(archiverSegment),
            tester.getCenter(gallerySegment) - tester.getCenter(archiverSegment),
          );
          await settleNavigation();
          expect(downloads.viewType, DownloadType.gallery);
          expect(galleryPosition.pixels, closeTo(400, 1));
          await tester.tap(downloadTab.hitTestable());
          await settleNavigation();
          expect(galleryPosition.pixels, closeTo(0, 1));

          await tester.tap(archiverSegment);
          await settleNavigation();
          expect(archivePosition.pixels, closeTo(500, 1));
          await tester.tap(archiverSegment);
          await settleNavigation();
          expect(archivePosition.pixels, closeTo(0, 1));
          expect(downloads.viewType, DownloadType.archiver);
          debugPrint('N3_EXPLICIT_TOP downloads from More, segments and bottom tab');
        }
      }
      expect(failures, isEmpty);
      expect(tester.takeException(), isNull);
      return;
    }

    final insets = await const MethodChannel(
      'eros_fe/window_layout',
    ).invokeMapMethod<String, double>('windowControlInsets');
    expect(insets, isNotNull);
    Finder groupLabelFor(String label) => find.descendant(
      of: find.byType(CustomTabBar),
      matching: find.text(label),
    );
    final groupLabel = groupLabelFor(groups.first.name);
    final tabBar = find.byType(LinkScrollBar);
    final indicatorCanvas = find.descendant(
      of: tabBar,
      matching: find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.foregroundPainter != null,
      ),
    );
    final groupMenu = find.descendant(
      of: find.byType(CustomTabBar),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is FaIcon && widget.icon == FontAwesomeIcons.bars.data,
      ),
    );
    ({double gap, double labelOffset}) checkGroupLayout() {
      final row = tester.getRect(find.byType(CustomTabBar));
      final label = tester.getRect(groupLabel);
      final indicatorBottom = tester.getRect(indicatorCanvas).bottom;
      final gap =
          indicatorBottom -
          tester.widget<LinkScrollBar>(tabBar).indicatorHeight -
          label.bottom;
      expect(row.height, closeTo(38, 0.5));
      expect(indicatorBottom, closeTo(row.bottom, 0.5));
      expect(gap, inInclusiveRange(0, 9));
      expect(tester.getCenter(groupMenu).dy, closeTo(label.center.dy, 1));
      return (gap: gap, labelOffset: label.center.dy - row.top);
    }

    Future<void> checkGroupSwitching(String layout) async {
      final controller = Get.find<CustomTabbarController>();
      for (final group in [...groups.skip(1), groups.first]) {
        final label = groupLabelFor(group.name);
        expect(label.hitTestable(), findsOneWidget, reason: layout);
        await tester.tap(label);
        await tester.pump(const Duration(milliseconds: 500));
        for (
          var frame = 0;
          frame < 15 && controller.currProfileUuid != group.uuid;
          frame++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          tester.widget<Text>(label).style?.color,
          CupertinoDynamicColor.resolve(
            CupertinoColors.activeBlue,
            tester.element(label),
          ),
          reason: '$layout: ${group.name} label became selected',
        );
        expect(
          controller.currProfileUuid,
          group.uuid,
          reason:
              '$layout: switched to ${group.name}, attached positions: '
              '${controller.pageController.positions.length}',
        );
        await settleNavigation();
      }
      debugPrint('IPAD_GROUP_SWITCH $layout: ${groups.length} groups passed');
    }

    Future<void> checkGroupManagementBack(String layout) async {
      expect(groupMenu.hitTestable(), findsOneWidget, reason: layout);
      await tester.tap(groupMenu);
      await settleNavigation();
      final profiles = find.byType(CustomProfilesPage);
      expect(profiles, findsOneWidget, reason: layout);
      final profilesBack = find.descendant(
        of: profiles,
        matching: navigationBackButtons,
      );
      expect(profilesBack.hitTestable(), findsOneWidget, reason: layout);
      final leftInset = insets!['left']!;
      expect(
        tester.getTopLeft(profilesBack).dx - tester.getTopLeft(profiles).dx,
        closeTo(
          leftInset + tester.view.padding.left / tester.view.devicePixelRatio,
          0.5,
        ),
      );
      await tester.tap(profilesBack.hitTestable());
      await settleNavigation();
      expect(profiles, findsNothing, reason: layout);
      debugPrint('IPAD_GROUP_MANAGEMENT_BACK $layout: passed');
    }

    if (_rightPaneFlow) {
      final wide = tester.view.physicalSize;
      final narrow = const Size(540, 800) * tester.view.devicePixelRatio;
      final profiles = find.byType(CustomProfilesPage);
      final editor = find.byType(CustomProfileSettingPage);
      final comments = find.byType(CommentPage);
      Finder backOn(Finder page) => find
          .descendant(of: page, matching: navigationBackButtons)
          .hitTestable();
      void expectLabel(Finder button, String label) {
        expect(button, findsOneWidget);
        if (label.isNotEmpty) {
          expect(
            find.descendant(of: button, matching: find.text(label)),
            findsOneWidget,
          );
        }
        if (label.isEmpty) {
          expect(
            find.descendant(
              of: button,
              matching: find.byWidgetPredicate(
                (w) => w is Text && (w.data?.isNotEmpty ?? false),
              ),
            ),
            findsNothing,
          );
        }
        debugPrint('N2_BACK_LABEL ${label.isEmpty ? "arrow" : label}');
      }

      Future<void> resize(Size size) async {
        tester.view.physicalSize = size;
        await settleNavigation();
      }

      settings.showComments = true;
      settings.showOnlyUploaderComment = false;
      settings.filterCommentsByScore = false;
      final originalLocation = location();
      final galleryFinder = cardFinder(visibleCards().first);
      await tester.tap(galleryFinder);
      await waitForDetail();
      final firstRoute = ModalRoute.of(tester.element(gallery))!;
      expectLabel(back.hitTestable(), '');
      await resize(narrow);
      expectLabel(back.hitTestable(), L10n.current.tab_gallery);
      expect(ModalRoute.of(tester.element(gallery)), same(firstRoute));
      await resize(wide);

      final commentTitle = find.descendant(
        of: gallery,
        matching: find.text(L10n.current.gallery_comments),
      );
      final scroll = find
          .descendant(
            of: gallery,
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            ),
          )
          .first;
      if (commentTitle.hitTestable().evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          commentTitle,
          130,
          scrollable: scroll,
          maxScrolls: 20,
        );
      }
      await tester.tap(commentTitle.hitTestable());
      await settleNavigation();
      final commentState = tester.state(comments);
      expectLabel(backOn(comments), L10n.current.back);
      final link = find.descendant(
        of: comments,
        matching: find.byWidgetPredicate(
          (w) =>
              w is RichText && w.text.toPlainText() == 'Open fixture gallery',
        ),
      );
      expect(link.hitTestable(), findsOneWidget);
      await resize(narrow);
      expect(tester.state(comments), same(commentState));
      expectLabel(backOn(comments), L10n.current.back);
      await resize(const Size(800, 540) * tester.view.devicePixelRatio);
      await tester.tapAt(tester.getTopLeft(link) + const Offset(12, 8));
      await waitForDetail();
      final linkedRoute = ModalRoute.of(tester.element(gallery))!;
      expect(linkedRoute.settings.arguments, '950003001');
      expectLabel(back.hitTestable(), L10n.current.gallery_comments);
      await resize(wide);
      expect(ModalRoute.of(tester.element(gallery)), same(linkedRoute));
      final commentA = Get.find<CommentController>(tag: '950003000');
      final commentB = Get.find<CommentController>(tag: '950003001');
      expect(commentA.comments?.single.text, 'Open fixture gallery');
      expect(commentB.comments?.single.text, 'Comment for gallery B');
      await tester.tap(back.hitTestable());
      await settleNavigation();
      expect(tester.state(comments), same(commentState));
      expect(link.hitTestable(), findsOneWidget);
      final sourceComments = commentA.comments!;
      final originalComment = sourceComments.single;
      sourceComments.addAll([
        for (var i = 0; i < 25; i++)
          GalleryComment(
            id: '${i + 10}',
            name: 'Fixture user',
            time: originalComment.time,
            score: '5',
            textList: ['Fixture comment $i'],
            element: html.parseFragment('<div>Fixture comment $i</div>')
                .children.single,
          ),
      ]);
      await settleNavigation();
      final commentPosition = listPosition(comments, CustomScrollView);
      commentPosition.jumpTo(400);
      await settleNavigation();
      await tapTitleToTop(comments, commentPosition);
      sourceComments.removeRange(1, sourceComments.length);
      await settleNavigation();
      expect(
        find.text('Comment for gallery B', findRichText: true),
        findsNothing,
      );
      await tester.tap(backOn(comments));
      await waitForDetail();
      expect(ModalRoute.of(tester.element(gallery)), same(firstRoute));
      debugPrint(
        'N2_GALLERY details and original comments survived resizing and return',
      );
      await tester.tap(commentTitle.hitTestable());
      await settleNavigation();
      expect(RightPaneNavigator.pages.map((route) => route.settings.name), [
        EHRoutes.galleryPage,
        EHRoutes.galleryComment,
      ]);

      final commentRoute = ModalRoute.of(tester.element(comments))!;
      final resolvedImage = Completer<GalleryImage>();
      final started = Completer<void>();
      final followLink = NavigatorUtil.goGalleryPage(
        url: 'https://e-hentai.org/s/n2fixture/950003003-1',
        withinGallery: true,
        sourceRoute: commentRoute,
        resolveImagePage: (_) {
          started.complete();
          return resolvedImage.future;
        },
      );
      await started.future.timeout(const Duration(seconds: 5));
      await tester.tap(groupMenu.hitTestable());
      await settleNavigation();
      final group = find
          .descendant(of: profiles, matching: find.text(groups[1].name))
          .hitTestable();
      await tester.tap(group);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(gallery, findsNothing);
      expect(comments, findsNothing);
      await settleNavigation();
      expect(RightPaneNavigator.pages.map((route) => route.settings.name), [
        EHRoutes.customProfileSetting,
      ]);
      expect(firstRoute.isActive, isFalse);
      expect(Get.find<ControllerTagService>().currGid, isEmpty);
      resolvedImage.complete(
        const GalleryImage(gid: '950003003', token: 'localfixture', ser: 1),
      );
      await followLink.timeout(const Duration(seconds: 5));
      expect(
        RightPaneNavigator.pages.single.settings.name,
        EHRoutes.customProfileSetting,
      );
      expect(Get.find<ControllerTagService>().currGid, isEmpty);
      debugPrint(
        'P2_COMMENT_LINK discarded resolved link after switching workflows',
      );
      await resize(narrow);
      await tester.tap(backOn(editor));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(gallery, findsNothing);
      await settleNavigation();
      expect(group, findsOneWidget);
      await tester.tap(backOn(profiles));
      await settleNavigation();
      expect(location(), originalLocation);
      expect(_FixtureList.firstLoads[_profileId], 1);
      debugPrint(
        'N2_REPLACE old gallery absent from group transition; left list retained',
      );

      final l10n = L10n.current;
      await resize(wide);
      await tester.tap(groupMenu.hitTestable());
      await settleNavigation();
      await tester.tap(group);
      await settleNavigation();
      await tester.tap(backOn(profiles));
      await settleNavigation();
      expect(profiles, findsNothing);
      await resize(narrow);
      expectLabel(backOn(editor), l10n.group);
      await tester.tap(backOn(editor));
      await settleNavigation();
      expect(group, findsOneWidget);
      await tester.tap(backOn(profiles));
      await settleNavigation();
      Get.find<CustomTabbarController>().toEditPage(uuid: groups[1].uuid);
      await settleNavigation();
      expectLabel(backOn(editor), l10n.tab_gallery);
      await tester.tap(backOn(editor));
      await settleNavigation();
      expect(profiles, findsNothing);
      expect(groupMenu.hitTestable(), findsOneWidget);
      debugPrint('N2_BACK_LABEL group sources passed');

      final settingsTab = find
          .descendant(
            of: find.byType(CupertinoTabBar),
            matching: find.text(l10n.tab_setting),
          )
          .hitTestable();
      await tester.tap(settingsTab);
      await settleNavigation();
      await tester.tap(find.text(l10n.layout).hitTestable());
      await settleNavigation();
      expect(
        RightPaneNavigator.pages.single.settings.name,
        EHRoutes.layoutSetting,
      );
      final layout = RightPaneNavigator.pages.single;
      expectLabel(
        find
            .byWidgetPredicate(
              (widget) =>
                  widget is CupertinoNavigationBarBackButton ||
                  widget.key == NavigationBackLabel.longTitleButtonKey,
            )
            .hitTestable()
            .last,
        l10n.tab_setting,
      );
      await tester.tap(find.text(l10n.tabbar_setting).hitTestable());
      await settleNavigation();
      final child = RightPaneNavigator.pages.last;
      expect(child.settings.name, EHRoutes.pageSetting);
      expectLabel(
        find
            .byWidgetPredicate(
              (widget) =>
                  widget is CupertinoNavigationBarBackButton ||
                  widget.key == NavigationBackLabel.longTitleButtonKey,
            )
            .hitTestable()
            .last,
        l10n.layout,
      );
      await resize(wide);
      expect(RightPaneNavigator.pages.last, same(child));
      final currentBack = find
          .byType(CupertinoNavigationBarBackButton)
          .hitTestable();
      expectLabel(currentBack.last, '');
      await tester.tap(currentBack.last);
      await settleNavigation();
      expect(RightPaneNavigator.pages.single, same(layout));
      await resize(narrow);
      await tester.tap(currentBack.last);
      await settleNavigation();
      expect(RightPaneNavigator.pages, isEmpty);
      expect(find.text(l10n.layout).hitTestable(), findsOneWidget);

      Future<void> openSetting(String label) async {
        final tile = find.text(label).hitTestable();
        expect(tile, findsOneWidget);
        await tester.tap(tile);
        await settleNavigation();
      }

      const originalRule = 'N2 fixture block rule';
      const savedRule = 'N2 saved block rule';
      final blocker = Get.find<BlockController>();
      blocker.addBlockRule(
        BlockRule(blockType: 'title', ruleText: originalRule),
      );
      await openSetting(l10n.advanced);
      await openSetting(l10n.blockers);
      await openSetting(l10n.block_rules);
      final rulesRoute = RightPaneNavigator.pages.last;
      await openSetting(originalRule);
      final input = find.byType(CupertinoTextField).hitTestable();
      expect(
        tester.widget<CupertinoTextField>(input).controller?.text,
        originalRule,
      );
      await tester.enterText(input, savedRule);
      FocusManager.instance.primaryFocus?.unfocus();
      await resize(wide);
      final save = find.byIcon(CupertinoIcons.check_mark_circled).hitTestable();
      await tester.tap(save);
      await settleNavigation();
      expect(RightPaneNavigator.pages.last, same(rulesRoute));
      await openSetting(savedRule);
      await tester.enterText(input, 'N2 cancelled block rule');
      FocusManager.instance.primaryFocus?.unfocus();
      await resize(narrow);
      await tester.tap(currentBack.last);
      await settleNavigation();
      expect(RightPaneNavigator.pages.last, same(rulesRoute));
      expect(find.text(savedRule).hitTestable(), findsOneWidget);
      expect(find.text('N2 cancelled block rule'), findsNothing);
      debugPrint(
        'N2_SETTINGS nested settings returned in order; save and cancel passed',
      );
      expect(tester.takeException(), isNull);
      return;
    }

    if (_groupResize) {
      expect(split, findsOneWidget);
      final wideSize = tester.view.physicalSize;
      final pixelRatio = tester.view.devicePixelRatio;
      final narrowSize = Size(540 * pixelRatio, 800 * pixelRatio);
      final controller = Get.find<CustomTabbarController>();
      final profileBefore = controller.currProfileUuid;
      expect(profileBefore, groups[initialGroupIndex].uuid);
      final fixture = Get.find<CustomSubListController>(tag: profileBefore);
      await tester.drag(cardFinder(visibleCards()[1]), const Offset(0, -460));
      await settleNavigation();
      final before = location();
      expect(before.pixels, greaterThan(100));
      final initialLoads = Map.of(_FixtureList.firstLoads);
      expect(initialLoads[profileBefore], 1);

      final profiles = find.byType(CustomProfilesPage);
      final editor = find.byType(CustomProfileSettingPage);
      Finder backOn(Finder page) => find
          .descendant(of: page, matching: navigationBackButtons)
          .hitTestable();

      await tester.tap(groupMenu.hitTestable());
      await settleNavigation();
      final target = groups[1];
      final targetGroup = find
          .descendant(of: profiles, matching: find.text(target.name))
          .hitTestable();
      final label = find.descendant(
        of: find.descendant(of: profiles, matching: find.byType(Slidable)),
        matching: find.text(target.name),
      );
      final listSize = find.ancestor(
        of: label,
        matching: find.byType(AnimatedSize),
      );
      final profilesElement = tester.element(profiles);
      final listInsets =
          tester.getSize(profiles).width - tester.getSize(listSize).width;
      final labelLeft = tester.getTopLeft(label).dx;
      tester.view.physicalSize = narrowSize;
      await tester.pump();
      expect(split, findsNothing);
      expect(tester.element(profiles), same(profilesElement));
      expect(editor, findsNothing);
      final expectedWidth = tester.getSize(profiles).width - listInsets;
      final firstWidth = tester.getSize(listSize).width;
      final firstLabelLeft = tester.getTopLeft(label).dx;
      debugPrint(
        'IPAD_N1_GROUP_LIST_RESIZE firstFrameWidth=$firstWidth '
        'expectedWidth=$expectedWidth labelX=$firstLabelLeft previousX=$labelLeft',
      );
      expect(firstWidth, closeTo(expectedWidth, 0.5));
      expect(firstLabelLeft, closeTo(labelLeft, 0.5));
      tester.view.physicalSize = wideSize;
      await settleNavigation();
      final rightPaneX = tester.getTopLeft(find.byType(EmptyPage)).dx;
      final groupsX = tester.getTopLeft(profiles).dx;

      Future<void> sampleTransition() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 75));
      }

      Future<void> checkEditorTransition(
        AnimationStatus status, {
        required bool wide,
      }) async {
        await sampleTransition();
        expect(editor, findsOneWidget);
        expect(profiles, findsOneWidget);
        final animation = ModalRoute.of(tester.element(editor))!.animation!;
        expect(animation.status, status);
        expect(animation.value, allOf(greaterThan(0), lessThan(1)));
        final inFlightFade = find.ancestor(
          of: editor,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is FadeTransition &&
                widget.opacity.status == status &&
                widget.opacity.value > 0 &&
                widget.opacity.value < 1,
          ),
        );
        final editorX = tester.getTopLeft(editor).dx;
        final backgroundX = tester.getTopLeft(profiles).dx;
        if (wide) {
          expect(inFlightFade, findsOneWidget);
          expect(editorX, closeTo(rightPaneX, 0.5));
          expect(
            tester.getTopLeft(find.byType(EmptyPage)).dx,
            closeTo(rightPaneX, 0.5),
          );
          expect(backgroundX, closeTo(groupsX, 0.5));
        } else {
          expect(inFlightFade, findsNothing);
          expect(targetGroup, findsNothing);
          expect(find.byType(EmptyPage), findsNothing);
          expect(editorX, allOf(greaterThan(0), lessThan(540)));
          expect(backgroundX, lessThan(0));
        }
        debugPrint(
          'IPAD_N1_TRANSITION ${wide ? 'split fade' : 'single Cupertino slide'} '
          '${status.name}: editorX=$editorX groupsX=$backgroundX',
        );
      }

      await tester.tap(targetGroup);
      await checkEditorTransition(AnimationStatus.forward, wide: true);
      await settleNavigation();
      final editorState = tester.state(editor);
      final name = find
          .descendant(of: editor, matching: find.byType(CupertinoTextField))
          .first;
      expect(
        tester.widget<CupertinoTextField>(name).controller!.text,
        target.name,
      );
      const draft = 'N1 unsaved draft';
      await tester.enterText(name, draft);
      FocusManager.instance.primaryFocus?.unfocus();
      await settleNavigation();

      Future<void> resize(Size size, {required bool wide}) async {
        tester.view.physicalSize = size;
        await settleNavigation();
        expect(split, wide ? findsOneWidget : findsNothing);
        expect(targetGroup, wide ? findsOneWidget : findsNothing);
        expect(backOn(editor), findsOneWidget);
        expect(tester.state(editor), same(editorState));
        expect(tester.widget<CupertinoTextField>(name).controller!.text, draft);
        expect(_FixtureList.firstLoads, initialLoads);
        debugPrint(
          'IPAD_N1_RESIZE ${wide ? 'split' : 'single'}: draft retained',
        );
      }

      await resize(narrowSize, wide: false);
      await resize(wideSize, wide: true);
      await tester.tap(backOn(editor));
      await checkEditorTransition(AnimationStatus.reverse, wide: true);
      await settleNavigation();
      expect(editor, findsNothing);
      expect(targetGroup, findsOneWidget);
      await tester.tap(backOn(profiles));
      await settleNavigation();
      expect(profiles, findsNothing);
      expect(controller.currProfileUuid, profileBefore);
      expect(
        Get.find<CustomSubListController>(tag: profileBefore),
        same(fixture),
      );
      final after = location();
      expect(after.gid, before.gid);
      expect(after.y, closeTo(before.y, 1));
      expect(after.pixels, closeTo(before.pixels, 1));
      expect(_FixtureList.firstLoads, initialLoads);
      debugPrint(
        'IPAD_N1_GALLERY before=$before after=$after firstLoads=$initialLoads',
      );

      // Also start from a compact window and back out while still compact.
      tester.view.physicalSize = narrowSize;
      await settleNavigation();
      await tester.tap(groupMenu.hitTestable());
      await sampleTransition();
      expect(
        tester.getTopLeft(profiles).dx,
        allOf(greaterThan(0), lessThan(540)),
      );
      debugPrint('IPAD_N1_REFERENCE gallery -> groups slides from the right');
      await settleNavigation();
      await tester.tap(targetGroup);
      await checkEditorTransition(AnimationStatus.forward, wide: false);
      await settleNavigation();
      final editorScroll = find.descendant(
        of: editor,
        matching: find.byType(CustomScrollView),
      );
      final viewportBeforeKeyboard = tester.getRect(editorScroll);
      await tester.enterText(name, draft);
      await tester.pump();
      addTearDown(tester.view.resetViewInsets);
      for (final inset in [300.0, 150.0, 0.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset * pixelRatio);
        await tester.pump();
        expect(tester.getRect(editorScroll), viewportBeforeKeyboard);
        expect(
          tester.widget<CupertinoTextField>(name).scrollPadding.bottom,
          20 + inset,
        );
        expect(tester.widget<CupertinoTextField>(name).controller!.text, draft);
      }
      debugPrint(
        'IPAD_N1_KEYBOARD_NAME viewport retained through insets 300 -> 150 -> 0',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.tap(backOn(editor));
      await checkEditorTransition(AnimationStatus.reverse, wide: false);
      // Let the app finish the transition without requesting another frame.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 700)),
      );
      expect(editor, findsNothing);
      expect(targetGroup, findsOneWidget, reason: 'return unlocks the list');
      expect(
        backOn(profiles),
        findsOneWidget,
        reason: 'return unlocks the toolbar',
      );
      debugPrint(
        'IPAD_N1_COMPACT_INPUT list and toolbar available without a resize',
      );
      await tester.tap(backOn(profiles));
      await sampleTransition();
      expect(
        tester.getTopLeft(profiles).dx,
        allOf(greaterThan(0), lessThan(540)),
      );
      debugPrint('IPAD_N1_REFERENCE groups -> gallery slides to the right');
      await settleNavigation();
      expect(profiles, findsNothing);
      expect(cards.hitTestable(), findsWidgets);
      expect(controller.currProfileUuid, profileBefore);
      expect(_FixtureList.firstLoads, initialLoads);
      debugPrint('IPAD_N1_COMPACT_BACK editor -> groups -> gallery');
      expect(tester.takeException(), isNull);
      return;
    }

    if (_coldNarrow) {
      expect(split, findsNothing);
      checkGroupLayout();
      const layout = '540 pt single-column cold launch';
      await checkGroupManagementBack(layout);
      await checkGroupSwitching(layout);
      expect(tester.takeException(), isNull);
      return;
    }

    expect(split, findsOneWidget);
    final wideGroup = checkGroupLayout();
    final toolbarTop = MediaQuery.paddingOf(
      tester.element(find.byType(TabHomeLarge)),
    ).top;
    final toolbar = find.descendant(
      of: find.byType(CustomTabbarList),
      matching: find.byType(CupertinoNavigationBar),
    );
    Finder inToolbar(Finder child) =>
        find.descendant(of: toolbar, matching: child);
    final title = inToolbar(find.text(L10n.current.tab_gallery));
    final search = inToolbar(find.byIcon(CupertinoIcons.search));
    final jump = inToolbar(find.byIcon(CupertinoIcons.arrow_uturn_down_circle));
    expect(
      MediaQuery.paddingOf(tester.element(toolbar)).top,
      closeTo(toolbarTop, 0.5),
    );
    expect(
      tester.getCenter(groupLabel).dy,
      greaterThan(tester.getCenter(title).dy),
    );

    void checkLeading(Finder icon) {
      expect(icon.hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(icon).dx,
        greaterThanOrEqualTo(insets!['left']! + 8),
      );
      expect(tester.getTopLeft(icon).dy, greaterThanOrEqualTo(toolbarTop));
      for (final item in [title, search, jump]) {
        expect(
          tester.getCenter(icon).dy,
          closeTo(tester.getCenter(item).dy, 1),
        );
      }
    }

    final tabMap = Get.find<TabHomeController>().tabMap;
    final previousTabs = Map<String, bool>.of(tabMap);
    addTearDown(() => tabMap.assignAll(previousTabs));
    tabMap.assignAll({for (final tab in previousTabs.keys) tab: true});
    tabMap[EHRoutes.history] = false;
    await settleNavigation();
    checkLeading(
      inToolbar(
        find.byWidgetPredicate(
          (widget) =>
              widget is FaIcon && widget.icon == FontAwesomeIcons.history.data,
        ),
      ),
    );
    tabMap[EHRoutes.download] = false;
    await settleNavigation();
    checkLeading(inToolbar(find.byIcon(CupertinoIcons.ellipsis_circle)));
    tabMap.assignAll(previousTabs);
    await settleNavigation();

    final failures = <String>[];
    for (final replace in [false, true]) {
      final path = replace
          ? 'drag divider, replace detail then back'
          : 'open detail then back';
      await tester.drag(cardFinder(visibleCards().last), const Offset(0, -850));
      await settleNavigation();
      final before = location();
      expect(before.pixels, greaterThan(0));

      final visible = visibleCards();
      expect(visible.length, greaterThan(1));
      final firstGid =
          (visible[1].widget as GalleryItemWidget).galleryProvider.gid;
      await tester.tap(cardFinder(visible[1]));
      await waitForDetail();
      expect(tester.getTopLeft(back).dy, greaterThanOrEqualTo(toolbarTop));
      var expectedAfterBack = before;
      if (replace) {
        final firstDetail = tester.element(gallery);
        final handle = find.byKey(ResizableSplitView.handleKey);
        expect(handle, findsOneWidget);
        final initialX = tester.getTopLeft(handle).dx;
        final drag = await tester.startGesture(tester.getCenter(handle));
        await drag.moveBy(const Offset(40, 0));
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getTopLeft(handle).dx, closeTo(initialX + 40, 1));
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.getTopLeft(handle).dx, closeTo(initialX + 40, 1));
        await drag.up();
        await settleNavigation();
        expect(tester.getTopLeft(handle).dx, closeTo(initialX + 40, 1));
        expect(tester.element(gallery), same(firstDetail));
        expectedAfterBack = location();
        expect(expectedAfterBack.pixels, closeTo(before.pixels, 1));
        final replacement = visibleCards().firstWhere(
          (card) =>
              (card.widget as GalleryItemWidget).galleryProvider.gid !=
              firstGid,
        );
        await tester.tap(cardFinder(replacement));
        await waitForDetail();
        expect(tester.element(gallery), isNot(same(firstDetail)));
        final replacementError = tester.takeException();
        if (replacementError != null) {
          failures.add('$path during replacement: $replacementError');
        }
      }

      await tester.tap(back);
      await tester.pump();
      // The native event arrived after the back transition on the test iPad.
      await tester.pump(const Duration(milliseconds: 350));
      await sendStatusBarTap();
      await settleNavigation();
      expect(gallery, findsNothing);
      expect(find.byType(EmptyPage), findsOneWidget);
      final after = location();
      final backError = tester.takeException();
      final positionMatches =
          expectedAfterBack.gid == after.gid &&
          (expectedAfterBack.y - after.y).abs() < 1 &&
          (expectedAfterBack.pixels - after.pixels).abs() < 1;
      debugPrint(
        'IPAD_GALLERY_BACK $path before=$before after=$after error=$backError',
      );
      if (!positionMatches) {
        failures.add('$path position: $expectedAfterBack -> $after');
      }
      if (backError != null) {
        failures.add('$path after back: $backError');
      }
    }
    expect(failures, isEmpty);
    final middle = location();
    Get.toNamed<void>(EHRoutes.history, id: 1);
    await settleNavigation();
    final history = find.byType(HistoryTab);
    final historyBack = find.descendant(
      of: history,
      matching: navigationBackButtons,
    );
    expect(historyBack.hitTestable(), findsOneWidget);
    await tester.tap(historyBack.hitTestable());
    await settleNavigation();
    await sendStatusBarTap();
    await settleNavigation();
    expect(history, findsNothing);
    expect(location(), middle);

    await tester.tap(title);
    await settleNavigation();
    expect(location().pixels, closeTo(0, 1));
    expect(tester.takeException(), isNull);

    await checkGroupManagementBack('split view');

    // A narrow iPad window uses the full-width details route.
    final wideSize = tester.view.physicalSize;
    final pixelRatio = tester.view.devicePixelRatio;
    tester.view.physicalSize = Size(540 * pixelRatio, 800 * pixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await settleNavigation();
    expect(split, findsNothing);
    final narrowGroup = checkGroupLayout();
    expect(narrowGroup.gap, closeTo(wideGroup.gap, 0.5));
    expect(narrowGroup.labelOffset, closeTo(wideGroup.labelOffset, 0.5));
    await tester.tap(cardFinder(visibleCards().first));
    await settleNavigation();
    expect(back.hitTestable(), findsOneWidget);
    final leftInset = insets!['left']!;
    expect(
      tester.getTopLeft(back).dx - tester.getTopLeft(gallery).dx,
      closeTo(
        leftInset + tester.view.padding.left / tester.view.devicePixelRatio,
        0.5,
      ),
    );
    await tester.tap(back);
    await settleNavigation();
    expect(gallery, findsNothing);
    tester.view.physicalSize = wideSize;
    await settleNavigation();
    expect(split, findsOneWidget);
    final expandedGroup = checkGroupLayout();
    expect(expandedGroup.gap, closeTo(wideGroup.gap, 0.5));
    expect(expandedGroup.labelOffset, closeTo(wideGroup.labelOffset, 0.5));
    await checkGroupManagementBack('expanded split view');
    await checkGroupSwitching('expanded split view');
    expect(tester.takeException(), isNull);
  });
}
