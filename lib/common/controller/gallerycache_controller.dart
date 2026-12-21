import 'dart:collection';
import 'dart:convert';

import 'package:eros_fe/common/controller/mysql_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/controller/webdav_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/extension.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/request.dart' show favoriteSession, FavoriteSession;
import 'package:eros_fe/pages/image_view/common.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:get/get.dart';
import 'package:throttling/throttling.dart';

import '../../pages/gallery/controller/gallery_page_state.dart';
import 'favorite_order.dart';
import 'localfav_controller.dart';

const _kMaxPageState = 60;

class GalleryCacheController extends GetxController {
  GalleryCacheController({this.fetchJapaneseTitles = Api.getJapaneseGalleryTitles});

  final Future<Map<String, String>> Function(List<List<String>>) fetchJapaneseTitles;

  final WebdavController webdavController = Get.find();
  LinkedHashMap<String, GalleryCache> gCacheMap = LinkedHashMap();

  final MysqlController mysqlController = Get.find();

  final _galleryProviderCache = <String, GalleryProvider?>{}.obs;
  final _japaneseCardTitles = <(String, String), String>{}.obs;
  final _pendingJapaneseTitles = <(String, String)>{};

  String? japaneseCardTitle(GalleryProvider provider) {
    return provider.japaneseTitleForDisplay ??
        getGalleryProviderCache(provider.gid)?.japaneseTitleForDisplay ??
        _japaneseCardTitles[(provider.gid ?? '', provider.token ?? '')];
  }

  Future<void> cacheJapaneseCardTitles(Iterable<GalleryProvider> providers) async {
    final pending = <(String, String)>[];
    for (final provider in providers) {
      final gid = provider.gid;
      final token = provider.token;
      if (gid == null || gid.isEmpty || token == null || token.isEmpty ||
          japaneseCardTitle(provider) != null) {
        continue;
      }
      if (_pendingJapaneseTitles.add((gid, token))) pending.add((gid, token));
    }
    if (pending.isEmpty) return;

    try {
      final titles = await fetchJapaneseTitles(
        [for (final (gid, token) in pending) [gid, token]],
      );
      _japaneseCardTitles.addAll({
        for (final key in pending)
          if (titles[key.$1] != null) key: titles[key.$1]!,
      });
    } catch (error) {
      logger.w('Could not load Japanese gallery card titles', error: error);
    } finally {
      _pendingJapaneseTitles.removeAll(pending);
    }
  }

  FavoriteSession? _session;
  final _order = FavoriteOrderClock();

  // Local rows persist only 'l'. Keep confirmed membership in this session,
  // independent of the lifetime of individual cards and detail routes.
  final _memberships = <String, ({String category, String title})>{};

  GalleryProvider resolveFavorite(GalleryProvider row) {
    _checkSession();
    final state = _memberships[row.gid];
    final local = row.gid != null && Get.isRegistered<LocalFavController>() &&
        Get.find<LocalFavController>().containsGid(row.gid!);
    if (state == null) {
      if (local) return LocalFavController.localRecord(row);
      if (row.favcat != 'l' && row.localFav != true) return row;
      return row.copyWith(favcat: ''.oN, favTitle: ''.oN, localFav: false.oN);
    }
    return row.copyWith(
      favcat: (state.category == 'l' && !local ? '' : state.category).oN,
      favTitle: (state.category == 'l' && !local ? '' : state.title).oN,
      localFav: local.oN,
    );
  }

  // Metadata, cached details and superseded reads may enrich other fields,
  // but must not restore the membership captured when the request started.
  GalleryProvider preserveFavorite(GalleryProvider data, GalleryProvider? current) {
    final fallback = current == null || current.gid != data.gid
        ? data
        : data.copyWith(
            favcat: current.favcat.oN,
            favTitle: current.favTitle.oN,
            localFav: current.localFav.oN,
          );
    return resolveFavorite(fallback);
  }

  void _checkSession() {
    if (!Get.isRegistered<UserController>()) return;
    final current = favoriteSession();
    if (_session == current) return;
    if (_session != null) {
      _galleryProviderCache.clear();
      pageStateList.clear();
      _order.clear();
      _memberships.clear();
    }
    _session = current;
  }

  int favoriteVersion(String gid) {
    _checkSession();
    return _order.version(gid);
  }

  int beginFavoriteRead() {
    _checkSession();
    return _order.beginRead();
  }

  bool updateFavorite(String gid, String category, String title, bool local,
      {int? read}) {
    _checkSession();
    if (!_order.accept(gid, read: read)) return false;
    // An explicit empty category is a tombstone for stale list rows.
    _memberships[gid] = (category: category, title: title);
    GalleryProvider? apply(GalleryProvider? item) => item?.copyWith(
        favcat: category.oN, favTitle: title.oN, localFav: local.oN);
    if (_galleryProviderCache.containsKey(gid)) {
      _galleryProviderCache[gid] = apply(_galleryProviderCache[gid]);
    }
    for (final page in pageStateList.where((page) => page.gid == gid)) {
      page.galleryProvider = apply(page.galleryProvider);
    }
    return true;
  }

  GalleryProvider? getGalleryProviderCache(String? gid) {
    _checkSession();
    return _galleryProviderCache[gid ?? ''];
  }

  void setGalleryProviderCache(String? gid, GalleryProvider? galleryProvider) {
    _checkSession();
    logger.t('setGalleryProviderCache');
    // clone一个新的对象 避免后续加载更多image影响
    _galleryProviderCache[gid ?? ''] = galleryProvider?.clone();
  }

  final debSync = Debouncing(duration: const Duration(seconds: 5));

  Stream<GalleryCache?> listenGalleryCache(
    String gid, {
    bool sync = true,
  }) async* {
    final _localCache = hiveHelper.getCache(gid);

    if (!gCacheMap.containsKey(gid) && _localCache != null) {
      logger.d('get from store');
      gCacheMap[gid] = _localCache;
    }

    yield gCacheMap[gid];

    if (sync) {
      GalleryCache? remote = await getRemote(gid);

      if (_localCache == null && remote != null) {
        logger.t('local null');
        gCacheMap[gid] = GalleryCache(lastIndex: remote.lastIndex);
        yield gCacheMap[gid];
      } else if (_localCache != null && remote != null) {
        logger.t('both not null');
        if ((remote.time ?? 0) > (_localCache.time ?? 0)) {
          gCacheMap[gid] = _localCache.copyWith(
              lastIndex: remote.lastIndex.oN, time: remote.time.oN);
          yield gCacheMap[gid];
        }
      }
    }
  }

  Future<GalleryCache?> getRemote(String gid) async {
    List<GalleryCache?> remotes = [];
    if (webdavController.syncReadProgress) {
      try {
        final remoteList = await webdavController.getRemotReadList();
        logger.t('remoteList $remoteList');
        if (remoteList.contains(gid)) {
          final remoteWebdav = await webdavController.downloadRead(gid);
          remotes.add(remoteWebdav);
        }
      } catch (e) {
        logger.e('$e');
      }
    }

    if (mysqlController.syncReadProgress) {
      final remoteMysql = await mysqlController.downloadRead(gid);
      remotes.add(remoteMysql);
    }

    return remotes.reduce((value, element) {
      if (value == null) {
        return element;
      } else if (element == null) {
        return value;
      } else {
        return (element.time ?? 0) > (value.time ?? 0) ? element : value;
      }
    });
  }

  Future<void> setIndex(
    String gid,
    int index, {
    bool saveToStore = false,
  }) async {
    if (gid.isEmpty) {
      logger.e('gid is empty');
      return;
    }
    final GalleryCache? _ori = await listenGalleryCache(gid, sync: false).first;
    logger.t('_ori ${_ori?.toJson()}');
    final _time = DateTime.now().millisecondsSinceEpoch;
    if (_ori == null) {
      final _newCache = GalleryCache(gid: gid, lastIndex: index, time: _time);
      logger.d('_newCache ${_newCache.toJson()}');
      gCacheMap[gid] = _newCache;
      if (saveToStore) {
        hiveHelper.saveCache(_newCache);
        _uploadRead(_newCache);
      }
    } else {
      final _newCache =
          _ori.copyWith(lastIndex: index.oN, time: _time.oN, gid: gid.oN);
      gCacheMap[gid] = _newCache;
      if (saveToStore) {
        hiveHelper.saveCache(_newCache);
        _uploadRead(_newCache);
      }
    }
  }

  void _uploadRead(GalleryCache read) {
    debSync.debounce(() {
      if (webdavController.syncReadProgress) {
        return webdavController.uploadRead(read);
      }

      if (mysqlController.syncReadProgress) {
        return mysqlController.uploadRead(read);
      }
    });
  }

  void saveAll() {
    logger.t(
        'save All GalleryCache \n${gCacheMap.entries.map((e) => jsonEncode(e.value)).join('\n')}');
    gCacheMap.forEach((key, value) {
      hiveHelper.saveCache(value);
    });
  }

  Future<void> setColumnMode(String gid, ViewColumnMode columnMode) async {
    final GalleryCache? _ori = await listenGalleryCache(gid, sync: false).first;
    if (_ori == null) {
      gCacheMap[gid] = GalleryCache(gid: gid).copyWithMode(columnMode);
      hiveHelper.saveCache(GalleryCache(gid: gid).copyWithMode(columnMode));
    } else {
      gCacheMap[gid] = _ori.copyWithMode(columnMode);
      hiveHelper.saveCache(_ori.copyWithMode(columnMode));
    }
  }

  // 缓存GalleryPageState
  final List<GalleryPageState> pageStateList = [];

  void addGalleryPageState(GalleryPageState state) {
    _checkSession();
    if (state.firstPageImage.isEmpty) {
      return;
    }

    final index =
        pageStateList.indexWhere((element) => element.gid == state.gid);
    if (index > -1) {
      pageStateList[index] = state;
    } else {
      if (pageStateList.length + 1 > _kMaxPageState) {
        pageStateList.removeAt(0);
      }
      pageStateList.add(state);
    }
    logger.t(
        'pageStateList\n${pageStateList.map((e) => '${e.mainTitle} - ${e.galleryProvider?.favcat}').join('\n')}');
  }

  GalleryPageState? getGalleryPageState(String gid) {
    _checkSession();
    return pageStateList.firstWhereOrNull((element) => element.gid == gid);
  }
}
