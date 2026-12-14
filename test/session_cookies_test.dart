import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/extension.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/app_dio/dio_file_service.dart';
import 'package:eros_fe/network/app_dio/http_config.dart';
import 'package:eros_fe/network/app_dio/proxy.dart';
import 'package:eros_fe/network/dio_interceptor/eh_cookie_interceptor/eh_cookie_interceptor.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/network/session_cookies.dart';
import 'package:eros_fe/pages/login/controller/login_controller.dart';
import 'package:eros_fe/route/app_pages.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;

class _Settings extends EhSettingService {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Session extends UserController {
  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  Future<void> clearSessionData() async {}
}

const _user = User(
  memberId: '42',
  passHash: '0123456789abcdef0123456789abcdef',
  userAgent: 'TestUA',
  igneous: 'private',
  cfClearance: 'challenge',
  cfDuid: 'marker',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserController session;
  late Dio dio;
  setUp(() {
    Get.testMode = true;
    Api.cacheOption = CacheOptions(store: MemCacheStore());
    Get.put(LocaleService());
    Get.put<EhSettingService>(_Settings());
    session = Get.put<UserController>(_Session())..user(_user);
    dio = Dio();
    dio.interceptors.add(EhCookieInterceptor(dio));
  });
  tearDown(() {
    dio.close();
    Get.reset();
  });

  void respond(FutureOr<Response> Function(RequestOptions) build) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) async {
          h.resolve(await build(o), true);
        },
      ),
    );
  }

  test(
    'third party, downgrade and lookalike origins cannot read or write credentials',
    () async {
      respond((o) {
        expect(o.headers['cookie'], isNull);
        expect(o.headers['user-agent'], isNot('TestUA'));
        return Response(
          requestOptions: o,
          headers: Headers.fromMap({
            'set-cookie': ['igneous=bad'],
          }),
        );
      });
      for (final target in [
        'https://api.github.com',
        'https://e-hentai.org.example.invalid',
        'http://exhentai.org',
        'https://exhentai.org:444',
        'https://user@exhentai.org',
      ]) {
        await dio.get<void>(
          target,
          options: Options(headers: {'Cookie': 'stale'}),
        );
      }
      expect(session.user.value, _user);
    },
  );

  test(
    'EX and EH receive separate credentials and identity cannot be overwritten',
    () async {
      respond((o) {
        expect(o.followRedirects, isFalse);
        final ex = o.uri.host == SessionCookies.ex;
        expect(o.headers['cookie'], contains('ipb_member_id=42'));
        expect(
          o.headers['cookie'],
          ex ? contains('igneous=private') : isNot(contains('igneous')),
        );
        expect(
          o.headers['cookie'],
          ex ? isNot(contains('cf_')) : contains('cf_clearance=challenge'),
        );
        return Response(
          requestOptions: o,
          headers: Headers.fromMap({
            'set-cookie': ['ipb_member_id=44', 'igneous=bad'],
          }),
        );
      });
      await dio.get<void>('https://e-hentai.org');
      await dio.get<void>('https://exhentai.org');
      expect(session.user.value, _user);
    },
  );

  const coverPath = '/w/12/345/1234567-Ab_09xYz.webp';
  const exCover = 'https://s.exhentai.org$coverPath';

  void mockImageRequests(
    void Function(RequestOptions, RequestInterceptorHandler) handle,
  ) {
    final previous = globalDioConfig;
    addTearDown(() => globalDioConfig = previous);
    globalDioConfig = DioHttpConfig(
      interceptors: [InterceptorsWrapper(onRequest: handle)],
    );
  }

  test(
    'WebP covers use the EX origin as Referer only on the direct route',
    () async {
      final requests = <RequestOptions>[];
      mockImageRequests((o, handler) {
        requests.add(o);
        handler.resolve(
          Response<ResponseBody>(
            requestOptions: o,
            statusCode: 200,
            data: ResponseBody.fromBytes([1, 2, 3], 200),
            headers: Headers.fromMap({
              'content-type': ['image/webp'],
            }),
          ),
          true,
        );
      });
      for (final redirect in [false, true]) {
        Get.find<EhSettingService>().redirectThumbLink = redirect;
        final url = exCover.handleUrl;
        expect(url, redirect ? 'https://ehgt.org$coverPath' : exCover);
        expect(url.handleUrl, url);
        final file = await DioFileService().get(
          url,
          headers: {'Cookie': 'stale'},
        );
        expect(await file.content.expand((chunk) => chunk).toList(), [1, 2, 3]);
        final request = requests.last;
        expect(request.uri.toString(), url);
        expect(
          request.headers['referer'],
          redirect ? isNull : 'https://exhentai.org/',
        );
        expect(request.headers['cookie'], isNull);
        expect(request.headers['user-agent'], isNot('TestUA'));
        expect(SessionCookies.trusted(request.uri), isFalse);
      }
      expect(requests, hasLength(2));
    },
  );

  test('only known thumbnail addresses are rewritten', () {
    Get.find<EhSettingService>().redirectThumbLink = true;
    for (final url in [
      'http://s.exhentai.org$coverPath',
      'https://s.exhentai.org.evil.invalid$coverPath',
      'https://s.exhentai.org:8443$coverPath',
      'https://user@s.exhentai.org$coverPath',
      '$exCover?token=private',
      'https://example.invalid/?next=$exCover',
      'https://s.exhentai.org/w/12/345/not-a-cover.webp',
      'https://s.exhentai.org/other/1234567-abcdefgh.webp',
      'https://example.hath.network$coverPath',
    ]) {
      expect(url.handleUrl, url);
    }
    const legacy = 'ab/cd/0123456789abcdef0123456789abcdef01234567-1-2-3-l.jpg';
    expect(
      'https://exhentai.org/t/$legacy'.handleUrl,
      'https://ehgt.org/$legacy',
    );
    expect(
      'https://s.exhentai.org/t/$legacy'.handleUrl,
      'https://ehgt.org/$legacy',
    );
    const fake = 'https://exhentai.org.invalid/t/$legacy';
    expect(fake.handleUrl, fake);
  });

  for (final status in [200, 403]) {
    test(
      'cover rejects HTTP $status HTML and redacts the URL and body',
      () async {
        mockImageRequests((options, handler) {
          final response = Response<ResponseBody>(
            requestOptions: options,
            statusCode: status,
            data: ResponseBody.fromString('<html>secret</html>', status),
            headers: Headers.fromMap({
              'content-type': ['text/html; charset=utf-8'],
            }),
          );
          if (options.validateStatus(status)) {
            handler.resolve(response, true);
          } else {
            handler.reject(
              DioException.badResponse(
                statusCode: status,
                requestOptions: options,
                response: response,
              ),
            );
          }
        });
        final reason = status == 200 ? 'notImage' : 'badResponse';
        await expectLater(
          DioFileService().get('https://ehgt.org/private.webp?key=secret'),
          throwsA(
            isA<HttpException>().having(
              (e) => e.message,
              'diagnostic',
              'Image request failed host=ehgt.org status=$status type=text/html reason=$reason',
            ),
          ),
        );
      },
    );
  }

  test('cross-origin redirect rechecks headers', () async {
    final hosts = <String>[];
    respond((o) {
      hosts.add(o.uri.host);
      if (hosts.length == 1) {
        return Response(
          requestOptions: o,
          statusCode: 302,
          headers: Headers.fromMap({
            'location': ['https://example.invalid/file'],
          }),
        );
      }
      expect(o.headers['cookie'], isNull);
      expect(o.headers['user-agent'], isNot('TestUA'));
      return Response(requestOptions: o, statusCode: 200);
    });
    await dio.get<dynamic>('https://exhentai.org/');
    expect(hosts, ['exhentai.org', 'example.invalid']);
  });

  test('EX invalidation is targeted and absent fields are retained', () async {
    final uri = Uri.parse('https://exhentai.org');
    for (final value in [
      'mystery',
      '',
      'old; Max-Age=0',
      'old; Expires=Wed, 21 Oct 2015 07:28:00 GMT',
    ]) {
      final parsed = SessionCookies.parse(uri, ['igneous=' + value]);
      expect(SessionCookies.update(_user, uri, parsed).igneous, '');
    }
    expect(
      SessionCookies.parse(uri, ['igneous=bad; Domain=example.invalid']),
      isEmpty,
    );
    expect(SessionCookies.update(_user, uri, {}), _user);
    await session.removeIgneous();
    expect(session.user.value.igneous, '');
    expect(session.user.value.cfClearance, 'challenge');
  });

  test('late response cannot restore credentials after logout', () async {
    respond((o) async {
      await session.logOut();
      return Response(
        requestOptions: o,
        headers: Headers.fromMap({
          'set-cookie': ['igneous=old'],
        }),
      );
    });
    await expectLater(
      dio.get<void>('https://exhentai.org'),
      throwsA(isA<DioException>()),
    );
    expect(session.isLogin, isFalse);
    expect(session.user.value.igneous, isNull);
  });

  test(
    'invalid and superseded login leave the current account intact',
    () async {
      final generation = session.generation;
      expect(await session.replaceSession(const User(), generation), isFalse);
      expect(session.user.value, _user);
      const next = User(
        memberId: '123',
        passHash: 'abcdef0123456789abcdef0123456789',
      );
      expect(await session.replaceSession(next, generation), isTrue);
      expect(await session.replaceSession(_user, generation), isFalse);
      expect(session.user.value, next);
    },
  );

  test(
    'Web login binds the UA and EH cookies to the verified origin and account',
    () {
      final login = {
        'ipb_member_id': '42',
        'ipb_pass_hash': _user.passHash!,
        'igneous': 'ignore',
        'cf_clearance': 'forum',
      };
      final site = {'cf_clearance': 'site'};
      final origin = Uri.parse('https://forums.e-hentai.org/index.php');
      final user = SessionCookies.webLogin(origin, login, site, 'WebUA');
      expect(user?.userAgent, 'WebUA');
      expect(user?.cfClearance, 'site');
      expect(user?.igneous, isNull);
      expect(
        SessionCookies.webLogin(origin, login, {'ipb_member_id': '77'}, null),
        isNull,
      );
      for (final invalid in [
        'https://exhentai.org/index.php',
        'https://example.invalid/index.php',
        'http://forums.e-hentai.org/index.php',
        'https://forums.e-hentai.org/index.php?act=Login',
      ]) {
        expect(
          SessionCookies.webLogin(Uri.parse(invalid), login, site, 'WebUA'),
          isNull,
        );
      }
    },
  );

  test('folded response headers handle expiry dates and malformed fields', () {
    final uri = Uri.parse('https://forums.e-hentai.org/index.php');
    final values = SessionCookies.parse(uri, [
      'bad header',
      'ipb_member_id=42; Domain=.e-hentai.org; Expires=Wed, 21 Oct 2099 07:28:00 GMT, ipb_pass_hash=' +
          _user.passHash!,
    ]);
    expect(values, {'ipb_member_id': '42', 'ipb_pass_hash': _user.passHash});
  });

  test(
    'candidate verification needs a fresh matching private page and cannot mutate the active session',
    () async {
      final previous = globalDioConfig;
      addTearDown(() => globalDioConfig = previous);
      const candidate = User(
        memberId: '73',
        passHash: 'fedcba9876543210fedcba9876543210',
      );
      String page = '<script>var apiuid = 73 ;</script>';
      String setCookie = 'sk=verified';
      final requests = <RequestOptions>[];
      globalDioConfig = DioHttpConfig(
        interceptors: [
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests.add(options);
              handler.resolve(
                Response<String>(
                  requestOptions: options,
                  statusCode: 200,
                  data: page,
                  headers: Headers.fromMap({
                    'set-cookie': [setCookie],
                  }),
                ),
                true,
              );
            },
          ),
        ],
      );
      final verified = await verifyLogin(candidate);
      expect(verified?.sk, 'verified');
      expect(verified?.igneous, isNull);
      expect(verified?.cfClearance, isNull);
      expect(requests.single.uri.toString(), 'https://e-hentai.org/mytags');
      expect(
        requests.single.headers['cookie'],
        'nw=1; ipb_member_id=73; ipb_pass_hash=' + candidate.passHash!,
      );
      expect(requests.single.followRedirects, isFalse);
      setCookie = 'ipb_member_id=44';
      expect(await verifyLogin(candidate), isNull);
      setCookie = 'sk=ignored';
      for (final content in [
        '<script>var apiuid=42;</script>',
        'var apiuid=73;',
        'challenge',
      ]) {
        page = content;
        expect(await verifyLogin(candidate), isNull);
      }
      expect(session.user.value, _user);
    },
  );

  test('no mixed clipboard fields from other cookies or old accounts', () {
    final fromHeader = LoginController.parseLoginClipboard(
      'ipb_member_id=42; ipb_pass_hash=' + _user.passHash! + '; nw=1; sp=2',
    );
    expect(fromHeader.memberId, '42');
    expect(fromHeader.passHash, _user.passHash);
    expect(
      LoginController.parseLoginClipboard('ipb_member_id=99').passHash,
      isNull,
    );
    expect(LoginController.parseLoginClipboard('{"foo":3}').memberId, isNull);
    expect(
      LoginController.parseLoginClipboard(
        '[{"name":"ipb_member_id","value":"88"}]',
      ).memberId,
      '88',
    );
  });

  test('cached headers cannot revive expired EX credentials', () async {
    await session.removeIgneous();
    respond(
      (o) => Response(
        requestOptions: o,
        extra: {CacheResponse.fromNetwork: false},
        headers: Headers.fromMap({
          'set-cookie': ['igneous=stale'],
        }),
      ),
    );
    await dio.get<void>('https://exhentai.org');
    expect(session.user.value.igneous, '');
  });

  test(
    'logout during throttling cancels a queued credentialed request',
    () async {
      final sessionInterceptor = dio.interceptors
          .whereType<EhCookieInterceptor>()
          .single;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            await session.logOut();
            handler.next(options);
          },
        ),
      );
      dio.interceptors.add(
        InterceptorsWrapper(onRequest: sessionInterceptor.beforeDispatch),
      );
      bool sent = false;
      respond((o) {
        sent = true;
        return Response(requestOptions: o);
      });
      await expectLater(
        dio.get<void>('https://e-hentai.org'),
        throwsA(isA<DioException>()),
      );
      expect(sent, isFalse);
    },
  );

  test('custom DNS negotiates TLS before writing an HTTPS request', () async {
    final listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(listener.close);
    final firstRecord = listener.first.then((socket) async {
      try {
        return (await socket.first).first;
      } finally {
        socket.destroy();
      }
    });
    final adapter = HttpProxyAdapter(
      proxy: 'DIRECT',
      resolve: (_) => '127.0.0.1',
    );
    final client = adapter.createHttpClient!();
    addTearDown(() => client.close(force: true));
    final uri = Uri.https('example.invalid:' + listener.port.toString(), '/');
    final request = client.getUrl(uri).then((r) => r.close());
    final failed = expectLater(request, throwsA(anything));
    expect(await firstRecord.timeout(const Duration(seconds: 4)), 0x16);
    await failed;
  });

  testWidgets('Web login accepts a user or cancellation from the named route', (
    tester,
  ) async {
    final web = AppPages.routes.firstWhere((p) => p.name == EHRoutes.webLogin);
    await tester.pumpWidget(
      GetCupertinoApp(
        initialRoute: '/',
        getPages: [
          GetPage(name: '/', page: () => const SizedBox()),
          web.copy(page: () => const Text('Web login')),
        ],
      ),
    );
    await tester.pumpAndSettle();
    for (final result in [_user, null]) {
      final pending = LoginController.openWebLogin();
      await tester.pumpAndSettle();
      expect(find.text('Web login'), findsOneWidget);
      Get.back<User>(result: result);
      await tester.pumpAndSettle();
      expect(await pending, result);
    }
  });

  test('login diagnostics expose only response categories', () async {
    final options = RequestOptions(path: '/?secret=hidden');
    final rejected = Response(
      requestOptions: options,
      statusCode: 403,
      data: 'hidden',
    );
    final error = DioException(
      requestOptions: options,
      response: rejected,
      message: 'hidden',
    );
    expect(loginErrorCode(error), 'http403');
    rejected.headers.set('cf-mitigated', 'challenge');
    expect(loginErrorCode(error), 'challenge');
    expect(loginErrorCode(Exception('hidden')), 'unexpected');
    final previous = globalDioConfig;
    addTearDown(() => globalDioConfig = previous);
    globalDioConfig = DioHttpConfig(
      interceptors: [
        InterceptorsWrapper(
          onRequest: (o, h) {
            expect(o.headers['cookie'], isNull);
            expect(o.followRedirects, isFalse);
            h.resolve(
              Response(
                requestOptions: o,
                statusCode: 200,
                headers: rejected.headers,
              ),
              true,
            );
          },
        ),
      ],
    );
    await expectLater(
      userLogin('synthetic', 'synthetic'),
      throwsA(LoginFailure.challenge),
    );
    expect(session.user.value, _user);
  });

  test('credential lines are redacted and schema matches the model', () {
    for (final field in [
      'Cookie:',
      'Set-Cookie:',
      '"passHash":',
      'PassWord=',
      'cf_clearance=',
      'cfDuid=',
      'igneous=',
    ]) {
      expect(redactCredentials(field + 'secret'), isNot(contains('secret')));
    }
    expect(redactCredentials('GET /mytags'), 'GET /mytags');
    final schema =
        jsonDecode(File('jsons/user.json').readAsStringSync()) as Map;
    for (final key in ['cfClearance', 'cfDuid', 'userAgent']) {
      expect(schema, contains(key + '?'));
    }
    expect(User.fromJson(_user.toJson()), _user);
  });
}
