import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/main.dart' as app;
import 'package:eros_fe/pages/item/user_item.dart';
import 'package:eros_fe/pages/login/view/login_page.dart';
import 'package:eros_fe/pages/login/view/web_login_in.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart' show InAppWebView;
import 'package:eros_fe/pages/tab/view/home_page_large.dart';
import 'package:eros_fe/pages/tab/view/setting_page.dart';
import 'package:eros_fe/widget/cupertino/window_aware_toolbar.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the iPad settings avatar remains tappable in a wide window', (
    tester,
  ) async {
    final pixelRatio = tester.view.devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);

    // Set Flutter window metrics, independently of the simulator's orientation.
    Future<void> resize(Size window) async {
      tester.view.physicalSize = window * pixelRatio;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
    }

    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 150 && finder.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(finder, findsOneWidget);
    }

    await resize(const Size(800, 820));
    await app.main();
    await waitFor(find.byType(TabHomeLarge));
    final settingsTab = find.descendant(
      of: find.byType(CupertinoTabBar),
      matching: find.text(L10n.current.tab_setting),
    );
    await tester.tap(settingsTab);
    await waitFor(find.byType(SettingTab));

    final account = find.byType(UserWidget);
    expect(account, findsOneWidget);
    expect(account.hitTestable(), findsOneWidget);
    expect(
      MediaQuery.orientationOf(tester.element(account)),
      Orientation.portrait,
    );

    await resize(const Size(400, 500));
    const channel = MethodChannel('eros_fe/window_layout');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => {'left': 48.0, 'right': 32.0},
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('windowLayoutChanged')),
      null,
    );
    await tester.pump();
    await tester.pump();
    final settings = find.byType(SettingTab);
    final title = find
        .descendant(of: settings, matching: find.text(L10n.current.tab_setting))
        .hitTestable();
    final compact = find.descendant(
      of: settings,
      matching: find.byType(WindowAwareToolbarContent),
    );
    ScrollPosition settingsScroll() {
      final list = find.descendant(of: settings, matching: find.byType(Scrollable));
      return tester.state<ScrollableState>(list.first).position;
    }

    expect(compact, findsNothing, reason: 'large title at the top of a window');
    expect(tester.getTopLeft(title).dx, greaterThanOrEqualTo(48 + 16));
    final expandedCenter = tester.getCenter(title).dy;
    expect(
      tester.getCenter(account).dy,
      closeTo(expandedCenter, 0.5),
    );
    final scroll = settingsScroll();
    expect(scroll.maxScrollExtent, greaterThan(30));
    scroll.jumpTo(7);
    await tester.pump();
    expect(compact, findsNothing);
    expect(tester.getCenter(title).dy, closeTo(expandedCenter, 0.5));
    expect(tester.getCenter(account).dy, closeTo(expandedCenter, 0.5));
    scroll.jumpTo(30);
    await tester.pump(const Duration(milliseconds: 400));
    expect(compact, findsOneWidget);
    expect(tester.getCenter(title).dx, closeTo(tester.getCenter(settings).dx, 0.5));
    expect(tester.getCenter(title).dy, closeTo(expandedCenter, 0.5));
    expect(tester.getCenter(account).dy, closeTo(expandedCenter, 0.5));
    expect(account.hitTestable(), findsOneWidget);
    expect(
      tester.getTopRight(settings).dx - tester.getTopRight(account).dx,
      greaterThanOrEqualTo(32),
    );
    scroll.jumpTo(0);
    await tester.pump(const Duration(milliseconds: 400));
    expect(account.hitTestable(), findsOneWidget);

    messenger.setMockMethodCallHandler(
      channel,
      (_) async => {'left': 0.0, 'right': 0.0},
    );
    await resize(const Size(820, 800));
    expect(find.byType(TabHomeLarge), findsOneWidget);
    expect(settings, findsOneWidget);
    expect(account.hitTestable(), findsOneWidget);
    expect(compact, findsNothing, reason: 'large title at full-width landscape start');
    expect(tester.getRect(account).left, greaterThan(tester.getRect(title).right));
    final wideScroll = settingsScroll();
    wideScroll.jumpTo(14);
    await tester.pump(const Duration(milliseconds: 400));
    expect(compact, findsOneWidget);
    expect(tester.getCenter(title).dx, closeTo(tester.getCenter(settings).dx, 0.5));
    await tester.tap(account);
    await waitFor(find.byType(LoginPage));
    await tester.pump(const Duration(milliseconds: 700));
    final back = find.byType(CupertinoNavigationBarBackButton);
    await tester.tap(find.text('Web'));
    await waitFor(find.byType(WebLoginViewIn));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byType(InAppWebView), findsOneWidget);
    await tester.tap(back.hitTestable());
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byType(WebLoginViewIn), findsNothing);
    expect(find.byType(LoginPage), findsOneWidget);
    debugPrint('WEB_LOGIN open and cancel PASS');
    expect(back.hitTestable(), findsOneWidget);
    await tester.tap(back);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byType(LoginPage), findsNothing);
    expect(account.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
