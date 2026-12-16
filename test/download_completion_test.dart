import 'dart:io';

import 'package:dio/dio.dart' show CancelToken;
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:eros_fe/common/controller/download_controller.dart'
    show DownloadController;
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/app_dio/pdio.dart';
import 'package:eros_fe/network/request.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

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
  final body = [1, 2, 3, 4];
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
