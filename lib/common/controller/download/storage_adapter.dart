import 'dart:convert';
import 'dart:io';

import 'package:eros_fe/common/controller/download/gallery_files.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;

class StorageAdapter {
  StorageAdapter({this.documents = const GalleryDocuments()});
  final GalleryDocuments documents;

  Future<List<GalleryImageTask>> readImageTasks(int gid) =>
      isarHelper.findImageTaskAllByGidIsolate(gid);

  /// 写入元数据文件，用于恢复任务
  Future<void> writeTaskInfoFile(GalleryTask? galleryTask) async {
    if (galleryTask == null) {
      return;
    }

    final imageTaskList =
        (await readImageTasks(galleryTask.gid))
            .map((e) => e.copyWith(imageUrl: ''))
            .toList();

    String jsonImageTaskList = await compute(jsonEncode, imageTaskList);
    String jsonGalleryTask =
        await compute(jsonEncode, galleryTask.copyWith(dirPath: ''));
    logger.t('writeTaskInfoFile:\n$jsonGalleryTask\n$jsonImageTaskList');

    final dirPath = galleryTask.realDirPath;
    if (dirPath == null || dirPath.isEmpty) {
      throw const FileSystemException('Missing gallery directory');
    }

    final info = '$jsonGalleryTask\n$jsonImageTaskList';
    final infoBytes = Uint8List.fromList(utf8.encode(info));

    if (dirPath.isContentUri) {
      await documents.publish(Uri.parse(dirPath), '.info', infoBytes);
    } else {
      final file = File(path.join(dirPath, '.info'));
      final temp = File('${file.path}.${generateUuidv4()}.tmp');
      try {
        await temp.writeAsBytes(infoBytes, flush: true);
        await temp.rename(file.path);
      } finally {
        if (await temp.exists()) {
          await temp.delete();
        }
      }
    }
  }

  /// 从.info文件加载任务信息
  Future<void> loadInfoFile(File infoFile, String dirPath) async {
    logger.d('infoFile: ${infoFile.path}');
    await loadInfo(await infoFile.readAsString(), dirPath);
  }

  Future<void> loadInfo(String info, String dirPath) async {
    final infoList =
        info.split('\n').where((element) => element.trim().isNotEmpty).toList();
    if (infoList.length < 2) {
      return;
    }

    final taskJsonString = infoList[0];
    final imageJsonString = infoList[1];

    late final GalleryTask galleryTask;
    final galleryImageTaskList = <GalleryImageTask>[];
    try {
      galleryTask = GalleryTask.fromJson(
              jsonDecode(taskJsonString) as Map<String, dynamic>)
          .copyWith(dirPath: dirPath);

      final imageList = jsonDecode(imageJsonString) as List<dynamic>;
      for (final img in imageList) {
        final galleryImageTask =
            GalleryImageTask.fromJson(img as Map<String, dynamic>);
        galleryImageTaskList.add(galleryImageTask);
      }

      if (galleryImageTaskList.any((image) => image.gid != galleryTask.gid)) {
        throw const FormatException('Inconsistent gallery metadata');
      }
    } catch (error) {
      logger.w('Skipping invalid gallery metadata: ${error.runtimeType}');
      return;
    }
    await isarHelper.restoreGalleryDownload(galleryTask, galleryImageTaskList);
  }

  /// 使用SAF恢复下载任务
  Future<void> restoreGalleryTasksWithSAF(String currentDownloadPath) async {
    final root = Uri.parse(currentDownloadPath);
    if (!await documents.hasGrant(root)) {
      throw const FileSystemException('Missing gallery tree permission');
    }
    await for (final directory in documents.children(root)) {
      if (directory.isDirectory != true || (directory.name?.startsWith('.') ?? true)) {
        continue;
      }
      final metadata = await documents.find(directory.uri, '.info');
      if (metadata == null || metadata.isFile != true) {
        continue;
      }
      final bytes = await documents.read(metadata.uri);
      if (bytes == null) {
        throw const FileSystemException('Cannot read gallery metadata');
      }
      try {
        await loadInfo(utf8.decode(bytes), directory.uri.toString());
      } on FormatException {
        logger.w('Skipping unreadable gallery metadata');
      }
    }
  }

  /// 从文件系统恢复下载任务
  Future<void> restoreGalleryTasksWithPath(
      String currentDownloadPath, Function? loadInfoFileCallback) async {
    if (loadInfoFileCallback == null) {
      return;
    }

    final directory = Directory(GetPlatform.isIOS
        ? path.join(Global.appDocPath, currentDownloadPath)
        : currentDownloadPath);

    await for (final fs in directory.list()) {
      final infoFile = File(path.join(fs.path, '.info'));
      if (fs is Directory && infoFile.existsSync()) {
        await Function.apply(loadInfoFileCallback, [infoFile, fs.path]);
      }
    }
  }
}
