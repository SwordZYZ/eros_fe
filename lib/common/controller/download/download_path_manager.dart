import 'dart:io';

import 'package:eros_fe/common/controller/download/gallery_files.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/utils/saf_helper.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shared_storage/shared_storage.dart' as ss;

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

class DownloadPathManager {
  DownloadPathManager(this.ehSettingService);
  final EhSettingService ehSettingService;

  Future<String> getGalleryDownloadPath({String dirName = ''}) async {
    late final String saveDirPath;
    late final Directory savedDir;

    if (ehSettingService.downloadLocatino.isNotEmpty) {
      // 自定义路径
      logger.t('自定义下载路径');
      saveDirPath = path.join(ehSettingService.downloadLocatino, dirName);
      savedDir = Directory(saveDirPath);
    } else if (!GetPlatform.isIOS) {
      saveDirPath = path.join(await defDownloadPath, dirName);
      savedDir = Directory(saveDirPath);
      logger.d('无自定义下载路径, 使用默认路径 $saveDirPath');
    } else {
      logger.d('iOS');
      // iOS 记录的为相对路径 不记录doc的实际路径
      saveDirPath = path.join('Download', dirName);
      savedDir = Directory(path.join(Global.appDocPath, saveDirPath));
    }

    if (dirName.isEmpty) {
      return saveDirPath;
    }

    if (saveDirPath.isContentUri) {
      await checkSafPath(saveDownloadPath: true);

      final parent = Uri.parse(ehSettingService.downloadLocatino);
      final folder = await ss.findFile(parent, dirName) ??
          await ss.createDirectory(parent, dirName).timeout(const Duration(seconds: 30));
      if (folder == null || folder.isDirectory != true || folder.uri == parent) {
        throw const FileSystemException('Cannot create gallery directory');
      }
      return folder.uri.toString();
    } else {
      // 判断下载路径是否存在
      final bool hasExisted = savedDir.existsSync();
      // 不存在就新建路径
      if (!hasExisted) {
        savedDir.createSync(recursive: true);
      }
      return saveDirPath;
    }
  }

  static Uri legacyDownloadTree(String location) {
    final volume = RegExp(r'^/storage/([^/]+)/(.*)$').firstMatch(location);
    if (volume != null && volume[1] != 'emulated' && volume[1] != 'self') {
      return safMakeUri(path: volume[2]!, device: volume[1]!, isTreeUri: true);
    }
    return safMakeUri(path: location, isTreeUri: true);
  }

  Future<void> updateCustomDownloadPath() async {
    final customDownloadPath = ehSettingService.downloadLocatino;
    logger.d('customDownloadPath:$customDownloadPath');
    if (!GetPlatform.isAndroid ||
        customDownloadPath.isEmpty ||
        customDownloadPath.isContentUri) {
      return;
    }

    final uri = legacyDownloadTree(customDownloadPath);
    ehSettingService.downloadLocatino = uri.toString();
    // 这里需要提供一个回调或引用以恢复任务
    // restoreGalleryTasks();

    logger.d('updateCustomDownloadPath $uri');
  }

  Future<void> allowMediaScan(bool allow) async {
    final downloadPath = await getGalleryDownloadPath();

    if (downloadPath.isContentUri &&
        !await const GalleryDocuments().hasGrant(Uri.parse(downloadPath))) {
      return;
    }

    final pathList = <String>[];

    logger.t('allowMediaScan $pathList');

    // iOS stores download locations relative to Documents. Resolve them before
    // filesystem access; a relative 'Download' otherwise targets the read-only
    // process working directory instead of the application's sandbox.
    pathList.add(Platform.isIOS && !path.isAbsolute(downloadPath)
        ? path.join(Global.appDocPath, downloadPath)
        : downloadPath);

    for (final dirPath in pathList) {
      logger.t('media path: $dirPath');
      if (dirPath.isContentUri) {
        // SAF 方式
        if (allow) {
          final file = await ss.findFile(Uri.parse(dirPath), '.nomedia');
          if (file != null) {
            logger.d('delete: ${file.uri}');
            await ss.delete(file.uri);
          }
        } else {
          final file = await ss.findFile(Uri.parse(dirPath), '.nomedia');
          if (file == null) {
            final result = await ss.createFileAsString(
              Uri.parse(dirPath),
              mimeType: '',
              displayName: '.nomedia',
              content: '',
            );
            logger.d('create nomedia result: ${result?.uri}');
          }
        }
      } else {
        // 文件路径方式
        final File noMediaFile = File(path.join(dirPath, '.nomedia'));

        if (allow && await noMediaFile.exists()) {
          logger.d('delete $noMediaFile');
          await noMediaFile.delete(recursive: true);
        } else if (!allow && !await noMediaFile.exists()) {
          logger.d('create $noMediaFile');
          await noMediaFile.create(recursive: true);
        }
      }
    }
  }

  Future<void> checkSafPath(
      {String? uri, bool saveDownloadPath = false}) async {
    if (!Platform.isAndroid) {
      return;
    }
    final root = Uri.parse(uri ?? ehSettingService.downloadLocatino);
    const documents = GalleryDocuments();
    if (await documents.hasGrant(root)) {
      return;
    }
    final picked = await ss.openDocumentTree(initialUri: root);
    if (picked == null || (!saveDownloadPath && picked != root) ||
        !await documents.hasGrant(picked)) {
      throw const FileSystemException('Missing gallery tree permission');
    }
    if (saveDownloadPath) {
      ehSettingService.downloadLocatino = picked.toString();
    }
  }
}
