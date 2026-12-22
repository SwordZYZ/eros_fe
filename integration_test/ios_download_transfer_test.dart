import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:eros_fe/common/controller/download/gallery_task_backup.dart';
import 'package:eros_fe/common/controller/download_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/main.dart' as app;
import 'package:eros_fe/pages/item/download_gallery_item.dart';
import 'package:eros_fe/pages/tab/controller/download_view_controller.dart';
import 'package:eros_fe/pages/tab/view/download_page.dart';
import 'package:eros_fe/pages/tab/view/home_page.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:image/image.dart' as image;
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('download task backup and gallery files through shared menu', (
    tester,
  ) async {
    Future<void> waitUntil(bool Function() ready, String step) async {
      for (var i = 0; i < 200 && !ready(); i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(ready(), isTrue, reason: step);
    }

    await app.main();
    await waitUntil(
      () => find.byType(HomePage).evaluate().isNotEmpty,
      'startup',
    );
    await tester.pumpAndSettle();
    final downloads = Get.find<DownloadController>();
    const gid = 954291777;
    const title = 'Local 29 & smoke';
    // Dedicated unlogged simulator only. Never replace preexisting data.
    expect(await isarHelper.findAllGalleryTasks(), isEmpty);
    final name = galleryDirectoryName(gid, title);
    final folder = Directory(path.join(Global.appDocPath, 'Download', name));
    expect(await folder.exists(), isFalse);
    await folder.create(recursive: true);
    final task = GalleryTask(
      gid: gid,
      token: 'abcde12345',
      title: title,
      fileCount: 2,
      status: TaskStatus.complete.value,
      completCount: 2,
      dirPath: path.join('Download', name),
      coverImage: '001.png',
      showKey: 'do-not-export',
      addTime: 1234567890,
    );
    final rows = <GalleryImageTask>[];
    for (var i = 1; i <= 2; i++) {
      final fileName = '00$i.png';
      await File(
        path.join(folder.path, fileName),
      ).writeAsBytes(image.encodePng(image.Image(width: 16 + i, height: 24)));
      rows.add(
        GalleryImageTask(
          gid: gid,
          token: '',
          ser: i,
          filePath: fileName,
          status: TaskStatus.complete.value,
          imageUrl: 'private-url',
        ),
      );
    }
    await File(path.join(folder.path, '.info')).writeAsString('unrelated');
    await isarHelper.restoreGalleryDownload(task, rows);
    downloads.dState.galleryTaskMap[gid] = task;
    final selected = File(path.join(Global.tempPath, 'task-fixture.json'));
    const share = MethodChannel('dev.fluttercommunity.plus/share');
    const picker = MethodChannel('miguelruivo.flutter.plugins.filepicker');
    final messenger = tester.binding.defaultBinaryMessenger;
    addTearDown(() async {
      messenger.setMockMethodCallHandler(share, null);
      messenger.setMockMethodCallHandler(picker, null);
      await isarHelper.resetGalleryDownload(gid);
      await folder.delete(recursive: true);
      if (await selected.exists()) {
        await selected.delete();
      }
    });

    final shared = <(String, Uint8List, Rect)>[];
    messenger.setMockMethodCallHandler(share, (call) async {
      final args = call.arguments as Map;
      final file = File((args['paths'] as List).single as String);
      final origin = Rect.fromLTWH(
        args['originX'],
        args['originY'],
        args['originWidth'],
        args['originHeight'],
      );
      shared.add((path.extension(file.path), await file.readAsBytes(), origin));
      return 'fixture';
    });
    var cancel = false;
    final cancelled = <String>[];
    var saves = 0;
    var picks = 0;
    messenger.setMockMethodCallHandler(picker, (call) async {
      if (cancel) {
        cancelled.add(call.method);
        return null;
      }
      if (call.method == 'save') {
        await selected.writeAsBytes(call.arguments['bytes'] as Uint8List);
        saves++;
        return selected.path;
      }
      picks++;
      return [
        {
          'path': selected.path,
          'name': 'backup.json',
          'size': await selected.length(),
        },
      ];
    });

    Get.toNamed<void>(EHRoutes.download);
    await waitUntil(
      () => find.byType(DownloadTab).evaluate().isNotEmpty,
      'download page',
    );
    await tester.pumpAndSettle();
    final l10n = L10n.current;
    final button = find
        .byIcon(CupertinoIcons.arrow_up_arrow_down_square_fill)
        .hitTestable();
    final card = find.byType(DownloadGalleryItem).hitTestable();
    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<void> menu(String action) async {
      await tap(button);
      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      await tap(find.text(action));
    }

    void checkShare(String ext, Rect anchor) {
      final (actual, bytes, origin) = shared.last;
      expect(actual, ext);
      expect(bytes, isNotEmpty);
      expect(origin.isEmpty, isFalse);
      expect(origin.overlaps(anchor), isTrue);
      final view = tester.view;
      final bounds = Offset.zero & (view.physicalSize / view.devicePixelRatio);
      expect(origin.intersect(bounds), origin);
    }

    Finder segment(String label) => find
        .descendant(
          of: find.byType(CupertinoSlidingSegmentedControl<DownloadType>),
          matching: find.text(label),
        )
        .hitTestable();
    await tap(segment(l10n.p_Archiver));
    expect(card, findsNothing);
    await menu('Share ');
    await waitUntil(() => shared.isNotEmpty, 'task share');
    checkShare('.json', tester.getRect(button));
    expect(utf8.decode(shared.single.$2), isNot(contains('do-not-export')));
    await menu('Export');
    await waitUntil(() => saves == 1, 'save task backup');
    expect(await selected.readAsBytes(), shared.single.$2);
    await menu('Import');
    await waitUntil(() => picks == 1, 'pick backup');
    await tester.pumpAndSettle();
    expect(downloads.dState.galleryTaskMap[gid], same(task));
    debugPrint('TRANSFER archiver tab saved and skipped duplicate PASS');

    await tap(segment(l10n.tab_gallery));
    await isarHelper.resetGalleryDownload(gid);
    downloads.dState.galleryTaskMap.remove(gid);
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    await menu('Import');
    await waitUntil(() => card.evaluate().isNotEmpty, 'restored card');
    expect(
      (await isarHelper.findGalleryTaskByGid(gid))?.status,
      TaskStatus.complete.value,
    );
    expect((await downloads.getImageTasks(gid)).map((e) => e.ser), [1, 2]);
    debugPrint('TRANSFER gallery import restored both pages PASS');

    for (final ext in ['ZIP', 'EPUB']) {
      final previous = shared.length;
      // The mocked share channel returns without a system sheet. Allow the
      // outgoing Cupertino popup and its pointer barrier to finish first.
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(CupertinoActionSheet), findsNothing);
      expect(find.byType(CupertinoAlertDialog), findsNothing);
      expect(
        tester.widget<DownloadGalleryItem>(card).galleryTask.status,
        TaskStatus.complete.value,
      );
      await tester.pumpAndSettle();
      final target = tester.getCenter(card);
      debugPrint('TRANSFER press $ext at $target');
      // Pushing a popup cancels the active pointer. The live test binding
      // otherwise drops that device event and leaves the next long press stuck.
      final previousPropagation = binding.shouldPropagateDevicePointerEvents;
      binding.shouldPropagateDevicePointerEvents = true;
      try {
        await tester.longPressAt(target);
        await waitUntil(
          () => find.text(l10n.export).evaluate().isNotEmpty,
          'long press for $ext',
        );
      } finally {
        binding.shouldPropagateDevicePointerEvents = previousPropagation;
      }
      await tester.pumpAndSettle();
      await tap(find.text(l10n.export));
      await tap(find.text(ext));
      await waitUntil(() => shared.length > previous, 'share $ext');
      checkShare('.${ext.toLowerCase()}', tester.getRect(card));
      final archive = ZipDecoder().decodeBytes(shared.last.$2, verify: true);
      if (ext == 'ZIP') {
        expect(archive.files.map((e) => e.name), ['001.png', '002.png']);
      } else {
        expect(archive.first.name, 'mimetype');
        expect(archive.findFile('OEBPS/metadata.opf'), isNotNull);
      }
      expect(tester.takeException(), isNull);
      debugPrint(
        'TRANSFER $ext files=${archive.length} anchor=${shared.last.$3} PASS',
      );
    }

    cancel = true;
    await menu('Export');
    await waitUntil(() => cancelled.length == 1, 'save cancelled');
    await menu('Import');
    await waitUntil(() => cancelled.length == 2, 'import cancelled');
    expect(cancelled, ['save', 'any']);
    expect(saves, 1);
    expect(picks, 2);
    expect(card, findsOneWidget);
    cancel = false;
    await isarHelper.resetGalleryDownload(gid);
    downloads.dState.galleryTaskMap.remove(gid);
    await File(path.join(folder.path, '002.png')).delete();
    await tester.pumpAndSettle();
    await menu('Import');
    await waitUntil(() => card.evaluate().isNotEmpty, 'partial import');
    final partial = await isarHelper.findGalleryTaskByGid(gid);
    expect(partial?.status, TaskStatus.paused.value);
    expect(partial?.completCount, 1);
    expect(tester.takeException(), isNull);
    debugPrint('TRANSFER cancel and missing page paused PASS');
  });
}
