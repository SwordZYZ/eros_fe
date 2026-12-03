import 'dart:async';
import 'dart:convert';
import 'dart:io' hide HttpException;

import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/controller/quicksearch_controller.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/extension.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/main.dart' as app;
import 'package:eros_fe/network/app_dio/pdio.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/tab/controller/group/custom_sublist_controller.dart';
import 'package:eros_fe/pages/tab/controller/group/custom_tabbar_controller.dart';
import 'package:eros_fe/pages/tab/controller/search_page_controller.dart';
import 'package:eros_fe/pages/tab/view/gallery_base.dart';
import 'package:eros_fe/pages/tab/view/home_page_large.dart';
import 'package:eros_fe/pages/tab/view/search_page.dart';
import 'package:eros_fe/pages/tab/view/search_image_page.dart';
import 'package:eros_fe/widget/cupertino/window_aware_toolbar.dart';
import 'package:eros_fe/widget/cupertino/window_control_insets.dart';
import 'package:eros_fe/widget/refresh.dart';
import 'package:eros_fe/route/navigator_util.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:integration_test/integration_test.dart';

import '../tool/fixtures/ios_mlkit_images.dart';

const _native = bool.fromEnvironment('IOS_SEARCH_NATIVE', defaultValue: true);

class _OfflineQuickSearch extends QuickSearchController {
  @override
  Future<void> syncQuickSearch() async {}
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('search and gallery refresh use the real HTTP pipeline', (
    tester,
  ) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final origin = 'http://127.0.0.1:${server.port}';
    final stalled = <String, Completer<void>>{};
    final requests = <(String, String)>[];
    var homeVersion = 'first';
    var homeOffline = false;
    addTearDown(() async {
      for (final gate in stalled.values) {
        gate.complete();
      }
      await server.close(force: true);
    });

    server.listen((request) async {
      final response = request.response;
      final path = request.uri.path;
      if (path == '/cover.png') {
        response.headers.contentType = ContentType('image', 'png');
        response.add(base64Decode(qrPngBase64));
        await response.close();
        return;
      }
      final query = request.uri.queryParameters['f_search'] ?? '';
      requests.add((path, query));
      if (!query.startsWith('HTTP-') && homeOffline) {
        final socket = await response.detachSocket(writeHeaders: false);
        socket.destroy();
        return;
      }
      final pending = stalled[query];
      if (pending != null) await pending.future;
      final (gid, title) = switch (query) {
        'HTTP-A' => ('950006001', 'HTTP result A'),
        'HTTP-B' => ('950006002', 'HTTP result B'),
        'HTTP-older' => ('950006003', 'HTTP older result'),
        _ => ('950006004', 'HTTP home $homeVersion'),
      };
      response.headers.contentType = ContentType.html;
      response.headers.set('cache-control', 'max-age=60');
      response.write('''
<html><body><table><tbody><tr>
<td class="gl1c glcat"><div>Non-H</div></td>
<td class="gl2c"> <div><div><img src="$origin/cover.png" style="height:1px;width:1px"></div></div><div><div id="posted_$gid">2026-01-01 00:00</div><div class="ir" style="0px 0px"><div></div><div><div></div><div>10 pages</div></div></div></div><div><div></div><div class="ir"></div></div></td>
<td class="gl3c glname"><a href="https://e-hentai.org/g/$gid/localfixture/">
  <div class="glink">$title</div></a></td>
<td class="gl4c glhide"><div>Fixture</div><div>10 pages</div></td>
</tr></tbody></table></body></html>
''');
      await response.close();
    });

    final previousConfig = globalDioConfig;
    final config = DioHttpConfig(
      baseUrl: origin,
      connectTimeout: 1500,
      receiveTimeout: 2200,
    );
    globalDioConfig = config;
    addTearDown(() => globalDioConfig = previousConfig);
    await app.main();
    GetInstance().markAsDirty<QuickSearchController>();
    Get.put<QuickSearchController>(_OfflineQuickSearch(), permanent: true);

    Future<void> waitUntil(bool Function() condition, String reason) async {
      for (var frame = 0; frame < 65 && !condition(); frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(condition(), isTrue, reason: reason);
    }

    await waitUntil(
      () => find.byType(TabHomeLarge).evaluate().isNotEmpty,
      'home loaded',
    );
    final settings = Get.find<EhSettingService>();
    final previousAdapter = settings.nativeHttpClientAdapter;
    settings.nativeHttpClientAdapter = _native;
    addTearDown(() => settings.nativeHttpClientAdapter = previousAdapter);
    // Use a new config identity after app initialization and adapter selection.
    globalDioConfig = config.copyWith();

    final tabs = Get.find<CustomTabbarController>();
    final home = Get.find<CustomSubListController>(tag: tabs.currProfileUuid);
    // Let the first-load post-frame hook finish before forcing a new refresh.
    await tester.pump(const Duration(milliseconds: 850));
    await home.reloadData();
    expect(
      home.state?.map((item) => item.englishTitle),
      ['HTTP home first'],
      reason:
          'home HTTP requests: $requests; status: ${home.status.errorMessage}',
    );
    homeOffline = true;
    await expectLater(
      getGallery(refresh: true, galleryListType: home.profile?.listType),
      throwsA(isA<HttpException>()),
    );
    await home.reloadData();
    expect(home.state?.map((item) => item.englishTitle), [
      'HTTP home first',
    ], reason: 'offline refresh preserves displayed cards');
    homeOffline = false;
    homeVersion = 'updated';
    await home.reloadData();
    expect(home.state?.single.englishTitle, 'HTTP home updated');
    debugPrint(
      'Gallery HTTP refresh kept displayed cards offline and recovered online',
    );

    for (final type in [SearchType.normal, SearchType.favorite]) {
      unawaited(NavigatorUtil.goSearchPage(searchType: type));
      final page = find.byType(GallerySearchPage);
      await waitUntil(() => page.evaluate().isNotEmpty, 'search opened');
      await tester.pump(const Duration(milliseconds: 650));
      final tag = searchPageCtrlTag;
      final controller = Get.find<SearchPageController>(tag: tag);
      final field = find.descendant(
        of: page,
        matching: find.byType(CupertinoTextField),
      );
      Future<void> edit(String text) async {
        await tester.tap(field);
        await tester.pump();
        await tester.enterText(field, text);
        expect(controller.searchTextController.text, text);
      }

      Future<void> submitDraft() async {
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pump();
      }

      Future<void> submit(String text) async {
        await edit(text);
        await submitDraft();
      }

      Future<void> waitForSuggestions(String draft) async {
        final suggestionFooter = find.descendant(
          of: page,
          matching: find.text('${L10n.current.search} $draft'),
        );
        await waitUntil(
          () => suggestionFooter.evaluate().isNotEmpty,
          '$type rendered the suggestion view for $draft',
        );
      }

      Finder result(String title) => find
          .descendant(
            of: page,
            matching: find.text(title, skipOffstage: false),
            skipOffstage: false,
          )
          .hitTestable();
      final endpoint = type == SearchType.favorite ? '/favorites.php' : '/';
      await edit('HTTP-A');
      await waitForSuggestions('HTTP-A');
      await submitDraft();
      await waitUntil(
        () => result('HTTP result A').evaluate().isNotEmpty,
        '$type rendered A',
      );
      final heldB = stalled['HTTP-B'] = Completer<void>();
      final clear = find.descendant(
        of: page,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is FaIcon &&
              widget.icon == FontAwesomeIcons.circleXmark.data,
        ),
      );
      await tester.tap(clear.hitTestable());
      final history = find.descendant(
        of: page,
        matching: find.text(L10n.current.search_history),
      );
      await waitUntil(
        () => history.evaluate().isNotEmpty,
        '$type rendered search history after clearing',
      );
      await edit('HTTP-B');
      await waitForSuggestions('HTTP-B');
      expect(Get.isRegistered<SearchPageController>(tag: tag), isTrue);
      expect(Get.find<SearchPageController>(tag: tag), same(controller));
      expect(controller.isClosed, isFalse);
      await submitDraft();
      expect(controller.searchText, 'HTTP-B');
      final error = find.byType(GalleryErrorPage);
      await waitUntil(
        () => error.evaluate().isNotEmpty,
        '$type stopped waiting for a stalled B',
      );
      expect(requests, contains((endpoint, 'HTTP-B')));
      expect(controller.status.isError, isTrue);
      stalled.remove('HTTP-B');
      final retry = find.descendant(
        of: error,
        matching: find.byType(CupertinoButton),
      );
      await tester.tap(retry.hitTestable());
      await waitUntil(
        () => result('HTTP result B').evaluate().isNotEmpty,
        '$type rendered B after retry',
      );
      heldB.complete();

      // Also cover replacing text immediately after a completed query, without
      // ever rendering the empty-input history view.
      await submit('HTTP-A');
      await waitUntil(
        () => result('HTTP result A').evaluate().isNotEmpty,
        '$type rendered A again',
      );
      await submit('HTTP-B');
      await waitUntil(
        () => result('HTTP result B').evaluate().isNotEmpty,
        '$type directly replaced A with B',
      );
      final refresh = find.descendant(
        of: page,
        matching: find.byType(
          EhCupertinoSliverRefreshControl,
          skipOffstage: false,
        ),
        skipOffstage: false,
      );
      final previousBRequests = requests
          .where((entry) => entry == (endpoint, 'HTTP-B'))
          .length;
      await tester
          .widget<EhCupertinoSliverRefreshControl>(refresh)
          .onRefresh!();
      expect(
        requests.where((entry) => entry == (endpoint, 'HTTP-B')),
        hasLength(previousBRequests + 1),
      );
      expect(controller.state?.single.englishTitle, 'HTTP result B');
      debugPrint(
        '$type kept the search controller alive through history and suggestions and refreshed B',
      );

      final heldOlder = stalled['HTTP-older'] = Completer<void>();
      final oldCount = requests
          .where((entry) => entry == (endpoint, 'HTTP-older'))
          .length;
      await submit('HTTP-older');
      await waitUntil(
        () =>
            requests
                .where((entry) => entry == (endpoint, 'HTTP-older'))
                .length >
            oldCount,
        '$type sent the older request before resubmission',
      );
      await submit('HTTP-B');
      await waitUntil(
        () => result('HTTP result B').evaluate().isNotEmpty,
        '$type switched to B',
      );
      stalled.remove('HTTP-older');
      heldOlder.complete();
      await tester.pump(const Duration(milliseconds: 350));
      expect(result('HTTP older result'), findsNothing);
      expect(controller.state?.single.englishTitle, 'HTTP result B');
      debugPrint(
        '$type HTTP: A → B, bounded stall, retry, and out-of-order response passed',
      );
      if (type == SearchType.favorite) {
        final imageButton = find.descendant(
          of: page,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is FaIcon && widget.icon == FontAwesomeIcons.image.data,
          ),
        );
        await tester.tap(imageButton.hitTestable());
        final imagePage = find.byType(SearchImagePage);
        await waitUntil(
          () => imagePage.evaluate().isNotEmpty,
          'image search opened',
        );
        await tester.pump(const Duration(milliseconds: 650));
        final toolbar = find.descendant(
          of: imagePage,
          matching: find.byType(WindowAwareToolbar),
        );
        final title = find.descendant(
          of: imagePage,
          matching: find.text('Search image'),
        );
        final back = find
            .descendant(
              of: toolbar,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is CupertinoNavigationBarBackButton ||
                    widget.key == NavigationBackLabel.longTitleButtonKey,
              ),
            )
            .hitTestable();
        const channel = MethodChannel('eros_fe/window_layout');
        final messenger = tester.binding.defaultBinaryMessenger;
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        addTearDown(tester.view.resetPhysicalSize);

        for (final width in [540.0, 1030.0]) {
          tester.view.physicalSize =
              Size(width, 800) * tester.view.devicePixelRatio;
          double? originalBackX;
          for (final inset in [0.0, 48.0]) {
            messenger.setMockMethodCallHandler(
              channel,
              (_) async => {'left': inset, 'right': 0.0},
            );
            await messenger.handlePlatformMessage(
              channel.name,
              channel.codec.encodeMethodCall(
                const MethodCall('windowLayoutChanged'),
              ),
              null,
            );
            await tester.pump();
            await tester.pump();
            expect(
              tester.getCenter(title).dx,
              closeTo(tester.getCenter(toolbar).dx, 0.5),
            );
            final backX = tester.getTopLeft(back).dx;
            originalBackX ??= backX;
            expect(backX - originalBackX, closeTo(inset, 0.5));
            for (final icon in [
              FontAwesomeIcons.circlePlus,
              FontAwesomeIcons.magnifyingGlass,
            ]) {
              expect(
                find
                    .descendant(
                      of: imagePage,
                      matching: find.byWidgetPredicate(
                        (widget) =>
                            widget is FaIcon && widget.icon == icon.data,
                      ),
                    )
                    .hitTestable(),
                findsOneWidget,
              );
            }
          }
        }
        await tester.tap(back);
        await tester.pump(const Duration(milliseconds: 650));
        expect(imagePage, findsNothing);
        expect(page.hitTestable(), findsOneWidget);
        debugPrint(
          'Image search title, back avoidance and both action hit targets passed',
        );
      }
      Navigator.of(tester.element(page)).pop();
      await tester.pump(const Duration(milliseconds: 650));
    }
    expect(tester.takeException(), isNull);
  });
}
