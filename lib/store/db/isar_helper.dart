import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:eros_fe/store/db/entity/tag_translate_info.dart';
import 'package:eros_fe/store/db/entity/view_history.dart';
import 'package:eros_fe/store/db/isar.dart';
import 'package:eros_fe/store/db/isar_isolate.dart';
import 'package:flutter/foundation.dart';
import 'package:isar_community/isar.dart';

import '../../index.dart';
import 'entity/gallery_image_task.dart';
import 'entity/tag_translat.dart';

class IsarHelper {
  late final Isar isar;

  Future<void> initIsar() async {
    isar = await openIsar();
  }

  Future<List<GalleryProvider>> getAllHistory() async {
    final viewHistories =
        await isar.viewHistorys.where().sortByLastViewTimeDesc().findAll();
    final _histories = viewHistories
        .map((e) => GalleryProvider.fromJson(
            jsonDecode(e.galleryProviderText) as Map<String, dynamic>))
        .toList();
    return _histories;
  }

  Future<GalleryProvider?> getHistory(String gid) async {
    final _gid = int.tryParse(gid) ?? 0;
    final viewHistory = await isar.viewHistorys.get(_gid);
    if (viewHistory == null) {
      return null;
    }
    return GalleryProvider.fromJson(
        jsonDecode(viewHistory.galleryProviderText) as Map<String, dynamic>);
  }

  Future<void> addHistoryAsync(GalleryProvider galleryProvider) async {
    // return;
    final gid = int.tryParse(galleryProvider.gid ?? '0') ?? 0;
    final lastViewTime = galleryProvider.lastViewTime ?? 0;

    await isar.writeTxn(() async {
      await isar.viewHistorys.put(ViewHistory(
          gid: gid,
          lastViewTime: lastViewTime,
          galleryProviderText: jsonEncode(galleryProvider)));
    });
  }

  Future<void> addHistoryIsolate(GalleryProvider galleryProvider) async {
    // return;
    compute(iAddHistory, galleryProvider);
  }

  Future<void> removeHistory(String gidStr) async {
    final gid = int.tryParse(gidStr) ?? 0;
    await isar.writeTxn(() async {
      await isar.viewHistorys.delete(gid);
    });
  }

  Future<void> cleanHistory() async {
    await isar.writeTxn(() async {
      await isar.viewHistorys.where().deleteAll();
    });
  }

  Future<void> addHistoriesAsync(List<GalleryProvider> allHistory) async {
    final viewHistories = allHistory
        .map((e) => ViewHistory(
            gid: int.tryParse(e.gid ?? '0') ?? 0,
            lastViewTime: e.lastViewTime ?? 0,
            galleryProviderText: jsonEncode(e)))
        .toList();

    await isar.writeTxn(() async {
      await isar.viewHistorys.putAll(viewHistories);
    });
  }

  Future<void> addHistoriesIsolate(List<GalleryProvider> allHistory) async {
    compute(iAddHistories, allHistory);
  }

  Future<List<String>> importTagTranslations(String filePath, String version) {
    return compute(iImportTagTranslations, (
      directory: isar.directory!,
      filePath: filePath,
      version: version,
    ));
  }

  List<TagTranslat?> findTagTranslations({
    required List<String> keys,
    required List<String?> namespaces,
  }) {
    return isar.txnSync(() {
      final exactMatches = isar.tagTranslats.getAllByKeyNamespaceSync(
        keys,
        namespaces.map((namespace) => namespace ?? '').toList(),
      );
      final fallbackMatches = <String, TagTranslat?>{};
      return [
        for (var i = 0; i < keys.length; i++)
          if (namespaces[i] == null)
            fallbackMatches.putIfAbsent(
              keys[i],
              () => _findTagTranslateWithoutNamespaceSync(keys[i]),
            )
          else
            exactMatches[i],
      ];
    });
  }

  Set<String> findAllTagNamespaces() => isar.tagTranslats
      .where(distinct: true)
      .namespaceNotEqualTo('')
      .namespaceProperty()
      .findAllSync()
      .toSet();

  TagTranslat? _findTagTranslateWithoutNamespaceSync(String key) {
    final matches = isar.tagTranslats
        .where()
        .keyEqualTo(key)
        .filter()
        .not()
        .namespaceEqualTo('rows')
        .limit(2)
        .findAllSync();
    if (matches.length < 2) {
      return matches.firstOrNull;
    }

    // Preserve the old namespace index order when a tag has several matches.
    return _tagTranslateWithoutNamespace(key, sort: Sort.desc).findFirstSync();
  }

  QueryBuilder<TagTranslat, TagTranslat, QAfterFilterCondition>
      _tagTranslateWithoutNamespace(String key, {Sort sort = Sort.asc}) =>
          isar.tagTranslats
              .where(sort: sort)
              .namespaceNotEqualTo('rows')
              .filter()
              .keyEqualTo(key);

  // 查询 tag
  Future<TagTranslat?> findTagTranslate(String key, {String? namespace}) async {
    if (namespace != null && namespace.isNotEmpty) {
      final result = await isar.tagTranslats
          .where()
          .keyEqualTo(key)
          .filter()
          .namespaceEqualTo(namespace)
          .findAll();
      return result.lastOrNull;
    } else {
      final result = await _tagTranslateWithoutNamespace(key).findAll();
      return result.lastOrNull;
    }
  }

  // 模糊查询 通过tag或者tag翻译的部分内容
  Future<List<TagTranslat>> findTagTranslateContains(
      String text, int limit) async {
    final result = await isar.tagTranslats
        .where(sort: Sort.desc)
        .anyLastUseTime()
        .filter()
        .not()
        .namespaceEqualTo('rows')
        .and()
        .keyContains(text)
        .or()
        .nameContains(text)
        .limit(limit)
        .findAll();

    logger.d('result.len ${result.length}');

    return result;
  }

  Future<void> tapTagTranslate(TagTranslat tagTranslate) async {
    await isar.writeTxn(() async {
      final tags = isar.tagTranslats;
      final current = await tags.getByKeyNamespace(
        tagTranslate.key,
        tagTranslate.namespace,
      );
      if (current != null) {
        await tags.putByKeyNamespace(current.copyWith(
          lastUseTime: DateTime.now().millisecondsSinceEpoch,
        ));
      }
    });
  }

  Future<void> removeAllTagTranslate() async {
    await isar.writeTxn(() async {
      final count = await isar.tagTranslats.where().deleteAll();
      logger.d('delete count $count');
    });
  }

  /// GalleryTasks
  Future<List<GalleryTask>> findAllGalleryTasks() async {
    return await isar.galleryTasks.where().sortByAddTimeDesc().findAll();
  }

  Future<List<GalleryTask>> findAllGalleryTasksIsolate() async {
    return compute(iFindAllGalleryTasks, null);
  }

  GalleryTask? findGalleryTaskByGidSync(int gid) {
    return isar.galleryTasks.getSync(gid);
  }

  Future<GalleryTask?> findGalleryTaskByGid(int gid) async {
    return await isar.galleryTasks.get(gid);
  }

  Future<GalleryTask?> findGalleryTaskByGidIsolate(int gid) async {
    return compute(iFindGalleryTaskByGid, gid);
  }

  Future<void> putGalleryTask(GalleryTask galleryTask,
      {bool replaceOnConflict = true}) async {
    await isar.writeTxn(() async {
      if (replaceOnConflict || await isar.galleryTasks.get(galleryTask.gid) == null) {
        await isar.galleryTasks.put(galleryTask);
      }
    });
  }

  Future<void> putGalleryTaskIsolate(
    GalleryTask galleryTask, {
    bool replaceOnConflict = true,
  }) async {
    await compute(iPutGalleryTaskIsolate, (galleryTask, replaceOnConflict));
  }

  Future<void> updateGalleryTask(
    int gid,
    GalleryTask Function(GalleryTask) func,
  ) async {
    final galleryTask = await findGalleryTaskByGid(gid);
    if (galleryTask != null) {
      await isar.writeTxn(() async {
        await isar.galleryTasks.put(func(galleryTask));
      });
    }
  }

  Future<void> updateGalleryTaskShowKey(
    int gid,
    String showKey,
  ) async {
    final galleryTask = await findGalleryTaskByGid(gid);
    if (galleryTask != null) {
      await isar.writeTxn(() async {
        await isar.galleryTasks.put(galleryTask.copyWith(showKey: showKey));
      });
    }
  }

  Future<void> updateGalleryTaskCover(
    int gid,
  ) async {
    final galleryTask = await findGalleryTaskByGid(gid);
    final imageTask = findImageTaskAllByGidSerSync(gid, 1);
    if (imageTask == null) {
      return;
    }
    if (imageTask.filePath == null) {
      return;
    }

    if (galleryTask != null) {
      await isar.writeTxn(() async {
        await isar.galleryTasks
            .put(galleryTask.copyWith(coverImage: imageTask.filePath));
      });
    }
  }

  Future<void> updateGalleryTaskIsolate(
    int gid,
    GalleryTask Function(GalleryTask) func,
  ) async {
    compute(iUpdateGalleryTaskIsolate, (gid, func));
  }

  Future<void> putAllGalleryTasks(List<GalleryTask> galleryTasks) async {
    await isar.writeTxn(() async {
      await isar.galleryTasks.putAll(galleryTasks);
    });
  }

  Future<void> putAllGalleryTasksIsolate(
    List<GalleryTask> galleryTasks, {
    bool replaceOnConflict = true,
  }) async {
    compute(iPutAllGalleryTasks, galleryTasks);
  }

  // Restore one coherent snapshot. Never replace a live or restarted task
  // with an older .info left on disk.
  Future<void> restoreGalleryDownload(
      GalleryTask task, List<GalleryImageTask> images) async {
    await restoreMissingGalleryDownloads([(task, images)]);
  }

  Future<List<GalleryTask>> restoreMissingGalleryDownloads(
    List<(GalleryTask, List<GalleryImageTask>)> entries,
  ) async {
    return isar.writeTxn(() async {
      final added = <GalleryTask>[];
      for (final (task, images) in entries) {
        if (await isar.galleryTasks.get(task.gid) != null) {
          continue;
        }
        await isar.galleryImageTasks.where().gidEqualTo(task.gid).deleteAll();
        await isar.galleryImageTasks.putAll(images);
        await isar.galleryTasks.put(task);
        added.add(task);
      }
      return added;
    });
  }

  /// 重下与删除共用同一个事务，避免读到旧的已完成任务和空明细。
  Future<void> resetGalleryDownload(int gid, {GalleryTask? replacement}) async {
    await isar.writeTxn(() async {
      await isar.galleryImageTasks.where().gidEqualTo(gid).deleteAll();
      if (replacement == null) {
        await isar.galleryTasks.delete(gid);
      } else {
        await isar.galleryTasks.put(replacement);
      }
    });
  }

  Future<void> removeGalleryTask(int gid) async {
    await isar.writeTxn(() async {
      await isar.galleryTasks.delete(gid);
    });
  }

  /// ImageTasks
  Future<List<GalleryImageTask>> findImageTaskAllByGid(int gid) async {
    return await isar.galleryImageTasks
        .where()
        .gidEqualTo(gid)
        .sortBySer()
        .findAll();
  }

  Future<List<GalleryImageTask>> findImageTaskAllByGidIsolate(int gid) async {
    return compute(iFindImageTaskAllByGid, gid);
  }

  List<GalleryImageTask> findImageTaskAllByGidSync(int gid) {
    return isar.galleryImageTasks
        .where()
        .gidEqualTo(gid)
        .sortBySer()
        .findAllSync();
  }

  GalleryImageTask? findImageTaskAllByGidSerSync(int gid, int ser) {
    return isar.galleryImageTasks.getByGidSerSync(gid, ser);
  }

  Future<GalleryImageTask?> findImageTaskAllByGidSer(int gid, int ser) {
    return isar.galleryImageTasks.getByGidSer(gid, ser);
  }

  Future<GalleryImageTask?> findImageTaskAllByGidSerIsolate(int gid, int ser) {
    return compute(iFindImageTaskAllByGidSer, (gid, ser));
  }

  Future<void> putImageTask(GalleryImageTask imageTask) async {
    await isar.writeTxn(() async {
      await isar.galleryImageTasks.putByGidSer(imageTask);
    });
  }

  Future<void> putImageTaskIsolate(GalleryImageTask imageTask) async {
    await compute(iPutImageTask, imageTask);
  }

  Future<void> putAllImageTask(List<GalleryImageTask> imageTasks) async {
    await isar.writeTxn(() async {
      await isar.galleryImageTasks.putAllByGidSer(imageTasks);
    });
  }

  Future<void> putAllImageTaskIsolate(List<GalleryImageTask> imageTasks) async {
    await compute(iPutAllImageTask, imageTasks);
  }

  Future<void> removeImageTask(int gid) async {
    await isar.writeTxn(() async {
      await isar.galleryImageTasks.where().gidEqualTo(gid).deleteAll();
    });
  }

  Future<void> updateImageTaskStatus(int gid, int ser, int status) async {
    await isar.writeTxn(() async {
      final tasks = await isar.galleryImageTasks.getByGidSer(gid, ser);
      if (tasks != null) {
        await isar.galleryImageTasks
            .putByGidSer(tasks.copyWith(status: status));
      }
    });
  }

  Future<List<GalleryImageTask>> onDownloadComplete(
    int gid,
    int ser,
    int status,
  ) async {
    return await isar.writeTxn(() async {
      final tasks = await isar.galleryImageTasks.getByGidSer(gid, ser);
      if (tasks != null) {
        await isar.galleryImageTasks
            .putByGidSer(tasks.copyWith(status: status));
      }
      return await isar.galleryImageTasks
          .where()
          .gidEqualTo(gid)
          .filter()
          .statusEqualTo(status)
          .findAll();
    });
  }

  // 在同一个事务中 updateImageTaskStatus 然后 finaAllImageTaskByGidAndStatus
  Future<List<GalleryImageTask>> onDownloadCompleteIsolate(
    int gid,
    int ser,
    int status,
  ) async {
    return compute(iOnDownloadComplete, (gid, ser, status));
  }

  Future<void> updateImageTaskStatusIsolate(
    int gid,
    int ser,
    int status,
  ) async {
    compute(iUpdateImageTaskStatus, (gid, ser, status));
  }

  Future<List<GalleryImageTask>> finaAllImageTaskByGidAndStatus(
    int gid,
    int status,
  ) async {
    return await isar.galleryImageTasks
        .where()
        .gidEqualTo(gid)
        .filter()
        .statusEqualTo(status)
        .findAll();
  }

  Future<List<GalleryImageTask>> finaAllImageTaskByGidAndStatusIsolate(
    int gid,
    int status,
  ) async {
    return compute(iFinaAllImageTaskByGidAndStatus, (gid, status));
  }

  String getTranslateVersion() {
    final tagTranslateInfo = isar.tagTranslateInfos.getSync(0);
    return tagTranslateInfo?.localVersion ?? '';
  }
}
