import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart' show CancelToken;
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/download/download_task_manager.dart';
import 'package:eros_fe/common/controller/download/gallery_files.dart';
import 'package:eros_fe/common/controller/download/image_download_processor.dart';
import 'package:eros_fe/common/controller/download/storage_adapter.dart';
import 'package:eros_fe/common/controller/download_controller.dart'
    show DownloadController;
import 'package:eros_fe/common/controller/download_state.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/app_dio/pdio.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

final _gif = base64Decode('R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==');

class _CachedProcessor extends ImageDownloadProcessor {
  _CachedProcessor(this.cache) : super(DownloadState(), _Cache());
  final File cache;

  @override
  Future<File?> cachedImage(String url) async => cache;
}

class _Cache extends Fake implements CacheController {
  @override
  final onStart = InternalFinalCallback<void>(callback: () {});
  @override
  final onDelete = InternalFinalCallback<void>(callback: () {});
}

// Replace persistence only. Use the real queue, processor, HTTP client and parser.
class _Pages extends StorageAdapter {
  @override
  Future<List<GalleryImageTask>> readImageTasks(int gid) async => [
    GalleryImageTask(
      gid: gid,
      token: '',
      ser: 1,
      status: TaskStatus.complete.value,
      filePath: '1.gif',
    ),
  ];
}

class _Tasks extends DownloadTaskManager {
  _Tasks(super.dState);
  final paused = Completer<void>();
  @override
  Future<void> saveTask(GalleryTask task) async {
    if (task.gid == 1 &&
        task.status == TaskStatus.paused.value &&
        !paused.isCompleted) {
      paused.complete();
    }
  }
}

class _Downloads extends DownloadController {
  @override
  Future<void> asyncInit() async {}
  final pages = _Pages();
  late final tasks = _Tasks(dState);
  @override
  StorageAdapter get storageAdapter => pages;
  @override
  DownloadTaskManager get taskManager => tasks;
}

class _Documents extends GalleryDocuments {
  bool fail = false;
  @override
  Future<String> publish(
    Uri parent,
    String name,
    Uint8List bytes, {
    CancelToken? token,
  }) async {
    expect(bytes, _gif);
    expect(name, '1.gif');
    if (fail) {
      throw const FileSystemException('write failed');
    }
    return '1 (2).gif';
  }
}

class _Settings extends EhSettingService {
  // Skip preferences and plugin initialization in this networking test.
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _User extends UserController {
  // Skip persistent profile setup for the synthetic test user.
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Binding extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

void main() {
  _Binding();
  late Directory temp;
  late String origin;
  late List<String> requests;
  late Completer<void> release;
  late Completer<void> secondStarted;
  late Completer<void> releaseSecond;

  final body = _gif;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('download-test-');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final previous = globalDioConfig;
    addTearDown(() async {
      await server.close(force: true);
      await temp.delete(recursive: true);
      globalDioConfig = previous;
      Get.reset();
    });
    origin = 'http://127.0.0.1:${server.port}';
    requests = [];
    release = Completer<void>();
    secondStarted = Completer<void>();
    releaseSecond = Completer<void>();
    server.listen((request) async {
      if (request.uri.path.startsWith('/pages/')) {
        final page = request.uri.queryParameters['p'];
        final parts = request.uri.pathSegments;
        requests.add('${parts.last}:$page');
        if (parts.last == '2') {
          secondStarted.complete();
          await releaseSecond.future;
        } else {
          await release.future;
        }
        final response = request.response;
        response.headers.contentType = ContentType.html;
        if (page == parts[1]) {
          response.statusCode = int.parse(parts[2]);
          response.write('<html></html>');
        } else {
          response.write(
            '<div id="gdt"><div class="gdtl"><a><img alt="1" src="thumb-1-1-x"></a></div></div>',
          );
        }
        await response.close();
        return;
      }
      final response = request.response;
      if (request.uri.path == '/bad.gif' || request.uri.path == '/html') {
        response.headers.contentType = request.uri.path == '/html'
            ? ContentType.html
            : ContentType('image', 'gif');
        response.write('<html>rate limit</html>');
        await response.close();
        return;
      }
      if (request.uri.path == '/429' || request.uri.path == '/509') {
        response.statusCode = int.parse(request.uri.pathSegments.single);
      } else if (request.uri.path == '/chunked') {
        response.headers.chunkedTransferEncoding = true;
      } else if (request.uri.path == '/truncated') {
        final socket = await response.detachSocket(writeHeaders: false);
        socket.write(
          'HTTP/1.1 200 OK\r\nContent-Length: 12\r\nConnection: close\r\n\r\npart',
        );
        await socket.close();
        return;
      } else {
        response.contentLength = body.length;
      }
      response.add(body);
      await response.close();
    });
    Get.testMode = true;
    Get.put(LocaleService());
    Get.put<EhSettingService>(_Settings());
    Get.put<UserController>(_User());
    Api.cacheOption = CacheOptions(store: MemCacheStore());
    globalDioConfig = DioHttpConfig(baseUrl: origin);
  });

  test('empty previews cannot be used as a page size', () async {
    final processor = ImageDownloadProcessor(DownloadState(), _Cache());
    final url = '$origin/pages/0/200/empty';
    release.complete();
    await expectLater(
      processor.fetchFirstPageCount(url),
      throwsFormatException,
    );
    await expectLater(
      processor.fetchImageList(
        ser: 2,
        fileCount: 2,
        url: url,
        firstPageCount: 0,
      ),
      throwsArgumentError,
    );
    expect(requests, ['empty:0']);
  });

  for (final code in [429, 509]) {
    test('browsing keeps the empty list fallback for $code', () async {
      release.complete();
      expect(
        await getGalleryImageList('$origin/pages/0/$code/browse', page: 0),
        isEmpty,
      );
    });
    for (final page in [0, 1]) {
      test(
        'download page $page HTTP $code pauses active and waiting galleries',
        () async {
          Get.put<CacheController>(_Cache());
          final controller = _Downloads()..onInit();
          addTearDown(controller.onClose);
          controller.setConcurrentGalleries(2);
          controller.setMultiDownload(1);
          final state = controller.dState;
          await File('${temp.path}/1.gif').writeAsBytes(_gif);
          for (final id in [1, 2, 3]) {
            state.galleryTaskMap[id] = GalleryTask(
              gid: id,
              token: '',
              title: 'test',
              dirPath: temp.path,
              url: '$origin/pages/$page/$code/$id',
              fileCount: 2,
              completCount: 1,
              status: TaskStatus.paused.value,
            );
            await controller.galleryTaskResume(id);
          }
          // Hold the second gallery's real HTTP request open across the limit.
          await secondStarted.future.timeout(const Duration(seconds: 5));
          expect(controller.gallerySlotManager.isGalleryWaiting(3), isTrue);
          release.complete();
          await controller.tasks.paused.future.timeout(
            const Duration(seconds: 3),
          );
          releaseSecond.complete();
          // Also observe one full automatic-repair interval on the later page.
          await Future<void>.delayed(
            page == 1 && code == 429
                ? kQuickRestartDelay + const Duration(milliseconds: 100)
                : Duration.zero,
          );
          expect(state.errInfoMap[1], '$code');
          expect(
            state.galleryTasks.map((t) => t.status),
            everyElement(TaskStatus.paused.value),
          );
          expect(state.cancelTokenMap[1]?.isCancelled, isTrue);
          expect(state.cancelTokenMap[2]?.isCancelled, isTrue);
          expect(state.cancelTokenMap.containsKey(3), isFalse);
          expect(controller.gallerySlotManager.activeGalleriesCount, 0);
          expect(controller.gallerySlotManager.waitingCount, 0);
          expect(state.quickRestartCounts.values, everyElement(0));
          expect(state.reDownloadCounts, isEmpty);
          expect(
            requests,
            unorderedEquals(['1:0', '2:0', if (page == 1) '1:1']),
          );
        },
      );
    }
  }

  test(
    'a cancelled transfer cannot truncate or delete the published page',
    () async {
      final processor = ImageDownloadProcessor(DownloadState(), _Cache());
      final token = CancelToken();
      final file = File('${temp.path}/1.gif')..writeAsBytesSync([9]);
      List<int>? duringWrite;
      await expectLater(
        processor.downloadToPath(
          '$origin/test.gif',
          temp.path,
          '1',
          cancelToken: token,
          progressCallback: (_, _) {
            duringWrite = file.readAsBytesSync();
            token.cancel();
          },
        ),
        throwsA(isA<Exception>()),
      );
      expect(duringWrite, [9]);
      await processor.downloadToPath('$origin/test.gif', temp.path, '1');
      expect(await file.readAsBytes(), body);
      expect(temp.listSync(), hasLength(1));
    },
  );

  test('network transfer records only a successful SAF publication', () async {
    final old = Global.extStoreTempPath;
    Global.extStoreTempPath = temp.path;
    addTearDown(() {
      Global.extStoreTempPath = old;
    });
    final docs = _Documents();
    final processor = ImageDownloadProcessor(
      DownloadState(),
      _Cache(),
      documents: docs,
    );
    final recorded = <String>[];
    Future<void> download() => processor.downloadToPath(
      '$origin/test.gif',
      'content://provider/tree/usb/document/usb%2Fgallery',
      '1',
      onDownloadCompleteWithFileName: (name) async {
        recorded.add(name);
      },
    );
    docs.fail = true;
    await expectLater(download(), throwsA(isA<FileSystemException>()));
    expect(recorded, isEmpty);
    docs.fail = false;
    await download();
    expect(recorded, ['1 (2).gif']);
    expect(Directory('${temp.path}/temp_download').listSync(), isEmpty);
  });
  for (final source in ['html', 'bad.gif']) {
    test(
      'HTTP 200 $source cannot replace a valid page or report completion',
      () async {
        final original = File('${temp.path}/1.gif')..writeAsBytesSync(body);
        final processor = ImageDownloadProcessor(DownloadState(), _Cache());
        await expectLater(
          processor.downloadToPath(
            '$origin/$source',
            temp.path,
            '1',
            onDownloadCompleteWithFileName: (_) async =>
                fail('unexpected completion'),
          ),
          throwsFormatException,
        );
        expect(await original.readAsBytes(), body);
        expect(temp.listSync(), hasLength(1));
      },
    );
  }

  test(
    'corrupt cache falls back to a valid chunked image exactly once',
    () async {
      final cache = File('${temp.path}/cache')..writeAsStringSync('error');
      final names = <String>[];
      await _CachedProcessor(cache).downloadToPath(
        '$origin/chunked',
        temp.path,
        '1',
        onDownloadCompleteWithFileName: (name) async {
          names.add(name);
        },
      );
      expect(names, hasLength(1));
      expect(await File('${temp.path}/${names.single}').readAsBytes(), body);
    },
  );

  for (final code in [429, 509]) {
    test('direct image response preserves HTTP $code', () async {
      await expectLater(
        ehDownload(url: '$origin/$code', savePath: '${temp.path}/image'),
        throwsA(
          predicate<Object>(
            (e) => DownloadController.downloadLimitCode(e) == code,
          ),
        ),
      );
    });
  }

  for (final kind in ['known', 'chunked']) {
    test(
      '$kind download awaits exactly one completion after writing',
      () async {
        final file = File('${temp.path}/image');
        int completed = 0;
        await ehDownload(
          url: '$origin/$kind',
          savePath: file.path,
          onDownloadComplete: () async {
            expect(await file.readAsBytes(), body);
            completed++;
          },
        );
        expect(completed, 1);
      },
    );
  }
  for (final kind in ['cancelled', 'truncated']) {
    test('$kind download cannot complete', () async {
      final token = CancelToken();
      var completed = false;
      final future = ehDownload(
        url: '$origin/$kind',
        savePath: '${temp.path}/image',
        progressCallback: (_, _) {
          if (kind == 'cancelled') {
            token.cancel();
          }
        },
        cancelToken: token,
        onDownloadComplete: () {
          completed = true;
        },
      );
      await expectLater(future, throwsA(isA<Exception>()));
      expect(completed, isFalse);
    });
  }
}
