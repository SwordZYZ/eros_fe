import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart' show CancelToken;
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/download/gallery_files.dart';
import 'package:eros_fe/common/controller/download/image_download_processor.dart';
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
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

final _gif = base64Decode('R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==');

class _CachedProcessor extends ImageDownloadProcessor {
  _CachedProcessor(this.cache) : super(DownloadState(), _Cache());
  final File cache;

  @override
  Future<File?> cachedImage(String url) async => cache;
}

class _Cache extends Fake implements CacheController {}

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
    server.listen((request) async {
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
