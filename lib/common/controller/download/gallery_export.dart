import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:eros_fe/common/controller/download/gallery_files.dart';
import 'package:eros_fe/common/epub/epub_builder.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

enum GalleryFormat { zip, epub }

/// The reader's ordered page records are authoritative. Directory listings
/// also contain stale retries, .info and unrelated files.
Future<File> exportGallery(
  GalleryTask task,
  List<GalleryImageTask> pages,
  GalleryFormat format,
  Directory workspace, {
  GalleryDocuments documents = const GalleryDocuments(),
}) async {
  final source = task.realDirPath;
  if (source == null ||
      source.isEmpty ||
      pages.isEmpty ||
      pages.length != task.fileCount) {
    throw const FormatException('Incomplete gallery');
  }
  final files = <String>[];
  for (final page in pages) {
    final name = page.filePath;
    if (page.gid != task.gid ||
        page.ser != files.length + 1 ||
        name == null ||
        name.isEmpty ||
        name.startsWith('.') ||
        path.basename(name) != name ||
        name.contains('\\')) {
      throw const FormatException('Invalid gallery page');
    }
    if (source.startsWith('content://')) {
      final data = await documents.read(
        Uri.parse(galleryDocumentPath(source, name)),
      );
      if (data == null || data.isEmpty) {
        throw const FileSystemException('Cannot read gallery page');
      }
      final file = File(path.join(workspace.path, name));
      await file.writeAsBytes(data);
      files.add(file.path);
    } else {
      final file = path.join(source, name);
      if (await FileSystemEntity.type(file, followLinks: false) !=
          FileSystemEntityType.file) {
        throw const FileSystemException('Missing gallery page');
      }
      files.add(file);
    }
  }

  final title = String.fromCharCodes(
    task.title.runes.take(60),
  ).replaceAll(RegExp(r'[\x00-\x1f/\\:*?"<>|]'), '_');
  final output = File(
    path.join(workspace.path, '${task.gid}_$title.${format.name}'),
  );
  if (format == GalleryFormat.epub) {
    final book = path.join(workspace.path, 'book');
    await buildEpub(task, files, book);
    await compute(compactEpub, (output.path, book));
  } else {
    await compute(_zipPages, (output.path, files));
  }
  return output;
}

Future<void> _zipPages((String, List<String>) input) async {
  final (output, files) = input;
  final encoder = ZipFileEncoder()..create(output);
  try {
    for (final file in files) {
      await encoder.addFile(
        File(file),
        path.basename(file),
        ZipFileEncoder.STORE,
      );
    }
  } finally {
    await encoder.close();
  }
}
