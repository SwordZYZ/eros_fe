import 'package:eros_fe/common/controller/quicksearch_controller.dart';
import 'package:eros_fe/common/controller/update_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/main.dart' as app;
import 'package:eros_fe/pages/tab/controller/group/custom_sublist_controller.dart';
import 'package:eros_fe/pages/tab/controller/search_page_controller.dart';
import 'package:eros_fe/pages/tab/view/download_page.dart';
import 'package:eros_fe/pages/tab/view/history_page.dart';
import 'package:eros_fe/pages/tab/view/resizable_split_view.dart';
import 'package:eros_fe/pages/tab/view/search_page.dart';
import 'package:eros_fe/pages/tab/view/setting_page.dart';
import 'package:eros_fe/pages/tab/view/tabbar/custom_profile_setting_page.dart';
import 'package:eros_fe/pages/tab/view/tabbar/custom_profiles_page.dart';
import 'package:eros_fe/pages/tab/view/tabbar/custom_tabbar_page.dart';
import 'package:eros_fe/pages/tab/view/tabbar/favorite_tabbar_page.dart';
import 'package:eros_fe/widget/cupertino/window_control_insets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:integration_test/integration_test.dart';

const _split = bool.fromEnvironment('IOS_IPAD_SUBPAGE_SPLIT');
const _phone = bool.fromEnvironment('IOS_SUBPAGE_PHONE');
const _fullscreen = bool.fromEnvironment('IOS_SUBPAGE_FULLSCREEN');
const _windowed = bool.fromEnvironment('IOS_SUBPAGE_WINDOWED');
const _narrowSearch = bool.fromEnvironment('IOS_SUBPAGE_NARROW_SEARCH');
const _windowLayout = MethodChannel('eros_fe/window_layout');
const _profileId = 'subpage-back-fixture';
const _profileName = 'Local test group';

class _OfflineList extends CustomSubListController {
  _OfflineList() : super(profileUuid: _profileId);

  @override
  Future<void> firstLoad() async => change([], status: RxStatus.success());
}

class _OfflineUpdate extends UpdateController {
  @override
  Future<void> checkUpdate({bool showDialog = false}) async {}
}

class _OfflineQuickSearch extends QuickSearchController {
  @override
  Future<void> syncQuickSearch() async {}
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('iPad subpage back buttons clear the window controls', (
    tester,
  ) async {
    const window = _phone
        ? Size(390, 800)
        : (_split ? Size(1030, 800) : Size(540, 800));
    tester.view.physicalSize = window * tester.view.devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);

    await app.main();
    Get.find<EhSettingService>().tabletLayoutType = TabletLayout.automatic;
    if (_narrowSearch) {
      expect(_split && _windowed, isTrue);
      final layout = Get.find<LayoutServices>();
      final locale = Get.find<LocaleService>();
      final previousProportion = layout.sideProportion;
      final previousLocale = locale.localCode.value;
      layout.sideProportion = 0;
      locale.localCode.value = 'en_US';
      addTearDown(() {
        layout.sideProportion = previousProportion;
        locale.localCode.value = previousLocale;
      });
    }
    Global.profile = Global.profile.copyWith(
      customTabConfig: const CustomTabConfig(
        profiles: [CustomProfile(uuid: _profileId, name: _profileName)],
      ).oN,
    );
    Get.lazyPut<CustomSubListController>(_OfflineList.new, tag: _profileId);
    Get.put<UpdateController>(_OfflineUpdate(), permanent: true);
    // GetX keeps the old fenix factory after deletion, so mark it replaceable.
    GetInstance().markAsDirty<QuickSearchController>();
    Get.put<QuickSearchController>(_OfflineQuickSearch(), permanent: true);
    expect(Get.find<QuickSearchController>(), isA<_OfflineQuickSearch>());
    final user = Get.find<UserController>();
    final previousUser = user.user;
    user.user = kDefUser.obs;
    addTearDown(() => user.user = previousUser);

    Future<void> settleNavigation() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
    }

    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(finder, findsOneWidget);
    }

    final gallery = find.byType(CustomTabbarList);
    final groupBar = find.byType(CustomTabBar);
    await waitFor(groupBar);
    if (_windowed) {
      // Simulate a window geometry update once the real app is mounted.
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(_windowLayout, (call) async {
        expect(call.method, 'windowControlInsets');
        return {'left': 48.0, 'right': 0.0};
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(_windowLayout, null),
      );
      await messenger.handlePlatformMessage(
        _windowLayout.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('windowLayoutChanged'),
        ),
        (_) {},
      );
      await tester.pump();
      await tester.pump();
      expect(WindowControlInsets.of(tester.element(groupBar)).left, 48);
    }
    expect(
      find.byKey(ResizableSplitView.handleKey),
      _split ? findsOneWidget : findsNothing,
    );
    final insets = await _windowLayout.invokeMapMethod<String, double>(
      'windowControlInsets',
    );
    expect(insets, _phone ? isNull : isNotNull);
    if (_fullscreen) {
      expect(insets, {'left': 0.0, 'right': 0.0});
    }
    final leftInset = insets?['left'] ?? 0;
    if (_windowed) {
      expect(leftInset, 48);
    }

    debugPrint('IPAD_SUBPAGE_BACK ${window.width} pt window insets: $insets');

    Finder backFor(String route) => find.byElementPredicate(
      (element) =>
          (element.widget is CupertinoNavigationBarBackButton ||
              element.widget.key == NavigationBackLabel.longTitleButtonKey) &&
          ModalRoute.of(element)?.settings.name == route,
    );

    void checkPosition(Finder back, String route, {required bool leftPane}) {
      final bar = find.ancestor(
        of: back,
        matching: find.byType(CupertinoNavigationBar),
      );
      final expectedInset = !_split || leftPane ? leftInset : 0.0;
      expect(
        tester.getTopLeft(back).dx - tester.getTopLeft(bar).dx,
        closeTo(
          tester.view.padding.left / tester.view.devicePixelRatio +
              expectedInset,
          0.5,
        ),
        reason: route,
      );
    }

    Future<void> checkBack(String route, {bool leftPane = false}) async {
      final back = backFor(route).hitTestable();
      await waitFor(back);
      checkPosition(back, route, leftPane: leftPane);
      if (_phone) {
        final labels = L10n.current;
        final destination = switch (route) {
          EHRoutes.customProfiles => labels.tab_gallery,
          EHRoutes.customProfileSetting => labels.group,
          EHRoutes.layoutSetting => labels.tab_setting,
          EHRoutes.pageSetting => labels.layout,
          _ => null,
        };
        if (destination != null) {
          expect(
            find.descendant(of: back, matching: find.text(destination)),
            findsOneWidget,
          );
          debugPrint('N2_IPHONE_BACK_LABEL $route -> $destination');
        }
      }
      await tester.tap(back);
      await settleNavigation();
      expect(back, findsNothing, reason: route);
      expect(tester.takeException(), isNull, reason: route);
      debugPrint('IPAD_SUBPAGE_BACK ${window.width} pt $route: passed');
    }

    Future<void> checkSearch(Finder source, String tabName) async {
      final search = find
          .descendant(of: source, matching: find.byIcon(CupertinoIcons.search))
          .hitTestable();
      await waitFor(search);
      final sourceBar = find.ancestor(
        of: search,
        matching: find.byType(CupertinoNavigationBar),
      );
      final sourceCenter = tester.getCenter(sourceBar).dx;
      if (_narrowSearch) {
        expect(tester.getSize(sourceBar).width, ResizableSplitView.minimumIPadLeftWidth);
        expect(L10n.current.tab_favorite, 'Favorites');
      }
      await tester.tap(search);
      await settleNavigation();
      final searchPage = find.byType(GallerySearchPage);
      await waitFor(searchPage);
      final searchTitle = find.descendant(
        of: searchPage,
        matching: find.text('${L10n.current.search} $tabName'),
      );

      void checkTitle(String state) {
        expect(
          tester.getCenter(searchTitle).dx,
          closeTo(sourceCenter, 0.5),
          reason: '$tabName search title stays centered $state',
        );
        if (_narrowSearch) {
          expect(
            tester.renderObject<RenderParagraph>(searchTitle).didExceedMaxLines,
            isFalse,
            reason: '$tabName search title fits on one line $state',
          );
          expect(tester.widget<Text>(searchTitle).maxLines, 1);
          debugPrint('NARROW_SEARCH $tabName $state: passed');
        }
      }

      checkTitle('before results');
      if (_narrowSearch) {
        final controller = Get.find<SearchPageController>(
          tag: searchPageCtrlTag,
        );
        final nextPage = find.byIcon(CupertinoIcons.arrow_uturn_down_circle);
        final jumpToTop = find.byIcon(CupertinoIcons.arrow_up_circle);
        controller.nextGid = '123456';
        await tester.pump();
        expect(nextPage.hitTestable(), findsOneWidget);
        checkTitle('with a next page');
        controller.afterJump = true;
        await tester.pump();
        expect(nextPage.hitTestable(), findsOneWidget);
        expect(jumpToTop.hitTestable(), findsOneWidget);
        checkTitle('after a page jump');
        controller.nextGid = null;
        controller.afterJump = false;
        await tester.pump();
        checkTitle('after clearing pagination');
      }
      await checkBack(EHRoutes.search, leftPane: true);
      expect(searchPage, findsNothing);
      expect(source.hitTestable(), findsOneWidget);
    }

    Future<void> selectTab(String label) async {
      final tab = find
          .descendant(
            of: find.byType(CupertinoTabBar),
            matching: find.text(label),
          )
          .hitTestable();
      await waitFor(tab);
      await tester.tap(tab);
      await settleNavigation();
    }

    final l10n = L10n.current;
    await checkSearch(gallery, l10n.tab_gallery);
    await selectTab(l10n.tab_favorite);
    final favorites = find.byType(FavoriteTabTabBarPage);
    await checkSearch(favorites, l10n.tab_favorite);
    await selectTab(l10n.tab_gallery);
    await waitFor(gallery.hitTestable());

    for (final (route, pageType) in [
      (EHRoutes.history, HistoryTab),
      (EHRoutes.download, DownloadTab),
    ]) {
      Get.toNamed<void>(route, id: _split ? 1 : null);
      final firstFrame = backFor(route);
      for (
        var frame = 0;
        frame < 20 && firstFrame.evaluate().isEmpty;
        frame++
      ) {
        await tester.pump(
          frame == 0 ? Duration.zero : const Duration(milliseconds: 16),
        );
      }
      expect(firstFrame, findsWidgets, reason: '$route first frame');
      // History builds both a measured prototype and its visible sliver bar.
      for (final element in firstFrame.evaluate()) {
        checkPosition(
          find.byElementPredicate((candidate) => identical(candidate, element)),
          '$route first frame',
          leftPane: true,
        );
      }
      await settleNavigation();
      await waitFor(find.byType(pageType));
      await checkBack(route, leftPane: true);
      expect(find.byType(pageType), findsNothing);
      expect(gallery.hitTestable(), findsOneWidget);
    }

    final groupMenu = find.descendant(
      of: groupBar,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is FaIcon && widget.icon == FontAwesomeIcons.bars.data,
      ),
    );
    await tester.tap(groupMenu.hitTestable());
    await settleNavigation();
    final profiles = find.byType(CustomProfilesPage);
    await waitFor(profiles);
    await tester.tap(
      find
          .descendant(of: profiles, matching: find.text(_profileName))
          .hitTestable(),
    );
    await settleNavigation();
    await waitFor(find.byType(CustomProfileSettingPage));
    await checkBack(EHRoutes.customProfileSetting);
    expect(profiles.hitTestable(), findsOneWidget);
    await checkBack(EHRoutes.customProfiles, leftPane: true);

    final settings = find.byType(SettingTab);
    final settingsTab = find.descendant(
      of: find.byType(CupertinoTabBar),
      matching: find.text(l10n.tab_setting),
    );
    await tester.tap(settingsTab);
    await settleNavigation();
    await waitFor(settings);

    for (final (label, route) in [
      (l10n.eh, EHRoutes.ehSetting),
      (l10n.layout, EHRoutes.layoutSetting),
      (l10n.read, EHRoutes.readSetting),
      (l10n.download, EHRoutes.downloadSetting),
      (l10n.search, EHRoutes.searchSetting),
      (l10n.advanced, EHRoutes.advancedSetting),
      (l10n.security, EHRoutes.securitySetting),
      (l10n.about, EHRoutes.about),
    ]) {
      final item = find.descendant(of: settings, matching: find.text(label));
      expect(item.hitTestable(), findsOneWidget, reason: route);
      await tester.tap(item.hitTestable());
      await settleNavigation();
      if (route == EHRoutes.layoutSetting || route == EHRoutes.searchSetting) {
        final (subLabel, subRoute) = route == EHRoutes.layoutSetting
            ? (l10n.tabbar_setting, EHRoutes.pageSetting)
            : (l10n.quick_search, EHRoutes.quickSearchManage);
        final subItem = find.text(subLabel).hitTestable();
        await waitFor(subItem);
        await tester.tap(subItem);
        await settleNavigation();
        await checkBack(subRoute);
      }
      await checkBack(route);
      expect(settings.hitTestable(), findsOneWidget, reason: route);
    }
  });
}
