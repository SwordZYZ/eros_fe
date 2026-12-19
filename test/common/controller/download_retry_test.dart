import 'dart:async';

import 'package:dio/dio.dart';
import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/download/download_monitor.dart';
import 'package:eros_fe/common/controller/download/download_task_manager.dart';
import 'package:eros_fe/common/controller/download/gallery_slot_manager.dart'
    show GallerySlotManager;
import 'package:eros_fe/common/controller/download/image_download_processor.dart';
import 'package:eros_fe/common/controller/download_controller.dart'
    show DownloadController;
import 'package:eros_fe/common/controller/download_state.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/component/quene_task/quene_task.dart'
    show TaskCancelToken;
import 'package:eros_fe/models/base/eh_models.dart' show GalleryImage;
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;

class _Service extends Fake {
  final onStart = InternalFinalCallback<void>(callback: () {});
  final onDelete = InternalFinalCallback<void>(callback: () {});
}

class _Unavailable extends ImageDownloadProcessor {
  _Unavailable(super.state, super.cache);
  int attempts = 0;

  @override
  Future<GalleryImage?> checkAndGetImageList(
    int gid,
    int itemSer,
    int fileCount,
    int firstPageCount,
    String? url, {
    CancelToken? cancelToken,
    Function? addAllImagesCallback,
    Function? getImageObjCallback,
  }) async {
    attempts++;
    await Future<void>.delayed(const Duration(milliseconds: 440));
    final request = RequestOptions(path: '/page');
    throw DioException.badResponse(
      statusCode: 503,
      requestOptions: request,
      response: Response(requestOptions: request, statusCode: 503),
    );
  }
}

class _Settings extends _Service implements EhSettingService {}

class _Cache extends _Service implements CacheController {}

// Keep the controller's public entry points, without Isar or network requests.
class _Tasks extends Fake implements DownloadTaskManager {
  final pauses = <bool>[];
  final resumes = <int>[];

  @override
  Future<GalleryTask?> galleryTaskPaused(
    int gid, {
    bool silent = false,
    Function? cancelTimerCallback,
  }) async {
    cancelTimerCallback?.call(gid);
    pauses.add(silent);
    return null;
  }

  @override
  Future<GalleryTask?> galleryTaskUpdateStatus(
    int gid,
    TaskStatus status,
  ) async => null;

  @override
  Future<void> galleryTaskResume(
    int gid, {
    Function? addGalleryTaskCallback,
  }) async {
    resumes.add(gid);
  }

  @override
  Future<void> galleryTaskRestart(
    int gid, {
    Function? addGalleryTaskCallback,
  }) async {}

  @override
  Future<GalleryTask?> galleryTaskComplete(
    int gid, {
    Function? cancelTimerCallback,
  }) async => null;

  @override
  Future<void> removeDownloadGalleryTask({
    required int gid,
    bool shouldDeleteContent = true,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('reconcile progress from unique completed pages with a path', () {
    GalleryImageTask page(
      int ser, {
      String? path = 'page.jpg',
      int status = 3,
    }) => GalleryImageTask(
      gid: 1,
      token: '',
      ser: ser,
      filePath: path,
      status: status,
    );
    expect(
      DownloadController.completedPages([
        page(1),
        page(1),
        page(2, path: null),
        page(3, status: 2),
        page(4),
        page(5),
        page(0),
      ], 4),
      {1, 4},
    );
    expect(DownloadController.completedPages([], 4), isEmpty);
  });
  group('gallery download retries', () {
    late DownloadController controller;
    late DownloadState state;
    late _Tasks tasks;
    late _Unavailable processor;
    setUp(() {
      Get.testMode = true;
      Get.put<EhSettingService>(_Settings());
      final cache = Get.put<CacheController>(_Cache());
      controller = DownloadController();
      state = controller.dState;
      tasks = _Tasks();
      controller.taskManager = tasks;
      processor = _Unavailable(state, cache);
      controller.imageProcessor = processor;
      controller.downloadMonitor = DownloadMonitor(state);
      controller.gallerySlotManager = GallerySlotManager(
        maxConcurrentGalleries: 1,
        onStartGallery: (_) => fail('unexpected download'),
        onUpdateStatus: controller.galleryTaskUpdateStatus,
      );
      for (final gid in [1, 10]) {
        state.quickRestartCounts[gid] = 3;
        state.receivedBytes[gid] = 500;
        state.lastCounts[gid] = [0, 500];
        state.noSpeed[gid] = 30;
        state.downloadSpeeds[gid] = '500 B';
        state.downloadCounts['${gid}_2'] = 500;
        state.reDownloadCounts['${gid}_2'] = 2;
        state.imageSourceIds['${gid}_2'] = 'source';
      }
    });
    tearDown(() {
      Get.reset();
    });

    void expectClean({required bool active}) {
      expect(state.quickRestartCounts, {if (active) 1: 0, 10: 3});
      expect(state.receivedBytes, {10: 500});
      expect(state.lastCounts, {
        10: [0, 500],
      });
      expect(state.noSpeed, {10: 30});
      expect(state.downloadSpeeds, {10: '500 B'});
      expect(state.downloadCounts, {'10_2': 500});
      expect(state.reDownloadCounts, {'10_2': 2});
      expect(state.imageSourceIds, {'10_2': 'source'});
    }

    CancelToken startRun() {
      state.galleryTaskMap[1] = GalleryTask(
        gid: 1,
        title: 'test',
        token: 'test',
        dirPath: null,
        fileCount: 2,
        completCount: 1,
        status: TaskStatus.running.value,
      );
      final token = CancelToken();
      state.cancelTokenMap[1] = token;
      return token;
    }

    void drain() {
      controller.onImageRunDrained(1, startRun());
    }

    testWidgets('persistent 503 finishes four backoffs per round then pauses', (
      tester,
    ) async {
      state.beginDownloadRound(1);
      for (var round = 0; round <= 3; round++) {
        final token = startRun();
        controller.initDownloadStateChkTimer(1);
        final work = controller
            .downloadImageWithRetry(
              galleryTask: state.galleryTaskMap[1]!,
              itemSer: 2,
              oriImageTask: null,
              groupCount: 2,
              maxCompleteSer: 1,
              completed: {1},
              downloadParentPath: '',
              cancelToken: token,
            )
            .then((_) => controller.onImageRunDrained(1, token));
        for (final seconds in [2, 4, 8, 16]) {
          await tester.pump(const Duration(milliseconds: 440));
          final before = processor.attempts;
          await tester.pump(
            Duration(seconds: seconds) - const Duration(milliseconds: 1),
          );
          expect(processor.attempts, before);
          await tester.pump(const Duration(milliseconds: 1));
          expect(processor.attempts, before + 1);
        }
        await tester.pump(const Duration(milliseconds: 440));
        await work;
        expect(tasks.pauses, hasLength(round));
        await tester.pump(kQuickRestartDelay);
        expect(tasks.pauses, hasLength(round + 1));
      }
      expect(processor.attempts, 20);
      expect(tasks.pauses, [true, true, true, false]);
      expect(tasks.resumes, hasLength(3));
      expect(state.errInfoMap[1], '缺 1 张，自动重试已用完');
      expect(state.quickRestartCounts[10], 3);
      await controller.galleryTaskResume(1);
      expect(state.quickRestartCounts[1], 0);
      expect(state.errInfoMap.containsKey(1), isFalse);
    });

    testWidgets(
      'three quick restarts then pause, even across automatic recovery',
      (tester) async {
        state.quickRestartCounts[1] = 0;
        for (var attempt = 1; attempt <= 3; attempt++) {
          drain();
          await tester.pump(kQuickRestartDelay);
          expect(state.quickRestartCounts[1], attempt);
          expect(tasks.resumes, hasLength(attempt));
        }
        // Trigger the actual stall timer with a full window of zero speed.
        state.cancelTokenMap[1] = CancelToken();
        state.lastCounts[1] = [500, 500];
        state.noSpeed[1] = kRetryThresholdTime;
        controller.initDownloadStateChkTimer(1);
        await tester.pump(const Duration(seconds: kPeriodSeconds));
        expect(tasks.resumes, hasLength(3));
        expect(state.receivedBytes[1], 500);
        expect(state.imageSourceIds['1_2'], 'source');
        expect(tasks.pauses, [true, true, true, false]);
        expect(tasks.resumes, hasLength(3));
        expect(state.quickRestartCounts[1], 3);
        expect(state.errInfoMap[1], '缺 1 张，自动重试已用完');
        await controller.galleryTaskResume(1);
        drain();
        await tester.pump(kQuickRestartDelay);
        expect(state.quickRestartCounts[1], 1);
      },
    );

    testWidgets('stall consumes the same budget as drained rounds', (
      tester,
    ) async {
      state.beginDownloadRound(1);
      startRun();
      controller.initDownloadStateChkTimer(1);
      await tester.pump(const Duration(seconds: 31));
      expect(state.quickRestartCounts[1], 1);
      for (var i = 0; i < 3; i++) {
        drain();
        await tester.pump(kQuickRestartDelay);
      }
      expect(tasks.pauses, [true, true, true, false]);
      expect(tasks.resumes, hasLength(3));
    });

    testWidgets('waiting for a shared slot does not trigger stall recovery', (
      tester,
    ) async {
      final gate = Completer<void>();
      state.imageScheduler.schedule(CancelToken(), () => gate.future);
      drain();
      final token = state.cancelTokenMap[1]!;
      state.imageScheduler.schedule(token, () async {});
      state.noSpeed[1] = kRetryThresholdTime;
      controller.initDownloadStateChkTimer(1);
      await tester.pump(const Duration(seconds: kPeriodSeconds));
      expect(state.noSpeed[1], 0);
      expect(tasks.pauses, isEmpty);
      token.cancel();
      gate.complete();
      controller.onClose();
      await tester.pump(kQuickRestartDelay);
    });

    testWidgets('delayed check cannot consume a replacement task retry', (
      tester,
    ) async {
      drain();
      state.beginDownloadRound(1);
      state.cancelTokenMap[1] = CancelToken();
      await tester.pump(kQuickRestartDelay);
      expectClean(active: true);
      expect(tasks.pauses, isEmpty);
    });

    test('manual resume after exhaustion starts a fresh round', () async {
      await controller.galleryTaskResume(1);
      expectClean(active: true);
    });

    test(
      'delete and recreate the same GID without affecting another gallery',
      () async {
        state.taskCancelTokens[1] = TaskCancelToken()..cancel();
        await controller.removeDownloadGalleryTask(gid: 1);
        expect(state.taskCancelTokens.containsKey(1), isFalse);
        expectClean(active: false);
        state.beginDownloadRound(1);
        expectClean(active: true);
        expect(state.tryQuickRestart(1), isTrue);
        expect(state.quickRestartCounts, {1: 1, 10: 3});
      },
    );

    test('completion clears state and redownload starts fresh', () async {
      await controller.galleryTaskComplete(1);
      expectClean(active: false);
      await controller.galleryTaskRestart(1);
      expectClean(active: true);
    });

    test('restart discards a previous failed round', () async {
      final old = CancelToken();
      state.cancelTokenMap[1] = old;
      state.errInfoMap[1] = 'previous failure';
      await controller.galleryTaskRestart(1);
      expect(old.isCancelled, isTrue);
      expect(state.errInfoMap, isEmpty);
      expectClean(active: true);
    });

    test(
      'queued gallery removed before its slot opens cannot restart',
      () async {
        final slots = controller.gallerySlotManager;
        GalleryTask gallery(int id) => GalleryTask(
          gid: id,
          token: '',
          title: 'test',
          fileCount: 4,
          dirPath: null,
          status: TaskStatus.enqueued.value,
        );
        // Fill the only slot without actually starting a download.
        await slots.onGalleryStatusChanged(10, TaskStatus.running);
        slots.addGalleryTask(gallery(1));
        expect(slots.isGalleryWaiting(1), isTrue);
        await controller.removeDownloadGalleryTask(gid: 1);
        expect(slots.isGalleryWaiting(1), isFalse);
        await slots.onGalleryStatusChanged(10, TaskStatus.complete);
      },
    );
  });
  test('sample window and cumulative bytes survive single-image retry', () {
    final state = DownloadState();
    final monitor = DownloadMonitor(state);
    for (int i = 0; i <= 20; i++) {
      state.receivedBytes[1] = i * 300;
      state.downloadCounts['1_2'] = i.isOdd ? 0 : 300;
      monitor.updateDownloadSpeed(1);
    }
    expect(state.downloadSpeeds[1], '300.00 B');
    expect(state.lastCounts[1], hasLength(11));
  });
  test('stall monitor fires once and clears on progress', () {
    final state = DownloadState();
    final monitor = DownloadMonitor(state);
    final events = <int>[];
    void tick() {
      monitor.updateDownloadSpeed(1);
      monitor.checkDownloadStall(1, onRetryNeededCallback: events.add);
    }

    for (int i = 0; i < 30; i++) {
      tick();
    }
    expect(events, isEmpty);
    tick();
    expect(events, [1]);
    tick();
    state.receivedBytes[1] = 500;
    tick();
    expect(state.noSpeed[1], 0);
    expect(events, [1]);
  });
  test(
    'first retry allows switching source, success forgets source for that page',
    () {
      final state = DownloadState();
      final processor = ImageDownloadProcessor(state, _Cache());
      expect(processor.shouldUseSourceId(1, 2), isFalse);
      processor.incrementReDownloadCount(1, 2);
      expect(processor.shouldUseSourceId(1, 2), isTrue);
      state.imageSourceIds.addAll({'1_2': 'a', '1_3': 'b'});
      processor.resetReDownloadCount(1, 2);
      expect(processor.shouldUseSourceId(1, 2), isFalse);
      expect(state.imageSourceIds, {'1_3': 'b'});
    },
  );
}
