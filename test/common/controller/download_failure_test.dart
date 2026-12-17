import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/download/download_monitor.dart';
import 'package:eros_fe/common/controller/download/download_task_manager.dart';
import 'package:eros_fe/common/controller/download/gallery_slot_manager.dart'
    show GallerySlotManager;
import 'package:eros_fe/common/controller/download/image_download_processor.dart';
import 'package:eros_fe/common/controller/download/storage_adapter.dart';
import 'package:eros_fe/common/controller/download_controller.dart'
    show DownloadController;
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/network/app_dio/exception.dart'
    show BadRequestException, BadServiceException, Image509Exception;
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Service extends Fake {
  final onStart = InternalFinalCallback<void>(callback: () {});
  final onDelete = InternalFinalCallback<void>(callback: () {});
}

class _Settings extends _Service implements EhSettingService {}

class _Cache extends _Service implements CacheController {}

class _Store extends StorageAdapter {
  bool failRead = false;
  int count = 1;
  @override
  Future<List<GalleryImageTask>> readImageTasks(int gid) async {
    if (failRead) {
      throw StateError('read');
    }
    return [
      for (int i = 1; i <= count; i++)
        GalleryImageTask(
          gid: gid,
          token: '',
          ser: i,
          status: TaskStatus.complete.value,
          filePath: '$i.gif',
        ),
    ];
  }
}

class _Manager extends DownloadTaskManager {
  _Manager(super.dState, {required super.storageAdapter});
  bool failWrite = false;
  final saved = <int, GalleryTask>{};

  @override
  Future<void> saveTask(GalleryTask task) async {
    if (failWrite && task.gid == 1) {
      throw StateError('write');
    }
    saved[task.gid] = task;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  late DownloadController controller;
  late _Manager manager;
  late _Store store;
  late GallerySlotManager slots;
  late List<int> starts;
  setUp(() async {
    Get.put<EhSettingService>(_Settings());
    Get.put<CacheController>(_Cache());
    folder = await Directory.systemTemp.createTemp('gallery-test-');
    starts = [];
    controller = DownloadController();
    final state = controller.dState;
    controller.storageAdapter = store = _Store();
    controller.taskManager = manager = _Manager(state, storageAdapter: store);
    controller.downloadMonitor = DownloadMonitor(state);
    controller.gallerySlotManager = slots = GallerySlotManager(
      maxConcurrentGalleries: 1,
      onStartGallery: (task) => starts.add(task.gid),
      onUpdateStatus: controller.galleryTaskUpdateStatus,
    );
    for (final id in [1, 2]) {
      final task = GalleryTask(
        gid: id,
        token: '',
        title: 'test',
        dirPath: folder.path,
        fileCount: 1,
        completCount: id == 1 ? 1 : 0,
        status: id == 1 ? TaskStatus.running.value : TaskStatus.enqueued.value,
      );
      state.galleryTaskMap[id] = task;
      slots.addGalleryTask(task);
    }
    state.cancelTokenMap[1] = CancelToken();
    expect(starts, [1]);
  });
  tearDown(() async {
    Get.reset();
    await folder.delete(recursive: true);
  });
  test(
    'opening completed downloads pauses on missing, empty and corrupt pages',
    () async {
      final state = controller.dState;
      store.count = 4;
      state.galleryTaskMap[1] = state.galleryTaskMap[1]!.copyWith(
        status: TaskStatus.complete.value,
        fileCount: 4,
        completCount: 4,
        coverImage: '1.gif',
      );
      File file(int page) => File('${folder.path}/$page.gif');
      final bytes = base64Decode(
        'R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==',
      );
      for (var i = 1; i <= 4; i++) {
        await file(i).writeAsBytes(bytes);
      }
      expect(await controller.getImageTasks(1), hasLength(4));
      await file(1).delete();
      await file(2).writeAsBytes([]);
      await file(3).writeAsString('<html>error</html>');
      expect(await controller.getImageTasks(1), isEmpty);
      expect(manager.saved[1]?.status, TaskStatus.paused.value);
      expect(manager.saved[1]?.completCount, 1);
      expect(manager.saved[1]?.coverImage, isNull);
      expect(await file(4).readAsBytes(), bytes);
    },
  );

  for (final fault in ['read', 'write', '.info']) {
    test(
      'completion failure ($fault) releases slot and allows retry',
      () async {
        final state = controller.dState;
        final info = '${folder.path}/.info';
        store.failRead = fault == 'read';
        manager.failWrite = fault == 'write';
        if (fault == '.info') {
          await Directory(info).create();
        }
        expect(await controller.galleryTaskComplete(1), isNull);
        expect(starts, [1, 2]);
        expect(state.galleryTaskMap[1]?.status, TaskStatus.paused.value);
        expect(state.galleryTaskMap[1]?.completCount, 1);
        expect(state.cancelTokenMap[1]?.isCancelled, isTrue);
        expect(state.errInfoMap[1], isNotEmpty);
        expect(
          folder.listSync().where((file) => file.path.endsWith('.tmp')),
          isEmpty,
        );
        if (fault == '.info') {
          await Directory(info).delete();
        }
        store.failRead = manager.failWrite = false;
        await controller.galleryTaskResume(1);
        expect(slots.isGalleryWaiting(1), isTrue);
        await slots.onGalleryStatusChanged(2, TaskStatus.complete);
        expect(starts, [1, 2, 1]);
        await controller.galleryTaskComplete(1);
        expect(manager.saved[1]?.status, TaskStatus.complete.value);
        expect(manager.saved[1]?.completCount, 1);
        expect(await File(info).readAsLines(), hasLength(2));
        expect(slots.isGalleryActive(1), isFalse);
      },
    );
  }
  test('converted exceptions distinguish limits from server failures', () {
    expect(
      DownloadController.downloadLimitCode(BadRequestException(code: 429)),
      429,
    );
    expect(
      DownloadController.downloadLimitCode(BadServiceException(code: 509)),
      509,
    );
    expect(DownloadController.downloadLimitCode(Image509Exception()), 509);
    expect(
      DownloadController.downloadLimitCode(BadServiceException(code: 503)),
      isNull,
    );
  });
  test(
    'a limit during completion takes precedence over stale results',
    () async {
      final completion = controller.galleryTaskComplete(1);
      await controller.pauseForDownloadLimit(1, 509);
      expect(await completion, isNull);
      expect(manager.saved[1]?.status, TaskStatus.paused.value);
      expect(starts, [1]);
    },
  );
  test('limit freezes the queue before releasing any slots', () async {
    final state = controller.dState;
    await controller.pauseForDownloadLimit(1, 429);
    expect(starts, [1]);
    expect(state.cancelTokenMap[1]?.isCancelled, isTrue);
    expect(slots.isGalleryActive(1), isFalse);
    expect(slots.isGalleryWaiting(2), isFalse);
    expect(manager.saved.values.map((task) => task.status), [
      TaskStatus.paused.value,
      TaskStatus.paused.value,
    ]);
    await controller.galleryTaskResume(2);
    await controller.galleryTaskResume(1);
    expect(starts, [1, 2]);
    expect(slots.isGalleryWaiting(1), isTrue);
  });
  test('509 placeholder links stop before cache or network access', () async {
    final processor = ImageDownloadProcessor(
      controller.dState,
      Get.find<CacheController>(),
    );
    for (final name in ['509.gif', '509s.gif']) {
      await expectLater(
        processor.downloadToPath(
          'https://example.org/img/$name',
          folder.path,
          '1',
        ),
        throwsA(
          predicate<Object>(
            (e) => DownloadController.downloadLimitCode(e) == 509,
          ),
        ),
      );
    }
  });
}
