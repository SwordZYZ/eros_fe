import 'dart:convert';
import 'dart:io';

import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/main.dart' as app;
import 'package:eros_fe/pages/setting/advanced_setting_page.dart';
import 'package:eros_fe/pages/tab/view/home_page.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/widget/cupertino/list_tile.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('app backup can be shared and safely imported', (tester) async {
    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(finder, findsOneWidget);
    }

    await app.main();
    await waitFor(find.byType(HomePage));
    Get.toNamed<void>(EHRoutes.advancedSetting);
    final page = find.byType(AdvancedSettingPage);
    await waitFor(page);
    await tester.pumpAndSettle();

    final export = find.text(L10n.current.export_app_data);
    final import = find.text(L10n.current.import_app_data);
    final scrollable = find.descendant(
      of: page,
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(export, 150, scrollable: scrollable);
    await tester.pumpAndSettle();
    final exportTile = find.ancestor(
      of: export,
      matching: find.byType(EhCupertinoListTile),
    );
    final window = Offset.zero & MediaQuery.sizeOf(tester.element(export));
    final tileOrigin = tester.getRect(exportTile).intersect(window);
    expect(tileOrigin.isEmpty, isFalse);

    final pickedDirectory = await Directory.systemTemp.createTemp(
      'eros-backup',
    );
    addTearDown(() => pickedDirectory.delete(recursive: true));
    final plain = File.fromUri(pickedDirectory.uri.resolve('plain.json'));
    final malformed = File.fromUri(pickedDirectory.uri.resolve('bad.json'));
    await malformed.writeAsString('{}');

    const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
    const pickerChannel = MethodChannel(
      'miguelruivo.flutter.plugins.filepicker',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() {
      messenger.setMockMethodCallHandler(shareChannel, null);
      messenger.setMockMethodCallHandler(pickerChannel, null);
    });

    bool rejectShare = false;
    File? exported;
    Rect? sharedOrigin;
    messenger.setMockMethodCallHandler(shareChannel, (call) async {
      if (rejectShare) {
        throw PlatformException(code: 'test-share-failed');
      }
      final args = call.arguments as Map;
      sharedOrigin = Rect.fromLTWH(
        args['originX'] as double,
        args['originY'] as double,
        args['originWidth'] as double,
        args['originHeight'] as double,
      );
      exported = File((args['paths'] as List).single as String);
      return 'backup-test';
    });

    final original = Global.profile;
    final initialTerms = ['backup fixture'];
    Global.profile = original.copyWith(searchText: initialTerms);
    await hiveHelper.saveProfile(Global.profile);
    addTearDown(() async {
      await hiveHelper.saveProfile(original);
      Global.profile = original;
    });

    await tester.tap(export);
    for (var i = 0; i < 100 && exported == null; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    expect(sharedOrigin, tileOrigin);
    final exportedFile = exported!;
    final exportedJson = utf8.decode(
      base64.decode(await exportedFile.readAsString()),
    );
    final exportedProfile = jsonDecode(exportedJson) as Map<String, dynamic>;
    expect(exportedProfile['searchText'], initialTerms);
    expect(exportedProfile['user'], kDefUser.toJson());

    rejectShare = true;
    await tester.tap(export);
    await waitFor(find.text('Could not export app data'));
    expect(tester.takeException(), isNull);

    File? selected;
    messenger.setMockMethodCallHandler(pickerChannel, (call) async {
      if (selected == null) {
        return null;
      }
      final file = selected;
      return [
        {'path': file.path, 'name': 'backup.json', 'size': await file.length()},
      ];
    });
    await tester.scrollUntilVisible(import, 100, scrollable: scrollable);
    await tester.pumpAndSettle();
    // Invoke the same callback as the settings row and await each restore.
    final importTile = tester.widget<EhCupertinoListTile>(
      find.ancestor(of: import, matching: find.byType(EhCupertinoListTile)),
    );
    await importTile.onTap!();
    expect(hiveHelper.profile.searchText, initialTerms);
    selected = malformed;
    await importTile.onTap!();
    await waitFor(find.text('Could not import app data'));
    expect(Global.profile.searchText, initialTerms);
    expect(hiveHelper.profile.searchText, initialTerms);

    final savedPath = original.downloadConfig.downloadLocation;
    (exportedProfile['downloadConfig'] as Map)['downloadLocation'] = '/other';
    (exportedProfile['user'] as Map)['memberId'] = 'backup-account';
    exportedProfile['searchText'] = ['legacy JSON fixture'];
    await plain.writeAsString(jsonEncode(exportedProfile));
    selected = plain;
    await importTile.onTap!();
    expect(hiveHelper.profile.searchText, ['legacy JSON fixture']);
    expect(Global.profile.user.memberId, original.user.memberId);
    expect(Global.profile.downloadConfig.downloadLocation, savedPath);

    selected = exportedFile;
    await importTile.onTap!();
    expect(Global.profile.searchText, initialTerms);
    expect(hiveHelper.profile.searchText, initialTerms);
    expect(tester.takeException(), isNull);
  });
}
