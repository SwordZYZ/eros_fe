import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:eros_fe/common/controller/download/download_monitor.dart' as dm;
import 'package:eros_fe/common/controller/download/download_path_manager.dart';
import 'package:eros_fe/common/controller/download/download_task_manager.dart'
    as dtm;
import 'package:eros_fe/common/controller/download/gallery_files.dart';
import 'package:eros_fe/common/controller/download/gallery_image_check.dart';
import 'package:eros_fe/common/controller/download/gallery_slot_manager.dart';
import 'package:eros_fe/common/controller/download/gallery_task_backup.dart';
import 'package:eros_fe/common/controller/download/image_download_processor.dart';
import 'package:eros_fe/common/controller/download/storage_adapter.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/component/quene_task/quene_task.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/app_dio/pdio.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/tab/controller/download_view_controller.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'cache_controller.dart';
import 'download_state.dart';

Future<String> get defDownloadPath async => GetPlatform.isAndroid
    ? await getAndroidDefaultDownloadPath()
    : (GetPlatform.isWindows
        ? path.join((await getDownloadsDirectory())!.path, 'fehviewer')
        : path.join(Global.appDocPath, 'Download'));

Future<String> getAndroidDefaultDownloadPath() async {
  final downloadPath = path.join(Global.extStorePath, 'Download');

  final dir = Directory(downloadPath);
  if (!dir.existsSync()) {
    dir.createSync(recursive: true);
  }
  return downloadPath;
}

// 使用dtm中定义的TaskStatus
typedef TaskStatus = dtm.TaskStatus;

class DownloadController extends GetxController {
  final DownloadState dState = DownloadState();

  final EhSettingService ehSettingService = Get.find();
  final CacheController cacheController = Get.find();

  final _deletions = <int, Future<void>>{};

  // 新增的委托类实例
  late final DownloadPathManager pathManager;
  late final dtm.DownloadTaskManager taskManager;
  late final dm.DownloadMonitor downloadMonitor;
  late final ImageDownloadProcessor imageProcessor;
  late final StorageAdapter storageAdapter;
  late final GallerySlotManager gallerySlotManager;

  @override
  void onInit() {
    super.onInit();
    // logger.d(
    //     'DownloadController onInit multiDownload:${ehSettingService.multiDownload}');
    dState.imageScheduler.concurrency = ehSettingService.multiDownload;

    // 初始化委托类
    storageAdapter = StorageAdapter();
    pathManager = DownloadPathManager(ehSettingService);
    taskManager =
        dtm.DownloadTaskManager(dState, storageAdapter: storageAdapter);
    downloadMonitor = dm.DownloadMonitor(dState);
    imageProcessor = ImageDownloadProcessor(dState, cacheController);

    // 初始化画廊槽位管理器
    gallerySlotManager = GallerySlotManager(
      maxConcurrentGalleries: ehSettingService.concurrentGalleries,
      onStartGallery: _startGalleryDownload,
      onUpdateStatus: galleryTaskUpdateStatus,
    );

    asyncInit();
  }

  @override
  void onClose() {
    _cancelDownloadStateChkTimer();
    for (final token in dState.cancelTokenMap.values) {
      token.cancel();
    }
    super.onClose();
  }

  Future<void> asyncInit() async {
    await pathManager.updateCustomDownloadPath();
    pathManager.allowMediaScan(ehSettingService.allowMediaScan);
    await initGalleryTasks();
  }

  Future<void> updateCustomDownloadPath() async {
    await pathManager.updateCustomDownloadPath();
    await restoreGalleryTasks(init: true);
  }

  /// 切换允许媒体扫描
  Future<void> allowMediaScan(bool allow) async {
    await pathManager.allowMediaScan(allow);
  }

  /// 下载画廊
  Future<void> downloadGallery({
    required String url,
    required int fileCount,
    required String title,
    int? gid,
    String? token,
    String? coverUrl,
    double? rating,
    String? category,
    String? uploader,
    bool downloadOri = false,
    String? showKey,
  }) async {
    int gid0 = 0;
    String token0 = '';
    if (gid == null || token == null) {
      final RegExpMatch match =
          RegExp(r'/g/(\d+)/([0-9a-f]{10})/?').firstMatch(url)!;
      gid0 = int.parse(match.group(1)!);
      token0 = match.group(2)!;
    }

    // The card disappears before recursive deletion has finished.
    await _deletions[gid ?? gid0];
    // 先查询任务是否已存在
    final GalleryTask? oriTask =
        await isarHelper.findGalleryTaskByGidIsolate(gid ?? gid0);
    if (oriTask != null) {
      showToast('Download task existed');
      logger.i('$gid 任务已存在');
      logger.d('${oriTask.toString()} ');
      return;
    }

    final galleryDirName = galleryDirectoryName(gid ?? gid0, title);
    String dirPath;
    try {
      dirPath = await _getGalleryDownloadPath(dirName: galleryDirName);
    } catch (err, stack) {
      logger.e('创建目录失败', error: err, stackTrace: stack);
      showToast('create Directory error, $err');
      return;
    }

    logger.d('downloadPath:$dirPath');

    // 登记主任务表
    final GalleryTask galleryTask = GalleryTask(
      gid: gid ?? gid0,
      token: token ?? token0,
      url: url,
      title: title,
      fileCount: fileCount,
      dirPath: dirPath,
      status: TaskStatus.enqueued.value,
      addTime: DateTime.now().millisecondsSinceEpoch,
      coverUrl: coverUrl,
      rating: rating,
      category: category,
      uploader: uploader,
      downloadOrigImage: downloadOri,
      showKey: showKey,
    );

    logger.d('add NewTask ${galleryTask.toString()}');
    await isarHelper.putGalleryTaskIsolate(galleryTask, replaceOnConflict: false);
    dState.beginDownloadRound(galleryTask.gid);
    dState.galleryTaskMap[galleryTask.gid] = galleryTask;
    showToast('${galleryTask.gid} Download task start');

    // 使用_addGalleryTask添加到槽位管理器
    _addGalleryTask(
      galleryTask,
      groupCount: Get.find<GalleryPageController>(tag: pageCtrlTag)
          .gState
          .firstPageImage
          .length,
    );
  }

  /// 下载明细已提交。收尾失败时保留明细，继续下载时只需重试收尾。
  Future<GalleryTask?> galleryTaskComplete(int gid) async {
    final current = dState.galleryTaskMap[gid];
    dState.clearDownloadRound(gid);
    final GalleryTask? task;
    try {
      task = await taskManager.galleryTaskComplete(
        gid,
        cancelTimerCallback: _cancelDownloadStateChkTimer,
      );
    } catch (error) {
      if (current != null && identical(dState.galleryTaskMap[gid], current)) {
        logger.e('下载收尾失败: ${error.runtimeType}');
        await _pauseAfterFailure(gid, '保存下载记录失败，请继续下载');
      }
      return null;
    }
    if (task != null && identical(dState.galleryTaskMap[gid], task)) {
      await gallerySlotManager.onGalleryStatusChanged(gid, TaskStatus.complete);
      _updateDownloadView(['DownloadGalleryItem_$gid']);
    }
    return task;
  }

  Future<void> _pauseAfterFailure(int gid, String message) async {
    final token = dState.cancelTokenMap[gid];
    dState.errInfoMap[gid] = message;
    try {
      await taskManager.galleryTaskPaused(
        gid,
        cancelTimerCallback: _cancelDownloadStateChkTimer,
      );
    } catch (error) {
      // 暂停先更新内存，即使数据库持续不可用也必须释放槽位。
      logger.e('保存暂停状态失败: ${error.runtimeType}');
    } finally {
      if (dState.cancelTokenMap[gid] == token &&
          dState.galleryTaskMap[gid]?.status == TaskStatus.paused.value) {
        await gallerySlotManager.onGalleryStatusChanged(gid, TaskStatus.paused);
        _updateDownloadView(['DownloadGalleryItem_$gid']);
      }
    }
  }

  /// 暂停任务
  Future<GalleryTask?> galleryTaskPaused(int gid, {bool silent = false}) async {
    logger.d('画廊任务暂停: gid=$gid, silent=$silent');
    final task = await taskManager.galleryTaskPaused(
      gid,
      silent: silent,
      cancelTimerCallback: _cancelDownloadStateChkTimer,
    );
    if (!silent) {
      _updateDownloadView(['DownloadGalleryItem_$gid']);
    }

    // 通知槽位管理器状态变化
    logger.d('通知槽位管理器画廊任务暂停: gid=$gid');
    await gallerySlotManager.onGalleryStatusChanged(gid, TaskStatus.paused);
    logger.d('槽位管理器处理完成: gid=$gid');

    return task;
  }

  /// 用户手动继续时重新获得三次补下机会。
  Future<void> galleryTaskResume(int gid) {
    dState.beginDownloadRound(gid);
    return _resumeGalleryTask(gid);
  }

  Future<void> _resumeGalleryTask(int gid) async {
    logger.d('画廊任务恢复: gid=$gid');
    _clearErrInfo(gid);

    // 先标记为enqueued，确保槽位管理器能正确处理此任务
    await galleryTaskUpdateStatus(gid, TaskStatus.enqueued);

    // 恢复任务，addGalleryTask会将任务添加到槽位管理器
    await taskManager.galleryTaskResume(
      gid,
      addGalleryTaskCallback: _addGalleryTask,
    );

    // 注意：现在不再直接通知槽位管理器状态为running
    // 由槽位管理器自己管理状态变更，在合适的时候启动任务
    logger.d('恢复任务完成: gid=$gid');
  }

  /// 重下任务
  Future<void> galleryTaskRestart(int gid) async {
    loggerSimple.d('重启任务开始: gid=$gid');

    // 先尝试暂停正在进行的任务（如果有）
    // 这将取消现有下载和计时器
    if (gallerySlotManager.isGalleryWaiting(gid) ||
        dState.galleryTaskMap[gid]?.status == TaskStatus.running.value) {
      loggerSimple.d('先暂停当前运行中的任务: gid=$gid');
      await galleryTaskPaused(gid, silent: true);
    }

    // 取消特定任务的所有网络请求
    if (dState.cancelTokenMap.containsKey(gid) &&
        !(dState.cancelTokenMap[gid]?.isCancelled ?? true)) {
      loggerSimple.d('取消现有下载请求: gid=$gid');
      dState.cancelTokenMap[gid]?.cancel();
    }

    // 取消该任务的计时器
    _cancelDownloadStateChkTimer(gid);

    dState.beginDownloadRound(gid);
    _clearErrInfo(gid);

    // 调用taskManager执行任务重启
    loggerSimple.d('执行任务重启: gid=$gid');
    await taskManager.galleryTaskRestart(
      gid,
      addGalleryTaskCallback: _addGalleryTask,
    );

    loggerSimple.d('重启任务完成: gid=$gid');
  }

  /// 更新任务进度
  GalleryTask? galleryTaskUpdate(
    int gid, {
    int? countComplete,
    String? coverImg,
  }) {
    return taskManager.galleryTaskUpdate(
      gid,
      countComplete: countComplete,
      coverImg: coverImg,
    );
  }

  /// 更新任务状态
  Future<GalleryTask?> galleryTaskUpdateStatus(
    int gid,
    TaskStatus status,
  ) async {
    logger.d('更新任务状态: gid=$gid, 新状态=$status (${status.value})');

    // 获取当前任务状态和信息用于记录
    GalleryTask? oldTask = dState.galleryTaskMap[gid];
    int? oldStatus = oldTask?.status;
    logger.d('当前任务: gid=$gid, 旧状态=$oldStatus, 任务=${oldTask?.title}');

    // 通过taskManager更新状态
    final task = await taskManager.galleryTaskUpdateStatus(gid, status);

    logger.d('状态更新完成: gid=$gid, 任务=${task?.title}, 新状态=${task?.status}');
    return task;
  }

  /// 根据gid获取任务
  Future<List<GalleryImageTask>> getImageTasks(int gid) async {
    final task = dState.galleryTaskMap[gid];
    if (task == null || task.status != TaskStatus.complete.value) {
      return [];
    }
    final List<GalleryImageTask> rows;
    final Set<int> pages;
    try {
      rows = await storageAdapter.readImageTasks(gid);
      pages = await _verifiedPages(task, rows,
          stopped: () => !identical(dState.galleryTaskMap[gid], task));
    } catch (error) {
      if (identical(dState.galleryTaskMap[gid], task)) {
        logger.w('下载记录读取失败: ${error.runtimeType}');
        _updateErrInfo(gid, '无法读取下载记录，请检查目录及权限');
      }
      return [];
    }
    if (!identical(dState.galleryTaskMap[gid], task)) {
      return [];
    }

    // Keep good pages and let the user resume only the missing or broken ones.
    if (pages.isEmpty || pages.length != task.fileCount) {
      galleryTaskUpdate(gid, countComplete: pages.length,
          coverImg: pages.contains(1) ? task.coverImage : null);
      await galleryTaskUpdateStatus(gid, TaskStatus.paused);
      if (dState.galleryTaskMap[gid]?.status == TaskStatus.paused.value) {
        _updateErrInfo(gid, '下载记录不完整，请继续下载');
      }
      return [];
    }
    if (dState.errInfoMap.containsKey(gid)) {
      _clearErrInfo(gid);
    }
    return rows.where((row) => pages.contains(row.ser)).toList();
  }

  /// 移除任务
  Future<void> removeDownloadGalleryTask({
    required int gid,
    bool shouldDeleteContent = true,
  }) async {
    final pending = _deletions[gid];
    if (pending != null) {
      return pending;
    }
    final deletion = _removeGallery(gid, shouldDeleteContent);
    _deletions[gid] = deletion;
    try {
      await deletion;
    } finally {
      _deletions.remove(gid);
    }
  }

  Future<void> _removeGallery(int gid, bool shouldDeleteContent) async {
    _cancelDownloadStateChkTimer(gid);
    dState.clearDownloadRound(gid);

    dState.taskCancelTokens.remove(gid);
    dState.cancelTokenMap.remove(gid)?.cancel();
    dState.errInfoMap.remove(gid);
    await gallerySlotManager.onGalleryStatusChanged(gid, TaskStatus.paused);
    await taskManager.removeDownloadGalleryTask(
      gid: gid,
      shouldDeleteContent: shouldDeleteContent,
    );
  }

  void _addAllImages(int gid, List<GalleryImage> galleryImages) {
    for (final GalleryImage image in galleryImages) {
      final int? index = dState.downloadMap[gid]
          ?.indexWhere((GalleryImage e) => e.ser == image.ser);
      if (index != null && index != -1) {
        dState.downloadMap[gid]?[index] = image;
      } else {
        dState.downloadMap[gid]?.add(image);
      }
    }
  }

  // 添加任务队列
  void _addGalleryTask(
    GalleryTask galleryTask, {
    int? groupCount,
    List<GalleryImage>? images,
  }) {
    logger.d('添加画廊任务: gid=${galleryTask.gid}, 标题=${galleryTask.title}');
    dState.quickRestartCounts.putIfAbsent(galleryTask.gid, () => 0);
    dState.taskCancelTokens[galleryTask.gid] = TaskCancelToken();
    final showKey = galleryTask.showKey;
    if (showKey != null) {
      _updateShowKey(galleryTask.gid, showKey);
    }

    // 使用槽位管理器添加任务，保存 groupCount 和 images 信息
    dState.galleryTaskExtraInfo[galleryTask.gid] = {
      'groupCount': groupCount,
      'images': images,
    };
    loggerSimple.d('将任务交给槽位管理器: gid=${galleryTask.gid}');
    gallerySlotManager.addGalleryTask(galleryTask);
    loggerSimple.d('槽位管理器处理完成: gid=${galleryTask.gid}');
  }

  // 启动画廊下载
  void _startGalleryDownload(GalleryTask galleryTask) {
    loggerSimple.d('槽位管理器请求启动画廊下载: gid=${galleryTask.gid}');
    final extraInfo = dState.galleryTaskExtraInfo[galleryTask.gid];
    final int? groupCount = extraInfo?['groupCount'] as int?;
    final List<GalleryImage>? images =
        extraInfo?['images'] as List<GalleryImage>?;

    loggerSimple.d(
        '准备添加任务到队列: gid=${galleryTask.gid}, fileCount=${galleryTask.fileCount}, groupCount=$groupCount}');
    final round = dState.taskCancelTokens[galleryTask.gid];
    dState.queueTask.add(
      ({name}) {
        if (round != dState.taskCancelTokens[galleryTask.gid] ||
            round?.isCancelled == true) {
          return;
        }
        logger.d('队列执行任务: $name, gid=${galleryTask.gid}');
        _startImageTask(
          galleryTask: galleryTask,
          groupCount: groupCount,
          images: images,
        );
        logger.d('_startImageTask执行完成: gid=${galleryTask.gid}');
      },
      taskName: '${galleryTask.gid}',
    );
    logger.d('任务已添加到队列: gid=${galleryTask.gid}');
  }

  // 取消下载任务定时器
  void _cancelDownloadStateChkTimer([int? gid]) {
    downloadMonitor.cancelDownloadStateChkTimer(gid: gid);
  }

  Future<void> checkSafPath(
      {String? uri, bool saveDownloadPath = false}) async {
    await pathManager.checkSafPath(
        uri: uri, saveDownloadPath: saveDownloadPath);
  }

  /// 获取下载路径
  Future<String> _getGalleryDownloadPath({String dirName = ''}) async {
    return pathManager.getGalleryDownloadPath(dirName: dirName);
  }

  GalleryImage? _getImageObj(int gid, int ser) {
    logger.d('获取图片对象: gid=$gid, ser=$ser');
    logger.t(
        'downloadMap: ${dState.downloadMap[gid]?.map((e) => e.ser).join(',')}');
    return dState.downloadMap[gid]
        ?.firstWhereOrNull((element) => element.ser == ser);
  }

  int _initDownloadMapByGid(int gid, {List<GalleryImage>? images}) {
    dState.downloadMap[gid] = images ?? [];
    return dState.downloadMap[gid]?.length ?? 0;
  }

  // 根据gid初始化下载任务计时器
  @visibleForTesting
  void initDownloadStateChkTimer(int gid) {
    logger.d('初始化下载计时器: gid=$gid');

    // 直接提供回调函数，取代download_monitor内部默认实现
    // 这样可以避免重复调用checkDownloadStall和updateDownloadSpeed
    downloadMonitor.initDownloadStateChkTimer(
      gid,
      onTimerCallback: (int gid, Timer timer) {
        final task = dState.galleryTaskMap[gid];
        if (task != null && task.fileCount == task.completCount) {
          galleryTaskComplete(gid);
          return;
        }

        if (dState.galleryTaskMap[gid]?.status == TaskStatus.running.value) {
          // 更新下载速度显示
          downloadMonitor.updateDownloadSpeed(
            gid,
            maxCount: kMaxCount,
            periodSeconds: kPeriodSeconds,
          );

          // 等待共享图片槽位的时间不算网络停滞。
          final current = dState.cancelTokenMap[gid];
          if (current != null && dState.imageScheduler.waitingForSlot(current)) {
            dState.noSpeed[gid] = 0;
            _updateDownloadView(['DownloadGalleryItem_$gid']);
            return;
          }
          downloadMonitor.checkDownloadStall(
            gid,
            checkMaxCount: kCheckMaxCount,
            periodSeconds: kPeriodSeconds,
            onRetryNeededCallback: (int gid) {
              logger.d('检测到下载停滞，正在重试 gid:$gid, 时间:${DateTime.now()}');

              final token = dState.cancelTokenMap[gid];
              if (token != null) {
                _resumeAutomatically(gid, token, stalled: true);
              }
            },
          );

          // 更新UI
          _updateDownloadView(['DownloadGalleryItem_$gid']);
        }
      },
    );
  }

  // 初始化任务列表
  Future<void> initGalleryTasks() async {
    loggerSimple.d('开始初始化任务列表');

    await taskManager.initGalleryTasks(
      addGalleryTaskCallback: _addGalleryTask,
      downloadTaskMigrationCallback: downloadTaskMigration,
    );

    // 额外处理：找出所有应该继续的任务（已入队或运行中）
    final List<GalleryTask> tasksToResume = dState.galleryTasks
        .where((task) =>
            task.status == TaskStatus.enqueued.value ||
            task.status == TaskStatus.running.value)
        .toList();

    loggerSimple.d('找到需要继续的任务: ${tasksToResume.length}个');

    // 确保槽位管理器有这些任务的记录
    for (final task in tasksToResume) {
      loggerSimple.d('检查任务: gid=${task.gid}, 状态=${task.status}');
      if (!gallerySlotManager.isGalleryActive(task.gid) &&
          !gallerySlotManager.isGalleryWaiting(task.gid)) {
        loggerSimple.d('重新添加任务到槽位管理器: gid=${task.gid}');
        _addGalleryTask(task);
      } else {
        loggerSimple.d('任务已在槽位管理器中: gid=${task.gid}');
      }
    }

    loggerSimple.d('任务初始化完成');
  }

  Future<void> downloadTaskMigration() async {
    final isMigrationed = hiveHelper.getDownloadTaskMigration();
    logger.t('downloadTaskMigration $isMigrationed');
    if (!isMigrationed) {
      logger.d('start download task Migration');
      try {
        await restoreGalleryTasks();
      } catch (error) {
        // Keep existing tasks usable and retry migration after reauthorization.
        return;
      }
      hiveHelper.setDownloadTaskMigration(true);
    }
  }

  Future<List<GalleryTaskBackup>> snapshotGalleryTasks() async {
    final entries = <GalleryTaskBackup>[];
    for (final task in await isarHelper.findAllGalleryTasks()) {
      final images = await isarHelper.findImageTaskAllByGid(task.gid);
      entries.add(GalleryTaskBackup(task, {
        for (final image in images)
          if (image.status == TaskStatus.complete.value && image.filePath != null)
            image.ser: image.filePath!,
      }));
    }
    return entries;
  }

  Future<int> importGalleryTasks(List<GalleryTaskBackup> entries) async {
    final pending = <(GalleryTask, List<GalleryImageTask>)>[];
    for (final entry in entries) {
      final task = entry.task;
      await _deletions[task.gid];
      if (dState.galleryTaskMap.containsKey(task.gid) ||
          await isarHelper.findGalleryTaskByGid(task.gid) != null) {
        continue;
      }
      final directory = await _getGalleryDownloadPath(
        dirName: galleryDirectoryName(task.gid, task.title),
      );
      pending.add(await entry.reconcile(directory));
    }
    final added = await isarHelper.restoreMissingGalleryDownloads(pending);
    for (final task in added) {
      dState.galleryTaskMap.putIfAbsent(task.gid, () => task);
    }
    if (added.isNotEmpty) {
      _updateDownloadView();
    }
    return added.length;
  }

  Future<void> restoreGalleryTasks({bool init = false}) async {
    try {
      await taskManager.restoreGalleryTasks(
        init: init,
        getDownloadPathCallback: _getGalleryDownloadPath,
        restoreTasksWithPathCallback: restoreGalleryTasksWithPath,
        restoreTasksWithSAFCallback: (String root) async {
          if (init) {
            await checkSafPath(uri: root);
          }
          await storageAdapter.restoreGalleryTasksWithSAF(root);
        },
        onInitCallback: _refreshRestoredTasks,
      );
    } catch (error) {
      logger.e('恢复下载失败: ${error.runtimeType}');
      if (!init) {
        rethrow;
      }
      showToast('恢复失败，请检查下载目录及读写权限');
    }
  }

  Future<void> _refreshRestoredTasks() async {
    final tasks = await isarHelper.findAllGalleryTasksIsolate();
    for (final task in tasks) {
      dState.galleryTaskMap.putIfAbsent(task.gid, () => task);
    }
    _updateDownloadView();
  }

  // 从当前下载目录恢复下载列表数据
  Future<void> restoreGalleryTasksWithPath(String currentDownloadPath) async {
    await storageAdapter.restoreGalleryTasksWithPath(
      currentDownloadPath,
      _loadInfoFile,
    );
  }

  Future<void> _loadInfoFile(File infoFile, String dirPath) async {
    await storageAdapter.loadInfoFile(infoFile, dirPath);
  }

  Future<void> rebuildGalleryTasks() async {
    final tasks = await isarHelper.findAllGalleryTasksIsolate();

    for (final task in tasks) {
      final current = dState.galleryTaskMap[task.gid];
      if (task.coverImage == null) {
        await isarHelper.updateGalleryTaskCover(task.gid);
      }
      await withGalleryDirectory(task.realDirPath ?? '', () async {
        if (current != null && identical(dState.galleryTaskMap[task.gid], current)) {
          await storageAdapter.writeTaskInfoFile(task);
        }
      });
    }
  }

  void _updateShowKey(
    int gid,
    String showKey, {
    bool updateDB = false,
  }) {
    logger.t('update showKey $gid $showKey');
    dState.showKeyMap[gid] = showKey;
    if (!(dState.showKeyCompleteMap[gid]?.isCompleted ?? false)) {
      dState.showKeyCompleteMap[gid]?.complete(true);
    }
    if (updateDB) {
      // 如果直接操作数据库更新，不更新 map 数据，会导致后续状态更新时，直接将 map 中的 task 写入数据库，导致 showKey 丢失
      // 所以这里需要更新 map 数据 ， 数据库的更新由后续状态更新时，自动更新
      // TODO(3003n): 优化状态更新时，任务表的更新逻辑
      final task = dState.galleryTaskMap[gid];
      if (task != null) {
        dState.galleryTaskMap[gid] = task.copyWith(showKey: showKey);
      }
    }
  }

  /// 开始下载
  Future<void> _startImageTask({
    required GalleryTask galleryTask,
    int? groupCount,
    List<GalleryImage>? images,
  }) async {
    logger.d(
        '开始下载任务: gid=${galleryTask.gid}, 标题=${galleryTask.title}, 状态=${galleryTask.status}');

    final gid = galleryTask.gid;
    final status = dState.galleryTaskMap[gid]?.status;
    if (status != TaskStatus.enqueued.value &&
        status != TaskStatus.running.value) {
      return;
    }
    dState.cancelTokenMap[gid]?.cancel();
    final cancelToken = CancelToken();
    dState.cancelTokenMap[gid] = cancelToken;

    try {
      await _scheduleImages(galleryTask, cancelToken, groupCount, images);
    } catch (error) {
      if (cancelToken.isCancelled) {
        return;
      }
      final limit = downloadLimitCode(error);
      if (limit != null) {
        await pauseForDownloadLimit(gid, limit);
      } else {
        logger.e('初始化下载失败: ${error.runtimeType}');
        await _pauseAfterFailure(gid, '加载下载任务失败，请继续下载');
      }
    }
  }

  Future<void> _scheduleImages(
    GalleryTask galleryTask,
    CancelToken cancelToken,
    int? groupCount,
    List<GalleryImage>? images,
  ) async {
    final gid = galleryTask.gid;
    // 只保留可读取的完成页。取消或重下后丢弃本轮异步检查结果。
    final rows = await storageAdapter.readImageTasks(gid);
    if (cancelToken.isCancelled) {
      return;
    }
    final bySer = {for (final row in rows) row.ser: row};
    final completed = await _verifiedPages(galleryTask, rows,
        stopped: () => cancelToken.isCancelled);
    if (cancelToken.isCancelled) {
      return;
    }
    galleryTaskUpdate(gid, countComplete: completed.length,
        coverImg: completed.contains(1) ? bySer[1]?.filePath : null);
    _clearErrInfo(gid, updateView: false);
    if (completed.isNotEmpty && completed.length == galleryTask.fileCount) {
      await galleryTaskComplete(gid);
      return;
    }
    _initDownloadMapByGid(gid, images: images);
    await galleryTaskUpdateStatus(gid, TaskStatus.running);
    if (cancelToken.isCancelled) {
      return;
    }
    initDownloadStateChkTimer(gid);
    _updateDownloadView(['DownloadGalleryItem_$gid']);

    final realDirPath = galleryTask.realDirPath;
    if (realDirPath == null) {
      logger.e('下载路径为空: gid=${galleryTask.gid}');
      return;
    }

    final String downloadParentPath = realDirPath;
    logger.d('下载父目录: gid=${galleryTask.gid}, path=$downloadParentPath');

    final maxCompleteSer = completed.isEmpty ? 0 : completed.reduce(max);

    // 循环进行下载图片
    logger.d('开始循环下载: gid=${galleryTask.gid}, 文件总数=${galleryTask.fileCount}');
    bool hasScheduledImage = false;
    bool waitForShowKey = true;
    // 本轮还没结束的图片任务数，初始 1 是调度循环自身的占位，循环结束时释放。
    // 归零时说明本轮全部结束，如果还有没下完的图片就尽快补下
    int pendingInRun = 1;
    void releasePending() {
      pendingInRun--;
      if (pendingInRun <= 0) {
        onImageRunDrained(galleryTask.gid, cancelToken);
      }
    }

    for (int index = 0; index < galleryTask.fileCount; index++) {
      final itemSer = index + 1;

      final oriImageTask = bySer[itemSer];
      if (completed.contains(itemSer)) {
        logger.t('图片已完成，跳过: gid=${galleryTask.gid}, ser=$itemSer');
        continue;
      }

      logger.t(
          '准备下载图片: gid=${galleryTask.gid}, ser=$itemSer/${galleryTask.fileCount}');

      if (groupCount == null || groupCount < 1) {
        logger.d('获取首页图片数量: gid=${galleryTask.gid}, url=${galleryTask.url}');
        groupCount = await imageProcessor.fetchFirstPageCount(
          galleryTask.url!,
          cancelToken: cancelToken,
        );
        logger.d('获取首页图片数量结果: gid=${galleryTask.gid}, fileCount=$groupCount');
      }

      final showKey = dState.showKeyMap[galleryTask.gid];

      // 只有本轮已经调度过图片任务时，才有可能拿到 showKey；否则（例如前面的图片
      // 都已完成被跳过）等待永远不会结束，任务会一直卡在 0 速度。
      // showKey 为空时 fetchImageInfoByApi 会退回解析 html，所以超时后直接继续即可。
      if (index > 0 && showKey == null && hasScheduledImage && waitForShowKey) {
        logger.d('等待showKey: gid=${galleryTask.gid}, index=$index');
        dState.showKeyCompleteMap[galleryTask.gid] = Completer<bool>.sync();
        final gotShowKey = await dState
            .showKeyCompleteMap[galleryTask.gid]?.future
            .timeout(kShowKeyWaitTimeout, onTimeout: () => false);
        if (gotShowKey != true) {
          logger.w('等待showKey超时，不再等待: gid=${galleryTask.gid}, index=$index');
          traceDownloadRetry('showKey-timeout');
          waitForShowKey = false;
        }
        logger.d(
            '获取到showKey: gid=${galleryTask.gid}, showKey=${dState.showKeyMap[galleryTask.gid]}');
      }

      // 等待期间任务可能已被暂停/重试，旧的循环不应再继续调度
      if (cancelToken.isCancelled) {
        logger.d('任务已取消，停止调度: gid=${galleryTask.gid}, index=$index');
        return;
      }

      hasScheduledImage = true;
      pendingInRun++;
      dState.imageScheduler.schedule(cancelToken, () async {
        try {
          await downloadImageWithRetry(
            galleryTask: galleryTask,
            itemSer: itemSer,
            oriImageTask: oriImageTask,
            groupCount: groupCount!,
            maxCompleteSer: maxCompleteSer,
            completed: completed,
            downloadParentPath: downloadParentPath,
            cancelToken: cancelToken,
          );
        } finally {
          releasePending();
        }
      });
    }
    logger.d('所有图片任务已加入队列: gid=${galleryTask.gid}');
    releasePending();
  }

  /// 下载单张图片，失败时就地重试并换源
  @visibleForTesting
  Future<void> downloadImageWithRetry({
    required GalleryTask galleryTask,
    required int itemSer,
    required GalleryImageTask? oriImageTask,
    required int groupCount,
    required int maxCompleteSer,
    required Set<int> completed,
    required String downloadParentPath,
    required CancelToken cancelToken,
  }) async {
    logger.d('开始处理图片任务: gid=${galleryTask.gid}, ser=$itemSer');
    final int maxSer = galleryTask.fileCount + 1;
    final bool firstReDownload = itemSer > 1 && itemSer < maxCompleteSer + 2;

    // 单张图片失败时就地重试（退避等待），不再依赖整本画廊暂停/恢复
    for (int attempt = 0;; attempt++) {
      if (cancelToken.isCancelled) {
        return;
      }
      // 每次单图尝试都有自己的停滞窗口。退避结束后不要沿用上一请求的零速时间。
      dState.noSpeed[galleryTask.gid] = 0;
      try {
        final GalleryImage? preImage =
            await imageProcessor.checkAndGetImageList(
          galleryTask.gid,
          itemSer,
          galleryTask.fileCount,
          groupCount,
          galleryTask.url,
          cancelToken: cancelToken,
          addAllImagesCallback: _addAllImages,
          getImageObjCallback: _getImageObj,
        );

        if (cancelToken.isCancelled) {
          return;
        }
        if (preImage == null) {
          logger.e('获取图片信息失败: gid=${galleryTask.gid}, ser=$itemSer');
          return;
        }

        logger.t(
            '开始下载图片: gid=${galleryTask.gid}, ser=$itemSer, attempt=$attempt, imageUrl=${preImage.imageUrl}');
        await imageProcessor.downloadImageFlow(
          preImage,
          oriImageTask,
          galleryTask.gid,
          downloadParentPath,
          maxSer,
          showKey: dState.showKeyMap[galleryTask.gid],
          downloadOrigImage: galleryTask.downloadOrigImage ?? false,
          cancelToken: cancelToken,
          // 重试时强制重新解析图片地址，多次失败后会自动换源
          reDownload: attempt > 0 || firstReDownload,
          onDownloadCompleteWithFileName: (fileName) async {
            final gid = galleryTask.gid;
            if (cancelToken.isCancelled || !completed.add(itemSer)) {
              return;
            }
            final task = galleryTaskUpdate(gid, countComplete: completed.length,
                coverImg: itemSer == 1 ? fileName : dState.galleryTaskMap[gid]?.coverImage);
            if (task == null) {
              return;
            }
            if (completed.length == task.fileCount) {
              await galleryTaskComplete(gid);
            } else {
              await isarHelper.putGalleryTask(task);
              _updateDownloadView(['DownloadGalleryItem_$gid']);
            }
          },
          putImageTaskCallback: (gid, image, file, status) async {
            if (!cancelToken.isCancelled) {
              await _putImageTask(gid, image, file, status);
            }
          },
        );
        logger.t('下载图片完成: gid=${galleryTask.gid}, ser=$itemSer');
        return;
      } catch (e) {
        if (cancelToken.isCancelled ||
            e is CancelException ||
            (e is DioException && CancelToken.isCancel(e))) {
          logger.t('下载图片取消: gid=${galleryTask.gid}, ser=$itemSer');
          return;
        }

        // 单次失败只记警告，重试次数用尽时才记错误
        logger.w(
            '下载图片失败: gid=${galleryTask.gid}, ser=$itemSer, attempt=$attempt, error=$e');

        final limit = downloadLimitCode(e);
        if (limit != null) {
          await pauseForDownloadLimit(galleryTask.gid, limit);
          return;
        }

        // 请求已返回，给退避或最后的缺页检查留出时间。实际速度仍只统计字节。
        dState.noSpeed[galleryTask.gid] = 0;
        if (attempt >= kMaxImageRetries) {
          logger.e(
              '图片重试次数用尽: gid=${galleryTask.gid}, ser=$itemSer, attempts=${attempt + 1}, error=$e');
          return;
        }

        // 图片节点连不上（握手失败、连接被重置、超时）时，等待没有意义，立即换源；
        // 其他错误按 2、4、8、16 秒退避
        traceDownloadRetry('image-retry', attempt + 1);
        final delay = _isNodeConnectionError(e)
            ? kNodeErrorRetryDelay
            : kImageRetryBaseDelay * (1 << attempt);
        logger.w(
            '${delay.inMilliseconds}ms 后重试: gid=${galleryTask.gid}, ser=$itemSer, attempt=${attempt + 1}/$kMaxImageRetries');
        await Future.any<void>([
          Future<void>.delayed(delay),
          cancelToken.whenCancel.then<void>((_) {}),
        ]);
        if (cancelToken.isCancelled) {
          return;
        }
      }
    }
  }

  /// 是否是图片节点层面的连接错误（换一个节点通常就能解决）
  bool _isNodeConnectionError(Object e) {
    if (e is DioException) {
      switch (e.type) {
        case DioExceptionType.connectionError:
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.receiveTimeout:
          return true;
        default:
          final inner = e.error;
          return inner is SocketException ||
              inner is TlsException ||
              inner is TimeoutException;
      }
    }
    return e is SocketException || e is TlsException || e is TimeoutException;
  }

  /// 本轮图片任务全部结束后调用：如果还有图片没下完，稍等片刻后重新开始本画廊，
  /// 把失败的图片补下，而不是等停滞检测（约 40 秒无速度）兜底
  @visibleForTesting
  void onImageRunDrained(int gid, CancelToken cancelToken) {
    if (cancelToken.isCancelled) {
      return;
    }
    // 所有完成回调已结束，保留自动补下前的退避时间。
    Future<void>.delayed(kQuickRestartDelay, () async {
      if (cancelToken.isCancelled || dState.cancelTokenMap[gid] != cancelToken) {
        return;
      }
      await _resumeAutomatically(gid, cancelToken);
    });
  }

  Future<void> _resumeAutomatically(int gid, CancelToken token,
      {bool stalled = false}) async {
    if (dState.cancelTokenMap[gid] != token || token.isCancelled) {
      return;
    }
    final task = dState.galleryTaskMap[gid];
    if (task == null || task.status != TaskStatus.running.value) {
      return;
    }
    final missing = task.fileCount - (task.completCount ?? 0);
    if (missing <= 0) {
      return;
    }
    // 停滞与缺页共用本轮预算。只有用户主动继续或重下才重新计数。
    if (!dState.tryQuickRestart(gid)) {
      traceDownloadRetry('paused-at-limit', kMaxQuickRestarts);
      // 换源也下不了的图片（常见于这些图片只存在于当前网络连不上的节点上，
      // 换源只会在这几个节点之间来回切换），继续重试只会一直显示 0 速度。
      // 暂停任务并显示缺页数，让出下载槽位，用户可稍后手动继续
      logger.e('本轮结束仍缺 $missing 张，自动补下次数已用完，暂停任务: gid=$gid');
      await galleryTaskPaused(gid);
      if (dState.cancelTokenMap[gid] == token) {
        _updateErrInfo(gid, '缺 $missing 张，自动重试已用完');
      }
      return;
    }
    logger.w(
        '仍缺 $missing 张，自动恢复(${dState.quickRestartCounts[gid]}/$kMaxQuickRestarts): gid=$gid');
    traceDownloadRetry(
        stalled ? 'stall' : 'quick-restart', dState.quickRestartCounts[gid]);
    await galleryTaskPaused(gid, silent: true);
    // 静默暂停会取消本轮请求。等待释放槽位期间，用户可能已删除或重启任务。
    if (dState.cancelTokenMap[gid] == token &&
        dState.galleryTaskMap[gid]?.status == TaskStatus.running.value) {
      await _resumeGalleryTask(gid);
    }
  }

  void _updateErrInfo(int gid, String error) {
    dState.errInfoMap[gid] = error;
    _updateDownloadView(['DownloadGalleryItem_$gid']);
  }

  void _clearErrInfo(int gid, {bool updateView = true}) {
    dState.errInfoMap.remove(gid);
    if (updateView) {
      _updateDownloadView(['DownloadGalleryItem_$gid']);
    }
  }

  void _updateDownloadView([List<Object>? ids]) {
    if (Get.isRegistered<DownloadViewController>()) {
      Get.find<DownloadViewController>().update(ids);
    }
  }

  Future<Set<int>> _verifiedPages(
    GalleryTask task,
    List<GalleryImageTask> rows, {
    required bool Function() stopped,
  }) async {
    final pages = completedPages(rows, task.fileCount);
    final directory = task.realDirPath;
    if (directory == null || directory.isEmpty || stopped()) {
      return {};
    }
    final documents = storageAdapter.documents;
    if (directory.isContentUri && !await documents.hasGrant(Uri.parse(directory))) {
      throw const FileSystemException('Missing gallery tree permission');
    }
    for (final row in rows) {
      if (stopped()) {
        return {};
      }
      if (!pages.contains(row.ser)) {
        continue;
      }
      final name = row.filePath;
      if (name == null ||
          !await isReadableGalleryPage(directory, name, documents: documents)) {
        pages.remove(row.ser);
      }
    }
    return pages;
  }

  @visibleForTesting
  static Set<int> completedPages(List<GalleryImageTask> rows, int total) => {
    for (final row in rows)
      if (row.ser > 0 && row.ser <= total &&
          row.status == TaskStatus.complete.value &&
          (row.filePath?.isNotEmpty ?? false))
        row.ser,
  };

  Future<void> _putImageTask(
    int gid,
    GalleryImage image,
    String? fileName,
    int? status,
  ) async {
    await isarHelper.putImageTask(GalleryImageTask(
      gid: gid,
      token: image.token ?? '',
      href: image.href,
      ser: image.ser,
      imageUrl: image.imageUrl,
      sourceId: image.sourceId,
      filePath: fileName,
      status: status,
    ));
  }

  @visibleForTesting
  static int? downloadLimitCode(Object error) {
    if (error is Image509Exception ||
        (error is EhError && error.type == EhErrorType.image509)) {
      return 509;
    }
    final code = switch (error) {
      DioException e => e.response?.statusCode,
      BadRequestException e => e.code,
      BadServiceException e => e.code,
      _ => null,
    };
    return code == 429 || code == 509 ? code : null;
  }

  /// 在第一次 await 之前清空画廊队列并取消所有活动轮次。
  /// 批量暂停不能逐个释放槽位，否则等待中的画廊会被提前激活。
  @visibleForTesting
  Future<void> pauseForDownloadLimit(int gid, int code) async {
    final affected = dState.galleryTasks.where((task) =>
        task.status == TaskStatus.running.value ||
        task.status == TaskStatus.enqueued.value).toList();
    gallerySlotManager.resetState();
    for (final task in affected) {
      dState.cancelTokenMap[task.gid]?.cancel();
      _cancelDownloadStateChkTimer(task.gid);
    }
    dState.errInfoMap[gid] = '$code';
    final saves = affected.map((task) async {
      try {
        await taskManager.galleryTaskUpdateStatus(task.gid, TaskStatus.paused);
      } catch (error) {
        logger.e('保存限流暂停状态失败: ${error.runtimeType}');
      }
    }).toList();
    _updateDownloadView();
    if (Get.context != null) {
      if (code == 509) {
        show509Toast();
      } else {
        show429Toast();
      }
    }
    await Future.wait(saves);
  }

  /// 设置同时下载的画廊数
  void setConcurrentGalleries(int count) {
    logger
        .d('请求设置同时下载画廊数: $count, 当前值: ${ehSettingService.concurrentGalleries}');

    if (count > 0 && count <= 5) {
      final int oldValue = ehSettingService.concurrentGalleries;
      ehSettingService.concurrentGalleries = count;
      logger.d('设置同时下载画廊数成功: $oldValue -> $count');

      logger.d('更新槽位管理器最大并发数: $count');
      gallerySlotManager.setMaxConcurrentGalleries(count);
      logger.d(
          '槽位管理器更新完成, 当前活动画廊: ${gallerySlotManager.activeGalleriesCount}, 等待数: ${gallerySlotManager.waitingCount}');
    } else {
      logger.e('设置同时下载画廊数失败: 值超出范围(1-5): $count');
    }
  }

  /// 设置最大下载图片线程数
  void setMultiDownload(int count) {
    loggerSimple
        .d('请求设置最大下载图片线程数: $count, 当前值: ${ehSettingService.multiDownload}');

    if (count > 0 && (count <= 32 || EHConst.multiDownload.contains(count))) {
      final int oldValue = ehSettingService.multiDownload;
      ehSettingService.multiDownload = count;
      loggerSimple.d('设置最大下载图片线程数成功: $oldValue -> $count');

      dState.imageScheduler.concurrency = count;
    } else {
      logger.e('设置最大下载图片线程数失败: 值超出范围: $count');
    }
  }
}
