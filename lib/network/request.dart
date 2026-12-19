import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:eros_fe/common/controller/advance_search_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/parser/eh_parser.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/dio_interceptor/eh_cookie_interceptor/eh_cookie_interceptor.dart';
import 'package:eros_fe/network/session_cookies.dart';
import 'package:eros_fe/pages/gallery/controller/archiver_controller.dart';
import 'package:eros_fe/pages/gallery/controller/torrent_controller.dart';
import 'package:eros_fe/pages/tab/fetch_list.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart' hide FormData, Response, MultipartFile;
import 'package:html/parser.dart' show parse;
import 'package:http_parser/http_parser.dart' as http_parser;

import 'api.dart';
import 'app_dio/pdio.dart';
import 'favorite_mutation.dart';
import 'text_form.dart';

Options getCacheOptions({
  bool refresh = false,
  bool forceCache = true,
  bool allowStaleOnError = true,
}) => Api.cacheOption
    .copyWith(
      policy: forceCache
          ? (refresh ? CachePolicy.refreshForceCache : CachePolicy.forceCache)
          : (refresh ? CachePolicy.refresh : CachePolicy.request),
      hitCacheOnErrorExcept: allowStaleOnError
          ? null
          : const Nullable<List<int>>(null),
    )
    .toOptions();

Future<GalleryList?> getGallery({
  PageType? pageType,
  String? gid,
  String? jump,
  String? seek,
  String? search,
  int? page,
  int? cats,
  bool refresh = false,
  CancelToken? cancelToken,
  GalleryListType? galleryListType,
  String? toplist,
  String? favcat,
  ValueChanged<List<Favcat>>? favCatList,
  AdvanceSearch? advanceSearch,
  bool globalSearch = false,
}) async {
  final AdvanceSearchController searchController = Get.find();
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);

  logger.t('globalSearch $globalSearch');

  late final String _url;
  switch (galleryListType) {
    case GalleryListType.watched:
      _url = '/watched';
      break;
    case GalleryListType.toplist:
      _url = '${EHConst.EH_BASE_URL}/toplist.php';
      break;
    case GalleryListType.favorite:
      _url = '/favorites.php';
      break;
    case GalleryListType.popular:
      _url = '/popular';
      break;
    default:
      _url = '/';
  }

  final isTopList = galleryListType == GalleryListType.toplist;
  final isFav = galleryListType == GalleryListType.favorite;
  final isPopular = galleryListType == GalleryListType.popular;

  final gidOrTimeParams = <String, dynamic>{
    if (!isPopular) 'jump': jump,
    if (!isPopular) 'seek': seek,
    if (!isPopular && pageType != null && gid != null) pageType.value: gid,
  };

  final pageParams = <String, dynamic>{
    if (!isTopList && !isPopular) 'page': page ?? 0,
    if (isTopList) 'p': page ?? 0,
    if (!isTopList && !isPopular && gid != null) 'from': gid,
  };

  final Map<String, dynamic> _params = <String, dynamic>{
    if (!isTopList && !isPopular && !isFav) 'f_cats': cats,
    if (!isTopList && !isPopular && search != null) 'f_search': search,
    if (isTopList && toplist != null && toplist.isNotEmpty) 'tl': toplist,
    if (isFav && favcat != null && favcat != 'a' && favcat.isNotEmpty)
      'favcat': favcat,
  };

  if (page != null && page > -1) {
    logger.d('page $page');
    _params.addAll(pageParams);
  } else {
    _params.addAll(gidOrTimeParams);
  }

  logger.t('advanceSearch ${advanceSearch?.param}  refresh $refresh');

  /// 高级搜索处理
  if (advanceSearch != null) {
    if ((globalSearch || advanceSearch.param.isNotEmpty) && !isPopular) {
      _params['advsearch'] = 1;
      _params.addAll(advanceSearch.param);
    }
  } else if (globalSearch && searchController.enableAdvance) {
    _params['advsearch'] = 1;
    _params.addAll(searchController.advanceSearchMap);
  }

  if (search != null && isFav) {
    _params.addAll(searchController.favSearchMap);
  }

  logger.t('url:$_url $_params');

  // Bound the complete operation, including interceptors and native clients.
  // A timeout cancels the transport without invalidating the caller's result
  // token, so the current search or refresh can show its failure.
  final requestToken = CancelToken();
  void cancelTransport(Object? reason) {
    if (!requestToken.isCancelled) {
      requestToken.cancel(reason);
    }
  }

  if (cancelToken != null) {
    if (cancelToken.isCancelled) return const GalleryList();
    unawaited(cancelToken.whenCancel.then(cancelTransport));
  }

  Future<GalleryList> request() async {
    DioHttpResponse httpResponse = await dioHttpClient.get(
      _url,
      queryParameters: _params,
      httpTransformer: isFav
          ? FavoriteListHttpTransformer()
          : GalleryListHttpTransformer(),
      options: getCacheOptions(refresh: refresh, allowStaleOnError: !refresh),
      cancelToken: requestToken,
    );

    if (httpResponse.error is ListDisplayModeException) {
      logger.d('ListDisplayModeException');
      logger.d(' inline_set dml');
      _params['inline_set'] = 'dm_l';

      httpResponse = await dioHttpClient.get(
        _url,
        queryParameters: _params,
        httpTransformer: isFav
            ? FavoriteListHttpTransformer()
            : GalleryListHttpTransformer(),
        options: getCacheOptions(refresh: true, allowStaleOnError: !refresh),
        cancelToken: requestToken,
      );
    }

    if (httpResponse.error is FavOrderException) {
      final _order = (httpResponse.error as FavOrderException).order;
      _params['inline_set'] = _order;
      logger.e('FavOrderException, need change order inline_set=$_order');
      _params.removeWhere((key, value) => key == 'page');

      logger.d('ff $_url $_params');
      httpResponse = await dioHttpClient.get(
        _url,
        queryParameters: _params,
        httpTransformer: isFav
            ? FavoriteListHttpTransformer()
            : GalleryListHttpTransformer(),
        options: getCacheOptions(refresh: refresh, allowStaleOnError: !refresh)
          ..followRedirects = true
          ..validateStatus = (status) => (status ?? 0) < 500,
        cancelToken: requestToken,
      );
    }

    if (httpResponse.ok && httpResponse.data is GalleryList) {
      return httpResponse.data as GalleryList;
    } else {
      logger.d('${httpResponse.error.runtimeType}');
      if (httpResponse.error is CancelException) {
        return const GalleryList();
      }
      throw httpResponse.error ?? EhError(error: 'getGallery error');
    }
  }

  return request().timeout(
    Duration(milliseconds: globalDioConfig.receiveTimeout),
    onTimeout: () {
      cancelTransport('Gallery request timed out');
      throw NetworkException(message: 'Gallery request timed out');
    },
  );
}

Future<void> setProfileCookie(String value) {
  final controller = Get.find<UserController>();
  return controller.writeProfileCookie(Uri.parse(Api.getBaseUrl()), value, controller.generation);
}

Future<String?> getProfileCookie() =>
    Get.find<UserController>().readProfileCookie(Uri.parse(Api.getBaseUrl()));

Future<GalleryProvider?> getGalleryDetail({
  required String url,
  bool refresh = false,
  CancelToken? cancelToken,
}) async {
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);
  DioHttpResponse httpResponse = await dioHttpClient.get(
    url,
    httpTransformer: GalleryHttpTransformer(),
    options: getCacheOptions(refresh: refresh, allowStaleOnError: !refresh),
    cancelToken: cancelToken,
  );
  logger.t('httpResponse.ok ${httpResponse.ok}');
  if (httpResponse.ok && httpResponse.data is GalleryProvider) {
    return httpResponse.data as GalleryProvider;
  } else {
    // logger.e('${httpResponse.error}');
    if (httpResponse.error?.code == 404) {
      final errMsg = parseErrGallery(httpResponse.error?.data as String? ?? '');
      logger.d('errMsg: $errMsg');
      throw BadRequestException(
          code: httpResponse.error?.code, message: errMsg);
    }
    throw httpResponse.error ?? UnknownException();
  }
}

Future<GalleryImage?> fetchImageInfoByApi(
  String href, {
  String? showKey,
  bool refresh = false,
  String? sourceId,
  CancelToken? cancelToken,
}) async {
  final isMpv = regGalleryMpvPageUrl.hasMatch(href);

  // 如果 showKey 为空 或者换源重载（sourceId不为空） ，直接使用常规请求，解析html
  if (isMpv ||
      showKey == null ||
      showKey.isEmpty ||
      (sourceId?.isNotEmpty ?? false)) {
    logger.d(
        '使用常规请求，解析html: href $href,showKey $showKey, sourceId $sourceId, isMpv $isMpv, refresh $refresh');
    final resultImage = await fetchImageInfoByHtml(
      href,
      refresh: refresh,
      sourceId: sourceId,
      cancelToken: cancelToken,
    );
    logger.t('fetchImageInfoByApi html: resultImage ${resultImage?.toJson()}');
    logger.d('res sourceId ${resultImage?.sourceId}');
    return resultImage;
  }

  logger.t(
      'fetchImageInfoByApi: href $href, refresh $refresh, sourceId $sourceId, showKey $showKey');

  final RegExp regExp =
      RegExp(r'https://e[-x]hentai.org/s/([0-9a-z]+)/(\d+)-(\d+)');
  final RegExpMatch? regResult = regExp.firstMatch(href);
  final int gid = int.parse(regResult?.group(2) ?? '0');
  final String imgkey = regResult?.group(1) ?? '';
  final int page = int.parse(regResult?.group(3) ?? '0');

  final Map<String, Object> reqMap = {
    'method': 'showpage',
    'gid': gid,
    'page': page,
    'imgkey': imgkey,
    'showkey': showKey,
  };

  logger.t('fetchImageInfoByApi: reqMap $reqMap');

  final String reqJsonStr = jsonEncode(reqMap);

  // 请求api
  final response = await postEhApi(reqJsonStr, forceRefresh: refresh);

  logger.t('fetchImageInfoByApi: response $response');

  final jsonMap = jsonDecode(response) as Map<String, dynamic>;

  if (jsonMap['error'] != null && jsonMap['error'] is String) {
    if (jsonMap['error'] == 'Key mismatch') {
      throw EhError(type: EhErrorType.keyMismatch, error: jsonMap['error']);
    }
    throw EhError(type: EhErrorType.parse, error: jsonMap['error']);
  }

  final image = paraShowPageJson(jsonMap);
  logger.t('fetchImageInfoByApi: image ${image.toJson()}');
  logger.d('res sourceId : ${image.sourceId}');
  if (RegExp(EHConst.REG_509_URL).hasMatch(image.imageUrl ?? '')) {
    throw EhError(type: EhErrorType.image509);
  }

  return image;
}

Future<GalleryImage?> fetchImageInfoByHtml(
  String href, {
  bool refresh = false,
  String? sourceId,
  CancelToken? cancelToken,
  String? debugLabel,
}) async {
  final Map<String, dynamic> params = {
    if (sourceId != null && sourceId.trim().isNotEmpty) 'nl': sourceId,
  };

  logger.t('fetchImageInfo: href $href, refresh $refresh, sourceId $sourceId, '
      'debugLabel $debugLabel');

  String mpvSer = '1';
  final isMpv = regGalleryMpvPageUrl.hasMatch(href);
  if (isMpv) {
    mpvSer = regGalleryMpvPageUrl.firstMatch(href)?.group(3) ?? '1';
  }

  logger.t('url $href  isMpv:$isMpv');

  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);
  DioHttpResponse httpResponse = await dioHttpClient.get(
    href,
    queryParameters: params,
    httpTransformer: isMpv
        ? GalleryMpvImageHttpTransformer(mpvSer, sourceId: sourceId)
        : GalleryImageHttpTransformer(),
    options: getCacheOptions(refresh: refresh),
    cancelToken: cancelToken,
  );

  if (httpResponse.ok && httpResponse.data is GalleryImage) {
    logger.t('url $href, fetchImageInfo ok');
    return (httpResponse.data as GalleryImage).copyWith(href: href.oN);
  } else {
    // logger.d('error.runtimeType: ${httpResponse.error.runtimeType}');
    throw httpResponse.error ?? EhError(error: 'fetchImageInfo error');
  }
}

Future<List<GalleryImage>> getGalleryImageList(
  String inUrl, {
  int? page,
  bool refresh = false,
  bool forDownload = false,
  CancelToken? cancelToken,
}) async {
  logger.t('getGalleryImageList: $inUrl, page $page, refresh $refresh');
  final Map<String, dynamic> _params = {
    if (page != null) 'p': page,
  };
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);

  DioHttpResponse httpResponse = await dioHttpClient.get(
    inUrl,
    queryParameters: _params,
    httpTransformer: GalleryImageListHttpTransformer(),
    // A stale preview must not hide a limit response from the download queue.
    options: getCacheOptions(refresh: refresh, allowStaleOnError: !forDownload),
    cancelToken: cancelToken,
  );

  if (httpResponse.ok && httpResponse.data is List<GalleryImage>) {
    return httpResponse.data as List<GalleryImage>;
  }
  final error = httpResponse.error;
  if (forDownload &&
      error != null &&
      (error is Image509Exception || error.code == 429 || error.code == 509)) {
    throw error;
  }
  return [];
}

// Future<ArchiverProvider> getArchiver(
//   String url, {
//   bool refresh = true,
// }) async {
//   DioHttpClient dioHttpClient = DioHttpClient(dioConfig: dioConfig);
//
//   DioHttpResponse httpResponse = await dioHttpClient.get(
//     url,
//     httpTransformer: GalleryArchiverHttpTransformer(),
//     options: getCacheOptions(forceRefresh: refresh),
//   );
//
//   if (httpResponse.ok && httpResponse.data is ArchiverProvider) {
//     return httpResponse.data as ArchiverProvider;
//   } else {
//     return ArchiverProvider();
//   }
// }

Future<String> postArchiverRemoteDownload(
  String url,
  String resolution,
) async {
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);

  final formData = {
    'hathdl_xres': resolution.trim(),
  };

  DioHttpResponse httpResponse = await dioHttpClient.post(
    url,
    data: formData,
    httpTransformer: GalleryArchiverRemoteDownloadResponseTransformer(),
    options: textFormOptions(getCacheOptions(refresh: true)),
  );

  if (httpResponse.ok && httpResponse.data is String) {
    return httpResponse.data as String;
  } else {
    return '';
  }
}

Future<String> postArchiverLocalDownload(
  String url, {
  String? dltype,
  String? dlcheck,
}) async {
  final formData = {
    if (dltype != null) 'dltype': dltype.trim(),
    if (dlcheck != null) 'dlcheck': dlcheck.trim(),
  };
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);

  DioHttpResponse httpResponse = await dioHttpClient.post(
    url,
    data: formData,
    httpTransformer: GalleryArchiverLocalDownloadResponseTransformer(),
    options: textFormOptions(getCacheOptions(refresh: true)),
  );

  if (httpResponse.ok && httpResponse.data is String) {
    return httpResponse.data as String;
  } else {
    return '';
  }
}

Future<EhSettings?> getEhSettings(
    {bool refresh = false, String? selectProfile}) async {
  logger.t('getEhSettings ${ehDioConfig.baseUrl}');
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);
  const String url = '/uconfig.php';

  late DioHttpResponse httpResponse;
  for (int i = 0; i < 3; i++) {
    logger.t('getUconfig sp:$selectProfile idx:$i');
    httpResponse = await dioHttpClient.get(
      url,
      httpTransformer: UconfigHttpTransformer(),
      options: getCacheOptions(refresh: refresh || i > 0),
    );

    if (selectProfile == null) {
      break;
    }

    if (httpResponse.ok && httpResponse.data is EhSettings) {
      if (httpResponse.data.profileSelected == selectProfile) {
        break;
      }
    }
  }

  if (httpResponse.ok && httpResponse.data is EhSettings) {
    return httpResponse.data as EhSettings;
  }
  return null;
}

Future<EhMytags?> getMyTags(
    {bool refresh = false, String? selectTagset}) async {
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);
  final String url = '${Api.getBaseUrl()}/mytags';

  final Map<String, dynamic> _params = {
    if (selectTagset != null) 'tagset': selectTagset,
  };

  late DioHttpResponse httpResponse;
  for (int i = 0; i < 3; i++) {
    httpResponse = await dioHttpClient.get(
      url,
      queryParameters: _params,
      httpTransformer: MyTagsHttpTransformer(),
      options: getCacheOptions(refresh: refresh || i > 0),
    );

    if (selectTagset == null) {
      break;
    }

    if (httpResponse.ok && httpResponse.data is EhMytags) {
      break;
    }
  }

  if (httpResponse.ok && httpResponse.data is EhMytags) {
    return httpResponse.data as EhMytags;
  }
  return null;
}

Future<bool> actionDeleteUserTag({
  List<String> usertags = const [],
}) async {
  final dataMap = {
    'usertag_action': 'mass',
    'modify_usertags[]': usertags,
  };

  return await actionMytags(dataMap: dataMap);
}

Future<bool> actionRenameTagSet({
  required String tagsetname,
  String? tagset,
}) async {
  final dataMap = {
    'tagset_action': 'rename',
    'tagset_name': tagsetname,
  };

  return await actionMytags(
    dataMap: dataMap,
    queryParameters: {
      'tagset': tagset ?? '',
    },
  );
}

Future<bool> actionCreatTagSet({
  required String tagsetname,
}) async {
  final dataMap = {
    'tagset_action': 'create',
    'tagset_name': tagsetname,
  };

  return await actionMytags(dataMap: dataMap);
}

Future<bool> actionDeleteTagSet({
  String? tagset,
}) async {
  final dataMap = {
    'tagset_action': 'delete',
  };

  return await actionMytags(
    dataMap: dataMap,
    queryParameters: {
      'tagset': tagset ?? '',
    },
  );
}

Future<bool> actionNewUserTag({
  required String tagName,
  String? tagColor,
  String? tagWeight,
  bool? tagWatch,
  bool? tagHide,
  String? tagset,
}) async {
  final dataMap = {
    'usertag_action': 'add',
    'tagname_new': tagName,
    'tagcolor_new': tagColor ?? '',
    'tagweight_new': tagWeight ?? '',
    'tagwatch_new': tagWatch ?? false ? 'on' : '',
    'taghide_new': tagHide ?? false ? 'on' : '',
    'usertag_target': '0'
  };

  return await actionMytags(
    dataMap: dataMap,
    queryParameters: {
      'tagset': tagset ?? '',
    },
  );
}

Future<bool> actionMytags({
  required Map<String, Object> dataMap,
  Map<String, dynamic>? queryParameters,
}) async {
  const url = '/mytags';

  final formData = dataMap;

  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);

  DioHttpResponse httpResponse = await dioHttpClient.post(
    url,
    queryParameters: queryParameters,
    data: formData,
    httpTransformer: TagActionTransformer(),
    options: textFormOptions(getCacheOptions(refresh: true))
      ..followRedirects = false
      ..validateStatus = (status) => (status ?? 0) < 500,
  );

  if (httpResponse.ok && httpResponse.data is bool) {
    return httpResponse.data as bool;
  } else {
    return false;
  }
}

Future<EhSettings?> postEhProfile({
  String? profileSet,
  String? action,
  String? name,
  Map<String, dynamic>? paramMap,
  bool refresh = true,
}) async {
  final dataMap = {
    if (action != null) 'profile_action': action,
    if (name != null) 'profile_name': name,
    if (profileSet != null) 'profile_set': profileSet.trim(),
  };

  final formData = paramMap ?? dataMap;
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);
  const String url = '/uconfig.php';

  DioHttpResponse httpResponse = await dioHttpClient.post(
    url,
    data: formData,
    // data: _dataString,
    httpTransformer: UconfigHttpTransformer(),
    options: textFormOptions(getCacheOptions(refresh: refresh)),
  );

  if (httpResponse.ok && httpResponse.data is EhSettings) {
    return httpResponse.data as EhSettings;
  }
  return null;
}

Future<EhSettings?> changeEhProfile(String profileSet,
    {bool refresh = true}) async {
  return await postEhProfile(
    profileSet: profileSet,
    action: '',
    refresh: refresh,
  );
}

Future<EhSettings?> deleteEhProfile(String profileSet,
    {bool refresh = true}) async {
  return await postEhProfile(
    profileSet: profileSet,
    action: 'delete',
    refresh: refresh,
  );
}

Future<EhSettings?> createEhProfile(String name, {bool refresh = true}) async {
  return await postEhProfile(
    action: 'create',
    name: name,
    refresh: refresh,
  );
}

Future<EhSettings?> renameEhProfile(String profileSet, String name,
    {bool refresh = true}) async {
  return await postEhProfile(
    action: 'rename',
    profileSet: profileSet,
    name: name,
    refresh: refresh,
  );
}

Future<EhSettings?> setDefauleEhProfile(String profileSet,
    {bool refresh = true}) async {
  return await postEhProfile(
    profileSet: profileSet,
    action: 'default',
    refresh: refresh,
  );
}

Future<EhSettings?> applyEhProfile(Map<String, dynamic> paramMap) async {
  return await postEhProfile(
    paramMap: paramMap,
  );
}

Future<T?> getEhApi<T>({
  required String data,
  bool refresh = false,
  HttpTransformer? httpTransformer,
}) async {
  const String url = '/api.php';
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);

  DioHttpResponse httpResponse = await dioHttpClient.post(
    url,
    data: data,
    httpTransformer: httpTransformer,
    options: getCacheOptions(refresh: refresh),
  );

  if (httpResponse.ok && httpResponse.data is T) {
    return httpResponse.data as T;
  }
  return null;
}

Future<GalleryImage?> mpvLoadImageDispatch({
  required int gid,
  required String mpvkey,
  required int page,
  required String imgkey,
  String? sourceId,
}) async {
  final Map reqMap = {
    'imgkey': imgkey,
    'method': 'imagedispatch',
    'gid': gid,
    'page': page,
    'mpvkey': mpvkey,
    if (sourceId != null) 'nl': sourceId,
  };
  final String reqJsonStr = jsonEncode(reqMap);

  return await getEhApi<GalleryImage>(
    data: reqJsonStr,
    httpTransformer: ImageDispatchTransformer(),
  );
}

Future<void> ehDownload({
  required String url,
  String? savePath,
  SavePathBuild? savePathBuilder,
  CancelToken? cancelToken,
  bool? errToast,
  bool deleteOnError = true,
  FutureOr<void> Function()? onDownloadComplete,
  ProgressCallback? progressCallback,
}) async {
  assert(savePath != null || savePathBuilder != null);

  late final String downloadUrl;
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);
  if (!url.startsWith(RegExp(r'https?://'))) {
    downloadUrl = '${Api.getBaseUrl()}/$url';
  } else {
    downloadUrl = url;
  }
  logger.t('downloadUrl $downloadUrl');

  late final DioSavePath dioSavePath;
  if (savePath != null) {
    dioSavePath = savePath.toDioSavePath;
  } else if (savePathBuilder != null) {
    dioSavePath = DioSavePath(pathBuilder: savePathBuilder);
  } else {
    throw ArgumentError('savePath and savePathBuild is null');
  }

  try {
    await dioHttpClient.download(
      downloadUrl,
      dioSavePath,
      deleteOnError: deleteOnError,
      onReceiveProgress: progressCallback,
      cancelToken: cancelToken,
      options: getCacheOptions(refresh: false, forceCache: false),
    );
    // 分块传输没有总长度，等下载成功并关闭文件后再通知调用方。
    if (cancelToken?.isCancelled != true) {
      await onDownloadComplete?.call();
    }
  } on CancelException {
    logger.d('cancel');
  }
}

enum LoginFailure implements Exception {
  challenge, invalidResult, invalidCredentials, identityUnconfirmed
}

bool _isChallenge(Response? response) =>
    response?.headers['cf-mitigated']?.contains('challenge') ?? false;

// Login errors can include request data. Only emit known categories and status.
String loginErrorCode(Object error) {
  if (error is LoginFailure) return error.name;
  if (error is DioException) {
    if (_isChallenge(error.response)) return LoginFailure.challenge.name;
    final status = error.response?.statusCode;
    return status == null ? error.type.name : 'http$status';
  }
  if (error is TypeError) return 'type';
  if (error is FormatException) return 'format';
  return 'unexpected';
}

/// Verify against a private, uncached page before replacing the active session.
Future<User?> verifyLogin(User candidate) async {
  if (!SessionCookies.valid(candidate)) return null;
  final client = AppDio(dioConfig: globalDioConfig, loginCandidate: candidate);
  try {
    final response = await client.get<String>(
      'https://e-hentai.org/mytags',
      options: Options(responseType: ResponseType.plain, followRedirects: false),
    );
    if (_isChallenge(response)) throw LoginFailure.challenge;
    if (response.statusCode != 200 || response.redirects.isNotEmpty ||
        parseMyTagsUserId(response.data ?? '') != candidate.memberId) {
      return null;
    }
    final values = SessionCookies.parse(
      response.realUri, response.headers['set-cookie'],
    );
    if (!SessionCookies.matches(candidate, values)) return null;
    return SessionCookies.update(candidate, response.realUri, values);
  } finally {
    client.close();
  }
}

Future<User?> userLogin(String username, String passwd) async {
  const String url = 'https://forums.e-hentai.org/index.php';

  final FormData formData = FormData.fromMap({
    'UserName': username,
    'PassWord': passwd,
    'submit': 'Log me in',
    'temporary_https': 'off',
    'CookieDate': '365',
  });

  // Keep authentication out of the shared cache and generic POST error logs.
  final client = AppDio(dioConfig: globalDioConfig, loginCandidate: kDefUser);
  try {
    final response = await client.post(
      url,
      queryParameters: {'act': 'Login', 'CODE': '01'},
      data: formData,
      options: Options(
        extra: {EhCookieInterceptor.passwordLogin: true},
        headers: {'referer': 'https://forums.e-hentai.org/index.php?act=Login&CODE=00'},
        followRedirects: false,
        validateStatus: (status) => status == 200 || status == 302,
      ),
    );
    if (_isChallenge(response)) throw LoginFailure.challenge;
    final parsed = await UserLoginTransformer().parse(response);
    return parsed.data;
  } finally {
    client.close();
  }
}

Future<User?> getUserInfo(String userId, {bool forceRefresh = true}) async {
  const String url = 'https://forums.e-hentai.org/index.php';

  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);

  DioHttpResponse httpResponse = await dioHttpClient.get(
    url,
    queryParameters: {'showuser': userId},
    httpTransformer: UserInfoPageTransformer(),
    options: getCacheOptions(refresh: forceRefresh)
      ..headers?['referer'] = 'https://forums.e-hentai.org/index.php',
  );

  if (httpResponse.ok && httpResponse.data is User) {
    return httpResponse.data as User;
  } else {
    throw httpResponse.error ?? HttpException('get user info error');
  }
}

Future<bool?> postComment({
  required String gid,
  required String token,
  required String comment,
  String? commentId,
  bool isEdit = false,
  GalleryProvider? inGalleryItem,
}) async {
  if (utf8.encode(comment).length < 10) {
    showToast('Your comment is too short.');
    throw EhError(type: EhErrorType.def, error: 'Your comment is too short.');
  }

  final String url = '/g/$gid/$token';
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);

  final data = {
    isEdit ? 'commenttext_edit' : 'commenttext_new': comment,
    if (isEdit && commentId != null) 'edit_comment': int.parse(commentId),
  };

  DioHttpResponse httpResponse = await dioHttpClient.post(
    url,
    data: data,
    httpTransformer: HttpTransformerBuilder(
      (response) {
        logger.d('statusCode ${response.statusCode}');
        return DioHttpResponse<bool>.success(isFormSuccess(response, const {200, 302, 303}));
      },
    ),
    options: textFormOptions(getCacheOptions(refresh: true))
      ..followRedirects = false
      ..validateStatus = (status) => (status ?? 0) < 500,
  );

  if (httpResponse.ok && httpResponse.data is bool) {
    return httpResponse.data as bool;
  } else {
    throw httpResponse.error ?? HttpException('error');
  }
}

const _galleryFavoritePath = '/gallerypopups.php';

Map<String, dynamic> _galleryFavoriteQuery(String gid, String token) => {
      'gid': gid,
      't': token,
      'act': 'addfav',
    };

typedef FavoriteSession = ({UserController user, int generation, String? member, String site, String? base});

FavoriteSession favoriteSession() {
  final user = Get.find<UserController>();
  return (user: user, generation: user.generation, member: user.user.value.memberId,
    site: Api.getBaseUrl(), base: globalDioConfig.baseUrl);
}

void checkFavoriteSession(FavoriteSession expected) {
  if (expected != favoriteSession()) {
    throw const FavoriteMutationException(FavoriteMutationFailure.accountChanged);
  }
}

final Set<String> _inFlightFavoriteGids = <String>{};

Options _favoriteRequestOptions({bool form = false}) =>
    const CacheOptions(policy: CachePolicy.noCache, store: null).toOptions()
      ..extra!['favoriteRequest'] = true
      ..headers = {'Cache-Control': 'no-cache'}
      ..contentType = form ? Headers.formUrlEncodedContentType : null
      ..responseType = ResponseType.plain
      ..followRedirects = false
      ..validateStatus =
          ((status) => status != null && status >= 200 && status < 600)
      ..sendTimeout = const Duration(seconds: 20)
      ..receiveTimeout = const Duration(seconds: 20);

Future<String> _favoriteRequest(AppDio client, String path, CancelToken cancel,
    {Map<String,dynamic>? query, Map<String,String>? form}) async {
  final phase = form == null ? FavoriteMutationPhase.confirmation : FavoriteMutationPhase.submit;
  try {
    final response = await client.request<String>(path, queryParameters: query,
      data: form, cancelToken: cancel, options: _favoriteRequestOptions(form: form != null)
        ..method = form == null ? 'GET' : 'POST');
    checkFavoriteResponse(response, phase);
    return response.data ?? '';
  } on DioException catch (error) {
    if (error.response != null) checkFavoriteResponse(error.response!, phase);
    throw FavoriteMutationException(FavoriteMutationFailure.unconfirmed, phase: phase);
  }
}

Future<void> galleryAddFavorite(String gid, String token, {
    String favcat = 'favdel', String favnote = '', Duration timeout = const Duration(seconds: 30),
}) async {
  final session = favoriteSession();
  if (!session.user.isLogin) {
    throw const FavoriteMutationException(FavoriteMutationFailure.authentication);
  }
  if (!_inFlightFavoriteGids.add(gid)) {
    throw const FavoriteMutationException(FavoriteMutationFailure.busy);
  }
  final cancel = CancelToken();
  final submitCancel = CancelToken();
  AppDio? transport;
  void checkAccount() {
    checkFavoriteSession(session);
    if (cancel.isCancelled) throw const FavoriteMutationException(FavoriteMutationFailure.unconfirmed);
  }
  try {
    final client = transport = AppDio(dioConfig: globalDioConfig.copyWith(connectTimeout: 10000));
    client.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      if (session != favoriteSession() || cancel.isCancelled) {
        return handler.reject(DioException.requestCancelled(requestOptions: options, reason: 'Favorite session changed'));
      }
      handler.next(options);
    }));
    final query = _galleryFavoriteQuery(gid, token);
    final deadline = Stopwatch()..start();
    await confirmFavoriteMutation(
      category: favcat, note: favnote, checkAccount: checkAccount,
      submit: () async {
        await _favoriteRequest(client, _galleryFavoritePath, submitCancel, query: query, form: {
          'favcat': favcat, 'update': '1', 'favnote': favnote,
          'apply': favcat == 'favdel' ? 'Apply Changes' : 'Add to Favorites',
        }).timeout(const Duration(seconds: 20), onTimeout: () {
          submitCancel.cancel();
          throw TimeoutException('Favorite submission timed out');
        });
      },
      readBack: () async {
        final html = await _favoriteRequest(client, '/g/$gid/$token/', cancel);
        checkAccount();
        final (category, title) = parseDetailFavorite(parse(html));
        if (category != favcat || category == null || category.isEmpty) {
          return FavoriteServerSnapshot(category: category);
        }
        final popup = parserAddFavPage(await _favoriteRequest(client, _galleryFavoritePath, cancel, query: query));
        return FavoriteServerSnapshot(category: category, title: title ?? '',
          note: popup.selectFavcat == category ? popup.favNote : null);
      },
    ).timeout(timeout, onTimeout: () {
      cancel.cancel();
      submitCancel.cancel();
      throw const FavoriteMutationException(FavoriteMutationFailure.unconfirmed, phase: FavoriteMutationPhase.confirmation);
    });
    checkAccount();
    // Cache cleanup failure must not turn a confirmed mutation into a failure.
    try {
      for (final base in {EHConst.EH_BASE_URL, EHConst.EX_BASE_URL, session.base}) {
        if (base == null || deadline.elapsed >= timeout) break;
        await Api.cacheOption.store
            ?.deleteFromPath(RegExp('${RegExp.escape(base)}/(?:g/${RegExp.escape(gid)}/|favorites\\.php)')).timeout(timeout - deadline.elapsed);
      }
    } catch (_) {
      logger.w('Favorite saved; detail HTTP cache invalidation failed');
    }
    checkAccount();
  } finally {
    _inFlightFavoriteGids.remove(gid);
    transport?.close(force: true);
  }
}

Future<FavAdd> galleryGetFavorite(String gid, String token) async {
  final session = favoriteSession();
  final client = AppDio(dioConfig: globalDioConfig);
  try {
    final html = await _favoriteRequest(client, _galleryFavoritePath,
        CancelToken(), query: _galleryFavoriteQuery(gid,token));
    checkFavoriteSession(session);
    return parserAddFavPage(html);
  } finally {
    client.close(force: true);
  }
}

Future<Map> getGithubApi(String url) async {
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);
  DioHttpResponse httpResponse =
      await dioHttpClient.get(url, options: getCacheOptions(refresh: true));
  if (httpResponse.ok && httpResponse.data is Map) {
    return httpResponse.data as Map;
  } else {
    throw httpResponse.error ?? HttpException('getTranslateTagDBInfo error');
  }
}

/// 获取里站cookie
Future<bool> getExIgneous() async {
  final session = Get.find<UserController>();
  final generation = session.generation;
  if (!session.isLogin) return false;
  const String url = '${EHConst.EX_BASE_URL}/uconfig.php';
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);
  try {
    final result = await dioHttpClient.get(url,
        options: Api.cacheOption.copyWith(policy: CachePolicy.noCache,
            hitCacheOnErrorExcept: const Nullable<List<int>>(null)).toOptions());
    return result.ok && generation == session.generation &&
        SessionCookies.usable(session.user.value.igneous);
  } catch (_) {
    return false;
  }
}

Future<String> getTorrentToken(
  String gid,
  String gtoken, {
  bool refresh = false,
}) async {
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);
  const url = '/gallerytorrents.php';
  final Map<String, dynamic> _params = {
    'gid': gid,
    't': gtoken,
  };

  DioHttpResponse httpResponse = await dioHttpClient.get(
    url,
    queryParameters: _params,
    options: getCacheOptions(refresh: refresh),
    httpTransformer: HttpTransformerBuilder(
      (response) {
        final RegExp rTorrentTk =
            RegExp(r'http://ehtracker.org/(\d{7})/announce');
        final String torrentToken =
            rTorrentTk.firstMatch(response.data as String)?.group(1) ?? '';
        return DioHttpResponse<String>.success(torrentToken);
      },
    ),
  );

  if (httpResponse.ok && httpResponse.data is String) {
    return httpResponse.data as String;
  } else {
    throw httpResponse.error ?? HttpException('get Torrent Token error');
  }
}

Future<TorrentProvider> getTorrent(
  String url, {
  bool refresh = true,
}) async {
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);
  DioHttpResponse httpResponse = await dioHttpClient.get(
    url,
    options: getCacheOptions(refresh: refresh),
    httpTransformer: HttpTransformerBuilder(
      (response) async {
        final torrentProvider =
            await compute(parseTorrent, response.data as String);
        return DioHttpResponse<TorrentProvider>.success(torrentProvider);
      },
    ),
  );
  if (httpResponse.ok && httpResponse.data is TorrentProvider) {
    return httpResponse.data as TorrentProvider;
  } else {
    throw httpResponse.error ?? HttpException('get Torrent error');
  }
}

Future<ArchiverProvider> getArchiver(
  String url, {
  bool refresh = true,
}) async {
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);
  DioHttpResponse httpResponse = await dioHttpClient.get(
    url,
    options: getCacheOptions(refresh: refresh),
    httpTransformer: HttpTransformerBuilder(
      (response) async {
        final archiverProvider =
            await compute(parseArchiver, response.data as String);
        return DioHttpResponse<ArchiverProvider>.success(archiverProvider);
      },
    ),
  );
  if (httpResponse.ok && httpResponse.data is ArchiverProvider) {
    return httpResponse.data as ArchiverProvider;
  } else {
    throw httpResponse.error ?? HttpException('get Archiver error');
  }
}

Future<String> postEhApi(
  String data, {
  bool forceRefresh = true,
  String? baseUrl,
}) async {
  const String url = '/api.php';
  DioHttpClient dioHttpClient = DioHttpClient(
      dioConfig: globalDioConfig.copyWith(
    contentType: Headers.jsonContentType,
    baseUrl: baseUrl,
  ));
  DioHttpResponse httpResponse = await dioHttpClient.post(
    url,
    data: data,
    options: getCacheOptions(refresh: forceRefresh),
  );
  if (httpResponse.ok && httpResponse.data is String) {
    return httpResponse.data as String;
  } else {
    throw httpResponse.error ?? HttpException('postEhApi error');
  }
}

Future<GalleryList?> searchImage(
  String imageFilepath, {
  bool? similar,
  bool? covers,
  bool? exp,
  CancelToken? cancelToken,
}) async {
  final String url = 'https://upld.${Api.getBaseHost()}/image_lookup.php';
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);

  final FormData formData = FormData.fromMap({
    'sfile': await MultipartFile.fromFile(imageFilepath,
        contentType: http_parser.MediaType('image', 'jpeg'), filename: 'a.jpg'),
    if (similar ?? true) 'fs_similar': MultipartFile.fromString('on'), // 相似搜索
    if (covers ?? false) 'fs_covers': MultipartFile.fromString('on'), // 仅封面
    if (exp ?? false) 'fs_exp': MultipartFile.fromString('on'), // 搜索被删除
    'f_sfile': MultipartFile.fromString('File Search'),
  });

  logger.d('searchImage url: $url');

  DioHttpResponse httpResponse = await dioHttpClient.post(
    url,
    data: formData,
    cancelToken: cancelToken,
    httpTransformer: HttpTransformerBuilder(
      (response) {
        logger.d('statusCode ${response.statusCode}');
        logger.d('location ${response.headers['location']}');
        return DioHttpResponse<String>.success(
            response.headers['location']?.first ?? '');
      },
    ),
    options: getCacheOptions(
      refresh: true,
    )
      ..followRedirects = false
      ..validateStatus = (status) => (status ?? 0) < 500,
  );

  late String location;
  if (httpResponse.ok && httpResponse.data is String) {
    location = httpResponse.data as String;
  } else {
    throw httpResponse.error ?? HttpException('searchImage error');
  }

  httpResponse = await dioHttpClient.get(
    location,
    httpTransformer: GalleryListHttpTransformer(),
    options: getCacheOptions(refresh: true),
    cancelToken: cancelToken,
  );

  if (httpResponse.ok && httpResponse.data is GalleryList) {
    return httpResponse.data as GalleryList;
  } else {
    logger.e('${httpResponse.error.runtimeType}');
    throw httpResponse.error ?? EhError(error: 'searchImage error');
  }
}

Future<EhHome?> getEhHome({bool refresh = false}) async {
  DioHttpClient dioHttpClient = DioHttpClient(dioConfig: globalDioConfig);
  const String url = '${EHConst.EH_BASE_URL}/home.php';

  final DioHttpResponse httpResponse = await dioHttpClient.get(
    url,
    httpTransformer: HttpTransformerBuilder(
      (response) async {
        final ehHome = parserEhHome(response.data as String);
        return DioHttpResponse<EhHome>.success(ehHome);
      },
    ),
    options: getCacheOptions(refresh: refresh),
  );

  if (httpResponse.ok && httpResponse.data is EhHome) {
    return httpResponse.data as EhHome;
  } else {
    logger.e('${httpResponse.error.runtimeType}');
    throw httpResponse.error ?? EhError(error: 'getEhHome error');
  }
}
