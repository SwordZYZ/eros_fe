import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:eros_fe/common/controller/download/download_task_manager.dart';
import 'package:eros_fe/common/controller/download/gallery_image_check.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:path/path.dart' as path;

const maxTaskBackupBytes = 32 * 1024 * 1024;

String galleryDirectoryName(int gid, String title) =>
    '$gid - ${path.split(title).join('_').replaceAll(RegExp(r'[/:*"<>|,?]'), '_')}';

/// Portable gallery references only. Never persist a source device's paths,
/// session keys, image URLs, native task IDs or database IDs in this file.
class GalleryTaskBackup {
  const GalleryTaskBackup(this.task, this.pages);

  final GalleryTask task;
  final Map<int, String> pages;

  // Some downloads have no extension, or a provider-added suffix. Never
  // transfer absolute paths or arbitrary names from legacy .info records.
  static bool _portablePage(int ser, int count, String name) {
    final match = RegExp(
      r'^(\d+)(?: \(\d+\))?(?:\.[a-zA-Z0-9]+)?$',
    ).firstMatch(name);
    return ser >= 1 &&
        ser <= count &&
        match != null &&
        int.tryParse(match[1]!) == ser;
  }

  static Uint8List encode(List<GalleryTaskBackup> tasks) {
    final bytes = utf8.encode(
      jsonEncode({
        'format': 'eros-fe/gallery-tasks',
        'version': 1,
        'tasks': [
          for (final entry in tasks)
            {
              'gid': entry.task.gid,
              'token': entry.task.token,
              'title': entry.task.title,
              'fileCount': entry.task.fileCount,
              'downloadOrigImage': entry.task.downloadOrigImage,
              'addTime': entry.task.addTime,
              'uploader': entry.task.uploader,
              'category': entry.task.category,
              'rating': entry.task.rating,
              'pages': {
                for (final page in entry.pages.entries)
                  if (_portablePage(page.key, entry.task.fileCount, page.value))
                    page.key.toString(): page.value,
              },
            },
        ],
      }),
    );
    // Keep version, task fields and size constraints symmetric on both sides.
    decode(bytes);
    return bytes;
  }

  static List<GalleryTaskBackup> decode(Uint8List bytes) {
    if (bytes.length > maxTaskBackupBytes) {
      throw const FormatException();
    }
    final root = jsonDecode(utf8.decode(bytes));
    if (root is! Map ||
        root['format'] != 'eros-fe/gallery-tasks' ||
        root['version'] != 1 ||
        root['tasks'] is! List) {
      throw const FormatException();
    }
    final seen = <int>{};
    final result = <GalleryTaskBackup>[];
    for (final data in root['tasks'] as List) {
      if (data is! Map) {
        throw const FormatException();
      }
      final gid = data['gid'];
      final token = data['token'];
      final count = data['fileCount'];
      final title = data['title'];
      final time = data['addTime'];
      if (gid is! int ||
          gid < 1 ||
          !seen.add(gid) ||
          token is! String ||
          !RegExp(r'^[a-zA-Z0-9]{1,64}$').hasMatch(token) ||
          count is! int ||
          count < 1 ||
          count > 100000 ||
          title is! String ||
          title.contains('\x00') ||
          (time != null &&
              (time is! int || time < 0 || time > 8640000000000000)) ||
          data['pages'] is! Map) {
        throw const FormatException();
      }
      final pages = <int, String>{};
      for (final entry in (data['pages'] as Map).entries) {
        final ser = int.tryParse(entry.key as String);
        final name = entry.value;
        if (ser == null ||
            pages.containsKey(ser) ||
            name is! String ||
            !_portablePage(ser, count, name)) {
          throw const FormatException();
        }
        pages[ser] = name;
      }
      final task = GalleryTask(
        gid: gid,
        token: token,
        title: title,
        fileCount: count,
        dirPath: null,
        url: '/g/$gid/$token/',
        addTime: time as int?,
        uploader: data['uploader'] as String?,
        category: data['category'] as String?,
        rating: (data['rating'] as num?)?.toDouble(),
        downloadOrigImage: data['downloadOrigImage'] as bool?,
      );
      result.add(GalleryTaskBackup(task, pages));
    }
    return result;
  }

  /// Only locally readable pages count as complete. Import never starts a job.
  Future<(GalleryTask, List<GalleryImageTask>)> reconcile(
    String directory,
  ) async {
    final local = task.copyWith(dirPath: directory);
    final root = local.realDirPath!;
    final images = <GalleryImageTask>[];
    final saf = root.startsWith('content://');
    if (!saf && await FileSystemEntity.isLink(root)) {
      throw const FileSystemException('Invalid download directory');
    }
    for (final page in pages.entries) {
      if (!saf && await FileSystemEntity.isLink(path.join(root, page.value))) {
        continue;
      }
      if (await isReadableGalleryPage(root, page.value)) {
        images.add(
          GalleryImageTask(
            gid: task.gid,
            ser: page.key,
            token: '',
            filePath: page.value,
            status: TaskStatus.complete.value,
          ),
        );
      }
    }
    final status = images.length == task.fileCount
        ? TaskStatus.complete
        : TaskStatus.paused;
    return (
      local.copyWith(
        status: status.value,
        completCount: images.length,
        coverImage: images.any((image) => image.ser == 1) ? pages[1] : null,
      ),
      images,
    );
  }
}
