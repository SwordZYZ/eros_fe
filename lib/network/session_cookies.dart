import 'dart:io';

import 'package:eros_fe/extension.dart';
import 'package:eros_fe/models/index.dart';

/// Only these origins participate in the shared EH login.
class SessionCookies {
  static const eh = 'e-hentai.org';
  static const ex = 'exhentai.org';
  static const forum = 'forums.e-hentai.org';

  static bool trusted(Uri uri) =>
      uri.scheme == 'https' &&
      uri.port == 443 &&
      uri.userInfo.isEmpty &&
      const {eh, ex, forum}.contains(uri.host);

  static bool loginOrigin(Uri? uri) =>
      uri != null && trusted(uri) && (uri.host == forum || uri.host == eh);

  static bool loginComplete(Uri uri) =>
      loginOrigin(uri) &&
      uri.queryParameters.isEmpty &&
      (uri.path == '/index.php' || (uri.host == forum && uri.path == '/'));

  /// Cookies are queried separately for the login page and EH. Never infer
  /// EX access, or attach cookies from an unrelated account to this login.
  static User? webLogin(
    Uri uri,
    Map<String, String> login,
    Map<String, String> site,
    String? userAgent,
  ) {
    if (!loginComplete(uri)) return null;
    final id = login['ipb_member_id'];
    if (id == null || id.isEmpty) return null;
    final user = User(
      username: id[0] + '****',
      memberId: id,
      passHash: login['ipb_pass_hash'],
      cfClearance: site['cf_clearance'],
      cfDuid: site['cf_duid'],
      sk: site['sk'],
      hathPerks: site['hath_perks'],
      userAgent: userAgent,
    );
    return valid(user) && matches(user, site) ? user : null;
  }

  static bool valid(User user) =>
      RegExp(r'^[1-9]\d*$').hasMatch(user.memberId ?? '') &&
      RegExp(r'^[a-fA-F0-9]{32}$').hasMatch(user.passHash ?? '');

  static bool usable(String? value) =>
      value != null &&
      value.isNotEmpty &&
      value != 'mystery' &&
      !RegExp(r'[\x00-\x20\x7f;,"\\]').hasMatch(value);

  static Map<String, String> forUri(Uri uri, User user) {
    if (!trusted(uri)) return {};
    final result = {'nw': '1'};
    if (!valid(user)) return result;
    final values = {
      'ipb_member_id': user.memberId,
      'ipb_pass_hash': user.passHash,
      if (uri.host == ex) 'igneous': user.igneous,
      if (uri.host != forum) ...{
        'hath_perks': user.hathPerks,
        'sk': user.sk,
        'star': user.star,
        'yay': user.yay,
        'iq': user.iq,
      },
      if (uri.host == eh) ...{
        'cf_clearance': user.cfClearance,
        'cf_duid': user.cfDuid,
      },
    };
    for (final entry in values.entries) {
      if (usable(entry.value)) result[entry.key] = entry.value!;
    }
    return result;
  }

  // Some native transports fold multiple Set-Cookie headers. An Expires
  // date also contains a comma, but the following text is not a cookie pair.
  static Map<String, String> parse(Uri uri, List<String>? headers) {
    final result = <String, String>{};
    if (!trusted(uri) || headers == null) return result;
    for (final header in headers) {
      for (final part in header.split(RegExp(r',(?=\s*[\w.-]+=)'))) {
        try {
          final raw = part.trim();
          final empty = RegExp(r'^[\w.-]+=\s*(?:;|$)').hasMatch(raw);
          final c = Cookie.fromSetCookieValue(
            empty ? raw.replaceFirst('=', '=deleted') : raw,
          );
          final domain = c.domain?.toLowerCase().replaceFirst(
            RegExp(r'^\.'),
            '',
          );
          if (domain != null &&
              domain != uri.host &&
              !(domain == eh && uri.host == forum))
            continue;
          if (c.path != null && c.path != '/') continue;
          final expired = c.maxAge != null
              ? c.maxAge! <= 0
              : c.expires?.isBefore(DateTime.now()) ?? false;
          if (empty || expired || c.value.isEmpty || c.value == 'mystery') {
            result[c.name] = '';
          } else if (usable(c.value)) {
            result[c.name] = c.value;
          }
        } on HttpException {
          continue;
        } on FormatException {
          // A malformed header must not discard the other cookies.
        }
      }
    }
    return result;
  }

  static bool matches(User user, Map<String, String> values) =>
      (values['ipb_member_id'] ?? user.memberId) == user.memberId &&
      (values['ipb_pass_hash'] ?? user.passHash) == user.passHash;

  /// Only explicit login can establish an identity. Absent means unchanged,
  /// whereas an explicit deletion must overwrite the previous value.
  static User update(User user, Uri uri, Map<String, String> values) {
    if (!valid(user) ||
        !trusted(uri) ||
        uri.host == forum ||
        !matches(user, values)) {
      return user;
    }
    return user.copyWith(
      igneous: uri.host == ex ? values['igneous']?.oN : null,
      cfClearance: uri.host == eh ? values['cf_clearance']?.oN : null,
      cfDuid: uri.host == eh ? values['cf_duid']?.oN : null,
      hathPerks: values['hath_perks']?.oN,
      sk: values['sk']?.oN,
      star: values['star']?.oN,
      yay: values['yay']?.oN,
      iq: values['iq']?.oN,
    );
  }
}
