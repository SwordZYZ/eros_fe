import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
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
import 'package:eros_fe/index.dart';
import 'package:eros_fe/main.dart' as app;
import 'package:eros_fe/pages/gallery/controller/comment_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/gallery/gallery_repository.dart';
import 'package:eros_fe/pages/gallery/view/comment_page.dart';
import 'package:eros_fe/pages/gallery/view/gallery_widget.dart';
import 'package:eros_fe/pages/gallery/view/sliver/gallery_page.dart';
import 'package:eros_fe/pages/gallery/view/sliver/slivers.dart';
import 'package:eros_fe/pages/item/gallery_item.dart';
import 'package:eros_fe/pages/tab/controller/download_view_controller.dart';
import 'package:eros_fe/pages/tab/controller/group/custom_sublist_controller.dart';
import 'package:eros_fe/pages/tab/controller/group/custom_tabbar_controller.dart';
import 'package:eros_fe/pages/tab/controller/search_page_controller.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/pages/tab/controller/toplist_controller.dart';
import 'package:eros_fe/pages/tab/view/download_page.dart';
import 'package:eros_fe/pages/tab/view/empty.dart';
import 'package:eros_fe/pages/tab/view/history_page.dart';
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
import 'package:eros_fe/widget/cupertino/scroll_to_top_title.dart';
import 'package:eros_fe/widget/cupertino/window_aware_toolbar.dart';
import 'package:eros_fe/widget/cupertino/window_control_insets.dart';
import 'package:eros_fe/widget/link_scroll_bar.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:html/parser.dart' as html;
import 'package:integration_test/integration_test.dart';

import '../tool/fixtures/ios_mlkit_images.dart';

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
      imgHeight: 264,
      japaneseTitle: '日本語のテスト $index',
      englishTitle: 'Local gallery $index',
      category: 'misc',
      uploader: 'Local fixture',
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
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  const testName = _toolbarPilot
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
    if (_toolbarPilot) {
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
        listModeValue: 'list',
      ),
    );
    Global.profile = Global.profile.copyWith(
      customTabConfig: CustomTabConfig(
        profiles: groups,
        lastIndex: initialGroupIndex,
      ).oN,
    );
    final settings = Get.find<EhSettingService>();
    settings.tabletLayoutType = TabletLayout.automatic;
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
    final cards = find.byType(GalleryItemWidget, skipOffstage: false);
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
      settings.showComments = true;
      settings.showOnlyUploaderComment = false;
      addTearDown(() {
        settings.showComments = showComments;
        settings.showOnlyUploaderComment = onlyUploader;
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
      // Leave the floating title visible at a nonzero list offset.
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
      await tester.tap(historyTitle);
      await settleNavigation();
      expect(scroll.pixels, closeTo(0, 0.5));
      await tester.tap(backOn(historyBar));
      await settleNavigation();
      expect(history, findsNothing);
      debugPrint(
        'TOOLBAR_PILOT $_returnCase history center, insets and taps passed',
      );

      await tester.tap(cardFinder(visibleCards().first));
      await waitForDetail();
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

      Future<void> checkCommentTransition() async {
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

      await tester.tap(link.hitTestable());
      await checkCommentTransition();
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
      await tester.tap(backOn(commentBar));
      await checkCommentTransition();
      expect(comment, findsNothing);
      expect(gallery, findsOneWidget);
      expect(tester.takeException(), isNull);
      debugPrint(
        'TOOLBAR_PILOT $_returnCase comments center, insets, transition and tap passed',
      );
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
          final menuPosition = listPosition(galleryDownloads, AnimatedList);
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
          final shortcutPosition = listPosition(galleryDownloads, AnimatedList);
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
          final galleryPosition = listPosition(galleryDownloads, AnimatedList);
          await checkListStatusBar(galleryPosition, 'downloads tab');
          await tester.tap(gallerySegment);
          await settleNavigation();
          expect(galleryPosition.pixels, closeTo(0, 1));
          expect(downloads.viewType, DownloadType.gallery);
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
