import 'package:dio/dio.dart';

/// Only verified text-only endpoints use this; file uploads stay multipart.
Options textFormOptions(Options base) =>
    base.copyWith(contentType: Headers.formUrlEncodedContentType);

bool isLoginResponse(Response<dynamic> response) {
  final location = response.headers.value('location') ?? '';
  final uri = Uri.tryParse(location);
  final body = response.data;
  return response.statusCode == 401 ||
      uri?.host == 'forums.e-hentai.org' ||
      location.contains('bounce_login.php') ||
      (body is String &&
          (body.trim() == 'Failed login redirect setup' ||
              RegExp(
                r'''<form\b[^>]*(?:id|name)\s*=\s*["']?login|<input\b[^>]*type\s*=\s*["']?password''',
                caseSensitive: false,
              ).hasMatch(body)));
}

bool isFormSuccess(Response<dynamic> response, Set<int> accepted) {
  if (!accepted.contains(response.statusCode) || isLoginResponse(response)) {
    return false;
  }
  if (response.statusCode == 200) return true;
  final location = response.headers.value('location');
  if (location == null || location.isEmpty) return false;
  final source = response.requestOptions.uri;
  final target = Uri.tryParse(location);
  if (target == null) return false;
  final resolved = source.resolveUri(target);
  return resolved.scheme == source.scheme &&
      resolved.host == source.host &&
      resolved.port == source.port &&
      resolved.userInfo.isEmpty;
}
