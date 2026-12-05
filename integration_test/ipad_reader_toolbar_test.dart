import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/main.dart' as app;
import 'package:eros_fe/pages/image_view/view/view_page.dart';
import 'package:eros_fe/pages/image_view/view/view_widget.dart';
import 'package:eros_fe/pages/setting/read_setting_page.dart';
import 'package:eros_fe/pages/tab/view/home_page.dart';
import 'package:eros_fe/route/navigator_util.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('iPad reader toolbar clears the safe area and aligns controls', (
    tester,
  ) async {
    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 150 && finder.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(finder, findsOneWidget);
    }

    await app.main();
    await waitFor(find.byType(HomePage));
    const rootKey = ValueKey('reader-test-root');
    Get.offAll<void>(
      () => const CupertinoPageScaffold(key: rootKey, child: SizedBox.expand()),
      transition: Transition.noTransition,
    );
    final root = find.byKey(rootKey);
    await waitFor(root);
    final settings = Get.find<EhSettingService>();
    final previousPageInterval = settings.showPageInterval.value;
    // The extended page view's spacing trips Flutter's fixed-extent assertion.
    settings.showPageInterval.value = false;
    addTearDown(() => settings.showPageInterval.value = previousPageInterval);
    final fixture = await Directory.systemTemp.createTemp('eros-reader-');
    addTearDown(() => fixture.delete(recursive: true));
    final png = await rootBundle.load('assets/images/dundun.png');
    final file = await File('${fixture.path}/sample.png').writeAsBytes(
      png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
    );

    final viewer = find.byType(ViewPage);
    final bar = find.byType(ViewTopBar);
    final bottomBar = find.byType(ViewBottomBar);
    Finder icon(FaIconData glyph, {Finder? within}) => find.descendant(
      of: within ?? bar,
      matching: find.byWidgetPredicate(
        (widget) => widget is FaIcon && widget.icon == glyph.data,
        description: 'reader icon ${glyph.data.codePoint}',
      ),
    );
    final back = icon(FontAwesomeIcons.chevronLeft);
    final share = icon(FontAwesomeIcons.share);
    final more = icon(FontAwesomeIcons.ellipsis);
    const actionGlyphs = [
      FontAwesomeIcons.solidFloppyDisk,
      FontAwesomeIcons.bookOpen,
      FontAwesomeIcons.hourglassHalf,
      FontAwesomeIcons.solidImages,
    ];
    final tabletActions = [for (final glyph in actionGlyphs) icon(glyph)];

    Future<void> openReader() async {
      NavigatorUtil.goGalleryViewPageFile(0, [file.path], '0');
      await waitFor(viewer);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(find.byType(ImageGestureDetector));
      await waitFor(back.hitTestable());
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> closeReader() async {
      await tester.tap(back);
      await tester.pump(const Duration(milliseconds: 700));
      expect(viewer, findsNothing);
      expect(root, findsOneWidget);
    }

    await openReader();
    const channel = MethodChannel('eros_fe/window_layout');
    final insets = await channel.invokeMapMethod<String, double>(
      'windowControlInsets',
    );
    expect(insets, isNotNull, reason: 'run this test on an iPad simulator');

    void checkToolbar(List<Finder> actions, Map<String, double> windowInsets) {
      final context = tester.element(bar);
      final safe = MediaQuery.viewPaddingOf(context);
      final gestures = MediaQuery.systemGestureInsetsOf(context);
      final center = tester.getCenter(back).dy;
      final counter = find.descendant(of: bar, matching: find.text('1/1'));
      expect(
        tester.getCenter(counter).dx,
        closeTo(tester.getCenter(bar).dx, 0.5),
      );
      for (final action in [back, ...actions, share, more]) {
        expect(action.hitTestable(), findsOneWidget);
        expect(tester.getCenter(action).dy, closeTo(center, 0.5));
      }
      final targets = find.descendant(
        of: bar,
        matching: find.byType(CupertinoButton),
      );
      expect(targets, findsNWidgets(3));
      for (final target in targets.evaluate()) {
        final rect = tester.getRect(find.byWidget(target.widget));
        expect(rect.size, const Size(44, 44));
        expect(
          rect.top,
          greaterThanOrEqualTo(math.max(safe.top, gestures.top)),
        );
      }
      final left = tester.getTopLeft(targets.first).dx;
      final right = tester.getTopRight(targets.last).dx;
      expect(
        left,
        closeTo(
          math.max(safe.left + windowInsets['left']!, gestures.left) + 16,
          0.5,
        ),
      );
      expect(
        right,
        closeTo(
          MediaQuery.sizeOf(context).width -
              math.max(safe.right + windowInsets['right']!, gestures.right) -
              16,
          0.5,
        ),
      );
      debugPrint(
        'READER_TOOLBAR safe=$safe gestures=$gestures window=$windowInsets '
        'left=$left right=$right iconY=$center',
      );
    }

    double checkBottomActions(double width) {
      final bounds = tester.getRect(bottomBar);
      expect(bounds.width, width);
      final centers = [
        for (final glyph in actionGlyphs)
          tester.getCenter(icon(glyph, within: bottomBar).hitTestable()).dx,
      ]..sort();
      final settingsCenter = tester.getCenter(more).dx;
      expect(centers.last, closeTo(settingsCenter, 0.5));
      expect(
        centers.first - bounds.left,
        closeTo(bounds.right - settingsCenter, 0.5),
      );
      final step = centers[1] - centers.first;
      for (var i = 2; i < centers.length; i++) {
        expect(centers[i] - centers[i - 1], closeTo(step, 0.5));
      }
      debugPrint(
        'READER_BOTTOM_ACTIONS width=$width '
        'edge=${bounds.right - settingsCenter - ControllerButtonBar.buttonWidth / 2} '
        'gap=${step - ControllerButtonBar.buttonWidth}',
      );
      return step;
    }

    Future<void> checkReadSettingsBack() async {
      await tester.tap(more);
      final readSettings = find.byType(ReadSettingPage);
      await waitFor(readSettings);
      await tester.pump(const Duration(milliseconds: 500));
      final settingsBack = find.descendant(
        of: readSettings,
        matching: find.byType(CupertinoNavigationBarBackButton),
      );
      expect(settingsBack.hitTestable(), findsOneWidget);
      final leftInset = insets!['left']!;
      expect(
        tester.getTopLeft(settingsBack).dx - tester.getTopLeft(readSettings).dx,
        closeTo(
          leftInset + tester.view.padding.left / tester.view.devicePixelRatio,
          0.5,
        ),
      );
      await tester.tap(settingsBack);
      await tester.pump(const Duration(milliseconds: 500));
      expect(readSettings, findsNothing);
      expect(more.hitTestable(), findsOneWidget);
    }

    checkToolbar(tabletActions, insets!);
    const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
    MethodCall? nativeShare;
    var rejectShare = false;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(shareChannel, (call) async {
      nativeShare = call;
      if (rejectShare) {
        throw PlatformException(code: 'fixture-share', message: 'fixture share failed');
      }
      return 'fixture-share';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(shareChannel, null));
    final deviceSize = tester.view.physicalSize;
    addTearDown(tester.view.resetPhysicalSize);
    void resizeTo(double width) {
      tester.view.physicalSize = Size(
        width * tester.view.devicePixelRatio,
        deviceSize.height,
      );
    }

    final shareButton = find.ancestor(
      of: share,
      matching: find.byType(CupertinoButton),
    );
    void checkShareOrigin() {
      expect(nativeShare?.method, 'share');
      final args = nativeShare!.arguments as Map;
      final origin = Rect.fromLTWH(
        args['originX'] as double,
        args['originY'] as double,
        args['originWidth'] as double,
        args['originHeight'] as double,
      );
      final bounds =
          Offset.zero &
          (tester.view.physicalSize / tester.view.devicePixelRatio);
      expect(origin.isEmpty, isFalse);
      expect(origin.intersect(bounds), origin);
      expect(origin, tester.getRect(shareButton));
    }

    const compactShareWidth = 390.0;
    expect(tester.getRect(shareButton).left, greaterThan(compactShareWidth));
    await tester.tap(share);
    await waitFor(find.text(L10n.current.share_image));
    resizeTo(compactShareWidth);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text(L10n.current.resample_image));
    await tester.pump(const Duration(milliseconds: 700));
    checkShareOrigin();
    final args = nativeShare!.arguments as Map;
    expect(args['paths'], contains(file.path));

    rejectShare = true;
    await tester.tap(share);
    await waitFor(find.text(L10n.current.share_image));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text(L10n.current.resample_image));
    await waitFor(find.textContaining('fixture share failed'));
    expect(tester.takeException(), isNull);
    rejectShare = false;
    await tester.pump(const Duration(seconds: 4));

    // Hold a real loopback response until the reader has finished resizing.
    tester.view.physicalSize = deviceSize;
    await tester.pump();
    nativeShare = null;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requested = Completer<void>();
    final sendImage = Completer<void>();
    final bytes = await file.readAsBytes();
    server.listen((request) async {
      if (request.uri.path == '/fullimg') {
        requested.complete();
        await sendImage.future;
      }
      request.response.headers
        ..contentType = ContentType('image', 'png')
        ..set('content-disposition', 'attachment; filename=reader-share.png');
      request.response
        ..contentLength = bytes.length
        ..add(bytes);
      await request.response.close();
    });
    addTearDown(() async {
      if (!sendImage.isCompleted) sendImage.complete();
      await server.close(force: true);
    });
    final url = 'http://127.0.0.1:${server.port}/fullimg';
    unawaited(
      showShareActionSheet(
        tester.element(shareButton),
        origImageUrl: url,
        gid: 'reader-share-${server.port}',
        ser: 1,
      ),
    );
    await waitFor(find.text(L10n.current.original_image));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text(L10n.current.original_image));
    await requested.future.timeout(const Duration(seconds: 15));
    expect(nativeShare, isNull);
    expect(tester.getRect(shareButton).left, greaterThan(compactShareWidth));
    resizeTo(compactShareWidth);
    await tester.pump();
    sendImage.complete();
    for (var frame = 0; frame < 100 && nativeShare == null; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    checkShareOrigin();
    expect(
      (nativeShare!.arguments as Map)['paths'].single,
      endsWith('/reader-share.png'),
    );
    debugPrint('READER_SHARE_RESIZE verified after menu and delayed download');
    await tester.pump(const Duration(milliseconds: 700));
    final unrelatedCache = File.fromUri(
      Directory(Global.tempPath).uri.resolve('reader-share-regression.hive'),
    );
    await unrelatedCache.writeAsString('unrelated cache database');
    addTearDown(unrelatedCache.delete);
    nativeShare = null;
    unawaited(
      showShareActionSheet(
        tester.element(shareButton),
        imageUrl: 'http://127.0.0.1:${server.port}/resampled',
        gid: 'reader-share-${server.port}',
        ser: 1,
      ),
    );
    final resampledAction = find.text(L10n.current.resample_image).hitTestable();
    await waitFor(resampledAction);
    await tester.tap(resampledAction);
    for (var frame = 0; frame < 100 && nativeShare == null; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    checkShareOrigin();
    final resampledPath =
        (nativeShare!.arguments as Map)['paths'].single as String;
    expect(resampledPath, endsWith('/reader-share.png'));
    expect(await File(resampledPath).readAsBytes(), bytes);
    expect(await unrelatedCache.readAsString(), 'unrelated cache database');
    debugPrint('READER_RESAMPLED_SHARE verified bytes with unrelated Hive file');
    tester.view.physicalSize = deviceSize;
    await tester.pump(const Duration(milliseconds: 700));
    await checkReadSettingsBack();
    const intermediateWidth = 580.0;
    final wideBarTop = tester.getTopLeft(bottomBar).dy;
    tester.view.physicalSize = Size(
      intermediateWidth * tester.view.devicePixelRatio,
      deviceSize.height,
    );
    await tester.pump();
    expect(tester.getTopLeft(bottomBar).dy, closeTo(wideBarTop, 0.5));
    await tester.pump(const Duration(milliseconds: 80));
    final intermediateBarTop = tester.getTopLeft(bottomBar).dy;
    await tester.pump(const Duration(milliseconds: 100));
    final compactBarTop = tester.getTopLeft(bottomBar).dy;
    expect(compactBarTop, lessThan(wideBarTop));
    // A busy simulator can skip the midpoint frame while still animating.
    expect(intermediateBarTop, inInclusiveRange(compactBarTop, wideBarTop));
    debugPrint(
      'READER_BOTTOM_RESIZE top=$wideBarTop/$intermediateBarTop/$compactBarTop',
    );
    checkToolbar([], insets);
    final wideStep = checkBottomActions(intermediateWidth);
    const smallerWidth = 480.0;
    tester.view.physicalSize = Size(
      smallerWidth * tester.view.devicePixelRatio,
      deviceSize.height,
    );
    await tester.pump();
    checkToolbar([], insets);
    final narrowStep = checkBottomActions(smallerWidth);
    expect(
      wideStep - narrowStep,
      closeTo((intermediateWidth - smallerWidth) / 3, 0.5),
    );
    tester.view.physicalSize = deviceSize;
    await tester.pump();
    expect(
      tester.getSize(bottomBar).width,
      deviceSize.width / tester.view.devicePixelRatio,
    );
    checkToolbar(tabletActions, insets);
    expect(icon(actionGlyphs.first, within: bottomBar), findsNothing);
    await closeReader();

    // Test a compact Flutter window from the time the reader opens.
    final size = tester.view.physicalSize;
    tester.view.physicalSize = Size(
      390 * tester.view.devicePixelRatio,
      size.height,
    );
    await tester.pump(const Duration(milliseconds: 500));
    await openReader();
    for (final action in tabletActions) {
      expect(action, findsNothing);
    }
    checkToolbar([], insets);
    checkBottomActions(390);
    await checkReadSettingsBack();
    const windowInsets = {'left': 48.0, 'right': 24.0};
    messenger.setMockMethodCallHandler(channel, (_) async => windowInsets);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('windowLayoutChanged')),
      null,
    );
    await tester.pump();
    await tester.pump();
    checkToolbar([], windowInsets);
    checkBottomActions(390);
    await closeReader();
    expect(tester.takeException(), isNull);
  });
}
