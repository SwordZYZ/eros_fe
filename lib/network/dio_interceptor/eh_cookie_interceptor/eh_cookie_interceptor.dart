import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/network/session_cookies.dart';
import 'package:get/get.dart' hide Response;

class EhCookieInterceptor extends Interceptor {
  EhCookieInterceptor(this.dio, {this.candidate, this.preferences = false});

  final Dio dio;
  final User? candidate;
  final bool preferences;
  static const _generation = 'ehSessionGeneration';
  static const _origin = 'ehSessionOrigin';
  static const _follow = 'ehFollowRedirects';
  static const passwordLogin = 'ehPasswordLogin';

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      final uri = options.uri;
      options.headers.remove(HttpHeaders.cookieHeader);
      if (!SessionCookies.trusted(uri)) return handler.next(options);
      options.headers.remove(HttpHeaders.hostHeader);
      options.extra[_origin] = uri.origin;
      final login = options.extra[passwordLogin] == true;
      final controller = Get.find<UserController>();
      final generation = options.extra.putIfAbsent(
        _generation,
        () => controller.generation,
      );
      final user = candidate ?? controller.user.value;
      final cookies = SessionCookies.forUri(uri, user);
      if (preferences &&
          !login &&
          candidate == null &&
          uri.host != SessionCookies.forum) {
        final sp = await controller.readProfileCookie(uri);
        if (SessionCookies.usable(sp)) cookies['sp'] = sp!;
      }
      if (generation != controller.generation) {
        return handler.reject(
          DioException.requestCancelled(
            requestOptions: options,
            reason: 'Session changed',
          ),
        );
      }
      if (!login) {
        if (SessionCookies.valid(user) &&
            user.userAgent?.isNotEmpty == true &&
            !user.userAgent!.contains(RegExp(r'[\r\n]'))) {
          options.headers[HttpHeaders.userAgentHeader] = user.userAgent!;
        }
        options.headers[HttpHeaders.cookieHeader] = cookies.entries
            .map((e) => e.key + '=' + e.value)
            .join('; ');
      }
      // Never let a platform adapter forward credentials to a redirect target.
      if (options.followRedirects &&
          options.maxRedirects > 0 &&
          (options.method == 'GET' || options.method == 'HEAD')) {
        options.extra[_follow] = true;
        final validate = options.validateStatus;
        options.validateStatus = (s) => _redirect(s) || validate(s);
      }
      options.followRedirects = false;
      handler.next(options);
    } catch (e, stack) {
      handler.reject(
        DioException(requestOptions: options, error: e, stackTrace: stack),
      );
    }
  }

  bool _stale(RequestOptions options) {
    final origin = options.extra[_origin];
    return origin != null &&
        (!SessionCookies.trusted(options.uri) ||
            options.uri.origin != origin ||
            options.extra[_generation] !=
                Get.find<UserController>().generation);
  }

  void beforeDispatch(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) {
    if (_stale(options)) {
      return handler.reject(
        DioException.requestCancelled(
          requestOptions: options,
          reason: 'Session or origin changed',
        ),
      );
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (_stale(err.requestOptions)) {
      // Do not let the cache resolve a failed request from a previous account.
      return handler.reject(
        DioException.requestCancelled(
          requestOptions: err.requestOptions,
          reason: 'Session changed',
        ),
      );
    }
    handler.next(err);
  }

  static bool _redirect(int? status) =>
      const {301, 302, 303, 307, 308}.contains(status);

  @override
  Future<void> onResponse(
    Response response,
    ResponseInterceptorHandler handler,
  ) async {
    final options = response.requestOptions;
    final uri = options.uri;
    try {
      if (!SessionCookies.trusted(uri)) return handler.next(response);
      final controller = Get.find<UserController>();
      final generation = options.extra[_generation];
      if (generation != controller.generation ||
          response.realUri.origin != uri.origin) {
        return handler.reject(
          DioException.requestCancelled(
            requestOptions: options,
            reason: 'Session or origin changed',
          ),
        );
      }
      if (options.extra[passwordLogin] == true || candidate != null) {
        return handler.next(response);
      }
      final headers = response.headers[HttpHeaders.setCookieHeader];
      response.headers.removeAll(HttpHeaders.setCookieHeader);
      if (headers != null &&
          response.redirects.isEmpty &&
          response.extra[CacheResponse.fromNetwork] != false) {
        final values = SessionCookies.parse(uri, headers);
        final user = controller.user.value;
        final next = SessionCookies.update(user, uri, values);
        if (user != next) controller.user(next);
        if (preferences &&
            SessionCookies.matches(user, values) &&
            values.containsKey('sp') &&
            uri.host != SessionCookies.forum) {
          await controller.writeProfileCookie(
            uri,
            values['sp']!,
            generation as int,
          );
        }
      }
      if (options.extra[_follow] == true && _redirect(response.statusCode)) {
        final target = uri.resolve(
          response.headers.value(HttpHeaders.locationHeader)!,
        );
        if (options.maxRedirects <= 0 ||
            target.scheme != 'https' ||
            target.userInfo.isNotEmpty) {
          throw StateError('Invalid session redirect');
        }
        final headers = Map<String, dynamic>.of(options.headers)
          ..removeWhere(
            (key, _) => const {
              'cookie',
              'host',
              'authorization',
              'user-agent',
              'referer',
            }.contains(key.toLowerCase()),
          );
        final redirected = options.copyWith(
          path: target.toString(),
          baseUrl: '',
          queryParameters: {},
          headers: headers,
          maxRedirects: options.maxRedirects - 1,
          followRedirects: true,
          extra: {...options.extra}
            ..remove(_follow)
            ..remove(_origin),
        );
        if (response.data is ResponseBody) {
          await (response.data as ResponseBody).stream.listen(null).cancel();
        }
        return handler.resolve(await dio.fetch<dynamic>(redirected));
      }
      handler.next(response);
    } catch (e, stack) {
      handler.reject(
        DioException(requestOptions: options, error: e, stackTrace: stack),
      );
    }
  }
}
