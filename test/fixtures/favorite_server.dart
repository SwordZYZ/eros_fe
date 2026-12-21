import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:eros_fe/network/app_dio/http_config.dart';

import 'favorite_form.dart';

enum FavoriteWrite { accept, reject, disconnect, httpError }

class FavoriteServer {
  FavoriteServer._(this._server) {
    _server.listen(_handle);
  }

  static Future<FavoriteServer> start() async =>
      FavoriteServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  String get origin => 'http://127.0.0.1:${_server.port}';

  DioHttpConfig get config => DioHttpConfig(
    baseUrl: origin,
    interceptors: [
      InterceptorsWrapper(
        onRequest: (request, handler) {
          if (request.uri.origin != origin) {
            return handler.reject(
              DioException.requestCancelled(
                requestOptions: request,
                reason: 'Loopback fixtures only',
              ),
            );
          }
          handler.next(request);
        },
      ),
    ],
  );

  String? listGid;
  bool failCounts = false;
  String? category;
  String note = '';
  FavoriteWrite response = FavoriteWrite.accept;
  int reads = 0;
  int staleDetails = 0;
  bool unknownIcon = false;
  String? detailBody;
  String? popupCategory;
  int? submitStatus;
  String? submitLocation;
  String? submitBody;
  Future<void> Function(String)? beforeWriteResponse;
  Future<void> Function()? beforePopup;
  Future<void> Function()? beforeDetail;
  final forms = <Map<String, List<String>>>[];
  String formLocation = '/mytags';
  final contentTypes = <String?>[];
  int details = 0;
  final writes = <Map<String, String>>[];
  bool disconnectAfterSave = false;
  bool showLoginPage = false;
  String? cover;
  List<Map<String, Object?>>? galleryMetadata;

  Future<void> close() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final reply = request.response;
    if (request.uri.path == '/api.php' && galleryMetadata != null) {
      final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
      if (request.method == 'POST' && body['method'] == 'gdata') {
        reply.headers.contentType = ContentType.text;
        reply.write(jsonEncode({'gmetadata': galleryMetadata}));
        await reply.close();
        return;
      }
    }
    if (request.method == 'POST' && request.uri.path != '/gallerypopups.php') {
      contentTypes.add(request.headers.contentType?.mimeType);
      final body = await utf8.decoder.bind(request).join();
      forms.add(Uri.parse('?$body').queryParametersAll);
      reply.statusCode =
          request.uri.path == '/mytags' || request.uri.path.startsWith('/g/')
          ? 302
          : 403;
      reply.headers.set('location', formLocation);
      await reply.close();
      return;
    }
    if (request.uri.path == '/favorites.php') {
      if (failCounts) {
        reply.statusCode = 503;
        await reply.close();
        return;
      }
      reply.headers.contentType = ContentType.html;
      reply.write('<div class="ido"><div class="nosel">');
      for (var i = 0; i < 10; i++) {
        final count = (i == 2 ? 9 : 0) + (category == '$i' ? 1 : 0);
        reply.write('<div><div>$count</div><div></div><div>Category $i</div></div>');
      }
      reply.write('</div></div>');
      final gid = listGid;
      if (gid != null && category != null) {
        reply.write('''
<table><tbody><tr>
  <td class="gl1c glcat"><div>Manga</div></td>
  <td class="gl2c"> <div><div><img style="height:120px;width:80px"></div></div><div><div id="posted_$gid" title="Category $category">2026-11-20 00:00</div><div class="ir" style="0px 0px"><div></div><div><div></div><div>4 pages</div></div></div></div><div><div></div><div class="ir"></div></div></td>
  <td class="gl3c glname">
    <a href="https://fixture.invalid/g/$gid/favoritefixture/"><div class="glink">Test gallery</div></a>
  </td>
<td class="gl4c glhide"><div>Test</div><div>99 pages</div></td>
</tr></tbody></table>
''');
      }
      await reply.close();
      return;
    }
    final coverUrl = cover;
    if (request.uri.path.startsWith('/g/')) {
      details++;
      if (showLoginPage) {
        reply.write('<form id="login"></form>');
        await reply.close();
        return;
      }
      final id = details <= staleDetails ? null : int.tryParse(category ?? '');
      await beforeDetail?.call();
      final favorite = unknownIcon
          ? '<span id="fav"><div style="background-position:0px -7px;"></div></span><a id="favoritelink">Add to Favorites</a>'
          : id == null
          ? '<span id="fav"></span><a id="favoritelink">Add to Favorites</a>'
          : '<span id="fav"><div style="background-position:0px -${2 + 19 * id}px;"></div></span>'
                '<a id="favoritelink">Category $id</a>';
      reply.headers.contentType = ContentType.html;
      reply.write(
        detailBody ??
            '''
        <h1 id="gn">Favorite test gallery</h1>
        <div id="gd1"><div style="background-image: url($coverUrl)"></div></div>
        <div id="gdc"><div>misc</div></div>
        $favorite
      ''',
      );
      await reply.close();
      return;
    }
    if (request.uri.path != '/gallerypopups.php' ||
        request.uri.queryParameters['act'] != 'addfav') {
      reply.statusCode = HttpStatus.notFound;
      await reply.close();
      return;
    }
    reply.headers.contentType = ContentType.html;
    reply.headers.set(HttpHeaders.cacheControlHeader, 'max-age=3600');
    if (request.method == 'POST') {
      final body = await utf8.decoder.bind(request).join();
      final form = Uri.splitQueryString(body);
      writes.add(form);
      await beforeWriteResponse?.call(request.uri.queryParameters['gid']!);
      if (submitStatus != null) {
        reply.statusCode = submitStatus!;
        if (submitLocation != null)
          reply.headers.set('location', submitLocation!);
        reply.write(submitBody ?? '');
        await reply.close();
        return;
      }
      if (response == FavoriteWrite.disconnect) {
        (await reply.detachSocket(writeHeaders: false)).destroy();
        return;
      }
      if (response == FavoriteWrite.httpError) {
        reply.statusCode = HttpStatus.forbidden;
      } else if (response == FavoriteWrite.accept &&
          request.headers.contentType?.mimeType ==
              'application/x-www-form-urlencoded' &&
          form['update'] == '1' &&
          form['apply']?.isNotEmpty == true) {
        category = form['favcat'] == 'favdel' ? null : form['favcat'];
        note = form['favnote'] ?? '';
        if (disconnectAfterSave) {
          (await reply.detachSocket(writeHeaders: false)).destroy();
          return;
        }
      } else {
        reply.write('Favorites update refused');
      }
    } else {
      reads++;
      await beforePopup?.call();
      reply.write(
        showLoginPage
            ? '<form>Log in</form>'
            : favoriteForm(
                category: popupCategory ?? category,
                note: const HtmlEscape().convert(note),
              ),
      );
    }
    await reply.close();
  }
}
