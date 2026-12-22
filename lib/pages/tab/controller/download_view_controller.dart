import 'dart:io';

import 'package:enum_to_string/enum_to_string.dart';
import 'package:eros_fe/common/controller/archiver_download_controller.dart';
import 'package:eros_fe/common/controller/download/gallery_export.dart';
import 'package:eros_fe/common/controller/download/gallery_task_backup.dart';
import 'package:eros_fe/common/controller/download_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/extension.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/pages/tab/view/download_page.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:eros_fe/utils/toast.dart';
import 'package:eros_fe/utils/utility.dart' show downloadStatusToInt;
import 'package:eros_fe/utils/vibrate.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as path;
import 'package:share_plus/share_plus.dart';

enum DownloadType {
  gallery,
  archiver,
}

enum TaskFileAction { share, export, import }

const String idDownloadArchiverView = 'DownloadArchiverView';
const String idDownloadGalleryItem = 'DownloadGalleryItem';
const String idDownloadArchiverItem = 'DownloadArchiverItem';

const String viewTypeStoreKey = 'DownloadView.viewType';

class DownloadViewController extends GetxController {
  late final ArchiverDownloadController _archiverDownloadController;

  final DownloadController _downloadController = Get.find();

  final GlobalKey<AnimatedListState> animatedArchiverListKey =
      GlobalKey<AnimatedListState>();

  late String tabTag;

  final _viewType = DownloadType.gallery.obs;
  DownloadType get viewType => _viewType.value;
  set viewType(DownloadType val) => _viewType.value = val;

  @override
  void onInit() {
    super.onInit();
    if (GetPlatform.isMobile) {
      _archiverDownloadController = Get.find();
    }
    tabTag = EHRoutes.download;

    viewType = EnumToString.fromString(DownloadType.values,
            hiveHelper.getString(viewTypeStoreKey) ?? '') ??
        viewType;
    ever<DownloadType>(
        _viewType, (val) => hiveHelper.setString(viewTypeStoreKey, val.name));
  }

  List<DownloadType> pageList = <DownloadType>[
    DownloadType.gallery,
    DownloadType.archiver,
  ];

  List<DownloadArchiverTaskInfo> get archiverTasks =>
      _archiverDownloadController.archiverTaskMap.entries
          .map((e) => e.value)
          .toList()
          .reversed
          .toList();

  Map<int, GalleryTask> get galleryTaskMap =>
      _downloadController.dState.galleryTaskMap;

  List<GalleryTask> get galleryTasks => _downloadController.dState.galleryTasks;

  Map<int, String> get downloadSpeedMap =>
      _downloadController.dState.downloadSpeeds;

  Map<int, String> get errInfoMap => _downloadController.dState.errInfoMap;

  Future<List<GalleryImageTask>> getImageTasks(int gid) async {
    return await _downloadController.getImageTasks(gid);
  }

  // Archiver暂停任务
  Future<void> pauseArchiverDownload({required String? taskId}) async {
    if (taskId != null) {
      FlutterDownloader.pause(taskId: taskId);
    }
  }

  // Archiver取消任务
  Future<void> cancelArchiverDownload({required String? taskId}) async {
    if (taskId != null) {
      FlutterDownloader.cancel(taskId: taskId);
    }
  }

  // Archiver恢复任务
  Future<void> resumeArchiverDownload(int index) async {
    final String? oriTaskId = archiverTasks[index].taskId;
    final int? oriStatus = archiverTasks[index].status;

    String? newTaskId;
    if (oriStatus == downloadStatusToInt(DownloadTaskStatus.paused)) {
      newTaskId = await FlutterDownloader.resume(taskId: oriTaskId ?? '');
    } else if (oriStatus == downloadStatusToInt(DownloadTaskStatus.failed)) {
      newTaskId = await FlutterDownloader.retry(taskId: oriTaskId ?? '');
    }

    if (newTaskId == null) {
      return;
    }

    logger.d('oriTaskId $oriTaskId,  newTaskId $newTaskId');
    if (newTaskId.isNotEmpty && archiverTasks[index].tag != null) {
      _archiverDownloadController.archiverTaskMap[archiverTasks[index].tag!] =
          _archiverDownloadController
              .archiverTaskMap[archiverTasks[index].tag!]!
              .copyWith(taskId: newTaskId.oN);
    }
  }

  // Archiver 重试任务
  Future<void> retryArchiverDownload(int index) async {
    logger.d('Archiver重试任务');
    final oriTask = archiverTasks[index];
    final String? oriTaskId = oriTask.taskId;
    final int? oriStatus = archiverTasks[index].status;

    String? newTaskId;
    if (oriStatus == downloadStatusToInt(DownloadTaskStatus.paused)) {
      newTaskId = await FlutterDownloader.retry(taskId: oriTaskId ?? '');
    } else if (oriStatus == downloadStatusToInt(DownloadTaskStatus.failed)) {
      newTaskId = await FlutterDownloader.retry(taskId: oriTaskId ?? '');
    }

    if (newTaskId == null || newTaskId.isEmpty) {
      // await retryArchiverDownload(index);
      logger.d('url ${oriTask.gid} ${oriTask.url}');
      return;
    }

    logger.d('oriTaskId $oriTaskId, newTaskId $newTaskId');
    if (newTaskId.isNotEmpty && archiverTasks[index].tag != null) {
      _archiverDownloadController.archiverTaskMap[archiverTasks[index].tag!] =
          _archiverDownloadController
              .archiverTaskMap[archiverTasks[index].tag!]!
              .copyWith(taskId: newTaskId.oN);
    }
  }

  // Archiver移除任务
  void removeArchiverTask(
    int index, {
    bool shouldDeleteContent = true,
  }) {
    final String? oriTaskId = archiverTasks[index].taskId;
    final String? tag = archiverTasks[index].tag;

    animatedArchiverListKey.currentState?.removeItem(
        index,
        (context, animation) =>
            downloadArchiverDelItemBuilder(context, index, animation));

    _archiverDownloadController.removeTask(tag);
    FlutterDownloader.remove(
      taskId: oriTaskId ?? '',
      shouldDeleteContent: shouldDeleteContent,
    );
    update([idDownloadArchiverView]);
  }

  // 打开Archiver文件
  Future<void> openArchiverTaskFile(int index) async {
    final String? oriTaskId = archiverTasks[index].taskId;

    // final _result = await OpenFile.open('');
    FlutterDownloader.open(
      taskId: oriTaskId ?? '',
    );
  }

  // 导出Archiver文件
  Future<void> exportArchiverTaskFile(int index) async {
    final String? oriTaskId = archiverTasks[index].taskId;

    FlutterDownloader.open(
      taskId: oriTaskId ?? '',
    );
  }

  void removeGalleryTask(int gid, {bool shouldDeleteContent = true}) {
    _downloadController.removeDownloadGalleryTask(
      gid: gid,
      shouldDeleteContent: shouldDeleteContent,
    );
  }

  void animateArchiverListAddTask({int? index}) {
    animatedArchiverListKey.currentState
        ?.insertItem(index ?? archiverTasks.length - 1);
  }

  void onGalleryLongPress(BuildContext context, GalleryTask task) {
    vibrateUtil.medium();
    _showLongPressSheet(task: task, anchor: context);
  }

  void onArchiverLongPress(int index) {
    vibrateUtil.medium();
    _showLongPressSheet(archiveIndex: index);
  }

  /// 长按菜单
  Future<void> _showLongPressSheet({
    GalleryTask? task,
    int? archiveIndex,
    BuildContext? anchor,
  }) async {
    assert((task == null) != (archiveIndex == null));
    final BuildContext context = Get.context!;

    await showCupertinoModalPopup<void>(
        context: context,
        builder: (BuildContext context) {
          return CupertinoActionSheet(
            cancelButton: CupertinoActionSheetAction(
                onPressed: () {
                  Get.back();
                },
                child: Text(L10n.of(context).cancel)),
            actions: <Widget>[
              if (archiveIndex != null)
                CupertinoActionSheetAction(
                  onPressed: () {
                    Get.back();
                    openArchiverTaskFile(archiveIndex);
                  },
                  child: Text(
                    L10n.of(context).open_with_other_apps,
                  ),
                ),
              // gallery重新下载
              if (task != null)
                CupertinoActionSheetAction(
                  onPressed: () {
                    Get.back();
                    restartGalleryDownload(task.gid);
                  },
                  child: Text(
                    L10n.of(context).redownload,
                  ),
                ),
              // gallery导出
              if (task?.status == TaskStatus.complete.value)
                CupertinoActionSheetAction(
                  onPressed: () {
                    Get.back();
                    _showExportSheet(anchor!, task!);
                  },
                  child: Text(
                    L10n.of(context).export,
                  ),
                ),
              // 删除
              CupertinoActionSheetAction(
                onPressed: () {
                  Get.back();
                  _showDeleteSheet((deleteContent) {
                    if (task != null) {
                      removeGalleryTask(task.gid, shouldDeleteContent: deleteContent);
                    } else {
                      removeArchiverTask(archiveIndex!, shouldDeleteContent: deleteContent);
                    }
                  });
                },
                child: Text(
                  L10n.of(context).delete,
                  style: const TextStyle(color: CupertinoColors.destructiveRed),
                ),
              ),
            ],
          );
        });
  }

  Future<void> _showDeleteSheet(ValueChanged<bool> onDeleteTask) async {
    await showCupertinoModalPopup<void>(
        context: Get.overlayContext!,
        builder: (BuildContext context) {
          return CupertinoActionSheet(
            cancelButton: CupertinoActionSheetAction(
                onPressed: () {
                  Get.back();
                },
                child: Text(L10n.of(context).cancel)),
            actions: <Widget>[
              // 删除
              CupertinoActionSheetAction(
                onPressed: () {
                  Get.back();
                  onDeleteTask(false);
                },
                child: Text(
                  L10n.of(context).delete_task_only,
                  style: const TextStyle(color: CupertinoColors.destructiveRed),
                ),
              ),
              CupertinoActionSheetAction(
                onPressed: () {
                  Get.back();
                  onDeleteTask(true);
                },
                child: Text(
                  L10n.of(context).delete_task_and_content,
                  style: const TextStyle(color: CupertinoColors.destructiveRed),
                ),
              ),
            ],
          );
        });
  }

  Future<void> _showExportSheet(BuildContext anchor, GalleryTask task) async {
    final format = await showCupertinoModalPopup<GalleryFormat>(
      context: anchor,
      builder: (context) => CupertinoActionSheet(
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context),
          child: Text(L10n.of(context).cancel),
        ),
        actions: [
          for (final format in GalleryFormat.values)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(context, format),
              child: Text(format.name.toUpperCase()),
            ),
        ],
      ),
    );
    if (format == null || !anchor.mounted) {
      return;
    }
    await _runFileAction(() async {
      final workspace = await Directory(Global.tempPath).createTemp('gallery-');
      try {
        if (!anchor.mounted) {
          return;
        }
        final file = await _withProgress(anchor, () async {
          final pages = await getImageTasks(task.gid);
          if (!identical(galleryTaskMap[task.gid], task) || pages.isEmpty) {
            throw const FileSystemException('Gallery changed or unavailable');
          }
          return exportGallery(task, pages, format, workspace);
        });
        if (file != null && anchor.mounted) {
          await _share(anchor, file);
        }
      } finally {
        await workspace.delete(recursive: true);
      }
    });
  }

  // gallery 暂停任务
  void pauseGalleryDownload(int? gid) {
    if (gid != null) {
      _downloadController.galleryTaskPaused(gid);
    }
    update(['${idDownloadGalleryItem}_$gid']);
  }

  // gallery 恢复任务
  void resumeGalleryDownload(int? gid) {
    if (gid != null) {
      _downloadController.galleryTaskResume(gid);
    }
    update(['${idDownloadGalleryItem}_$gid']);
  }

  // gallery 重新下载
  void restartGalleryDownload(int? gid) {
    if (gid != null) {
      _downloadController.galleryTaskRestart(gid);
    }
    update(['${idDownloadGalleryItem}_$gid']);
  }

  bool _busy = false;

  Future<void> _runFileAction(Future<void> Function() action) async {
    if (_busy) {
      showToast(L10n.current.processing);
      return;
    }
    _busy = true;
    try {
      await action();
    } catch (error, stack) {
      logger.e(
        'Download file action failed: ${error.runtimeType}',
        stackTrace: stack,
      );
      showToast(
        error is FormatException ? '文件格式无效或任务数据不完整' : '操作失败，请检查文件、可用空间与读写权限',
      );
    } finally {
      _busy = false;
    }
  }

  Future<void> handleTaskFile(BuildContext anchor, TaskFileAction action) =>
      _runFileAction(() async {
        if (action == TaskFileAction.import) {
          final selected = await FilePicker.platform.pickFiles();
          if (selected == null) {
            return;
          }
          final selectedPath = selected.files.single.path;
          if (selectedPath == null) {
            throw const FormatException();
          }
          final file = File(selectedPath);
          if (await file.length() > maxTaskBackupBytes) {
            throw const FormatException();
          }
          final entries = await compute(
            GalleryTaskBackup.decode,
            await file.readAsBytes(),
          );
          final added = await _downloadController.importGalleryTasks(entries);
          showToast('已导入 $added 个画廊任务，跳过 ${entries.length - added} 个已有任务');
          return;
        }

        final entries = await _downloadController.snapshotGalleryTasks();
        final bytes = await compute(GalleryTaskBackup.encode, entries);
        final stamp = DateFormat('yyyyMMdd_HHmmss_SSS').format(DateTime.now());
        final name = 'FEhDownloadTask_$stamp.json';
        if (!anchor.mounted) {
          return;
        }
        if (action == TaskFileAction.export) {
          final mobile = Platform.isIOS || Platform.isAndroid;
          // file_picker stages mobile exports in Documents on iOS, even on cancel.
          final staging = File(path.join(Global.appDocPath, name));
          if (Platform.isIOS && await staging.exists()) {
            throw const FileSystemException('Backup name already exists');
          }
          String? saved;
          try {
            saved = await FilePicker.platform.saveFile(
              fileName: name,
              bytes: mobile ? bytes : null,
            );
          } finally {
            if (Platform.isIOS && saved != staging.path && await staging.exists()) {
              await staging.delete();
            }
          }
          if (saved == null) {
            return;
          }
          if (!mobile) {
            await File(saved).writeAsBytes(bytes, flush: true);
          }
          showToast('已导出 ${entries.length} 个画廊任务');
          return;
        }

        final workspace = await Directory(Global.tempPath).createTemp('tasks-');
        try {
          final file = await File(
            path.join(workspace.path, name),
          ).writeAsBytes(bytes);
          if (anchor.mounted) {
            await _share(anchor, file);
          }
        } finally {
          await workspace.delete(recursive: true);
        }
      });
}

// Re-read the visible anchor after asynchronous packaging and any iPad resize.
Future<void> _share(BuildContext anchor, File file) async {
  final box = anchor.findRenderObject() as RenderBox;
  final view = View.of(anchor);
  final bounds = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  final origin = (box.localToGlobal(Offset.zero) & box.size).intersect(bounds);
  if (origin.isEmpty || !origin.isFinite) {
    return;
  }
  final result = await SharePlus.instance.share(
    ShareParams(files: [XFile(file.path)], sharePositionOrigin: origin),
  );
  if (result.status == ShareResultStatus.unavailable) {
    showToast('无法打开系统分享');
  }
}

Future<File?> _withProgress(
  BuildContext context,
  Future<File> Function() build,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final dialog = CupertinoDialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => CupertinoAlertDialog(
      title: Text(L10n.of(context).processing),
      content: const Padding(
        padding: EdgeInsets.only(top: 10),
        child: CupertinoActivityIndicator(radius: 16),
      ),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(context),
          child: Text(L10n.of(context).cancel),
        ),
      ],
    ),
  );
  navigator.push(dialog);
  try {
    final file = await build();
    return dialog.isCurrent ? file : null;
  } finally {
    // A cancelled export must not pop whichever screen is now on top.
    if (dialog.isActive) {
      navigator.removeRoute(dialog);
    }
  }
}
