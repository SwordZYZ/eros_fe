import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:eros_fe/common/controller/download/gallery_files.dart';
import 'package:path/path.dart' as path;

/// Use the same codecs as the reader. Headers alone don't catch an HTML
/// response labelled image/*, or a file truncated after a valid header.
Future<bool> isReadableGalleryImage(Uint8List bytes) async {
  if (bytes.isEmpty) {
    return false;
  }
  // Some decoders accept a truncated JPEG as a partially grey image.
  if (bytes.length >= 2 && bytes[0] == 0xff && bytes[1] == 0xd8) {
    var end = bytes.length - 1;
    while (end > 0 && !(bytes[end] == 0xd9 && bytes[end - 1] == 0xff)) {
      end--;
    }
    if (end == 0) {
      return false;
    }
  }
  try {
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 1,
      targetHeight: 1,
    );
    try {
      final frame = await codec.getNextFrame();
      frame.image.dispose();
      return true;
    } finally {
      codec.dispose();
    }
  } on Exception {
    return false;
  }
}

// Reopening a large local gallery should not decode every page again. Only
// remember successful checks of stable files, never image data or SAF grants.
final _verified = <String, (int, DateTime, DateTime)>{};

/// A missing page is repairable. Loss of access to the whole volume must
/// not be reported as an empty gallery or trigger a full redownload.
Future<bool> isReadableGalleryPage(
  String directory,
  String name, {
  GalleryDocuments documents = const GalleryDocuments(),
}) async {
  if (name.isEmpty ||
      name == '.' ||
      name == '..' ||
      path.basename(name) != name) {
    return false;
  }
  if (directory.startsWith('content://')) {
    final uri = Uri.parse(galleryDocumentPath(directory, name));
    // Android may throw an uncaught IllegalArgumentException in the plugin
    // when opening a missing tree document. Never open a known missing page.
    final data = await documents.exists(uri) ? await documents.read(uri) : null;
    if (data == null) {
      final parent = Uri.parse(directory);
      if (!await documents.hasGrant(parent) ||
          !await documents.exists(parent) ||
          await documents.exists(uri)) {
        throw const FileSystemException('Gallery storage unavailable');
      }
      return false;
    }
    return isReadableGalleryImage(data);
  }
  final file = File(path.join(directory, name));
  try {
    final stat = await file.stat();
    final fingerprint = (stat.size, stat.modified, stat.changed);
    if (stat.type == FileSystemEntityType.file &&
        _verified[file.path] == fingerprint) {
      return true;
    }
    _verified.remove(file.path);
    if (stat.type == FileSystemEntityType.directory ||
        !await isReadableGalleryImage(await file.readAsBytes())) {
      return false;
    }
    // Avoid reusing timestamps from the current filesystem clock tick.
    final cutoff = DateTime.now().subtract(const Duration(seconds: 2));
    if (stat.type == FileSystemEntityType.file &&
        stat.modified.isBefore(cutoff) &&
        stat.changed.isBefore(cutoff)) {
      if (_verified.length >= 2048) {
        _verified.remove(_verified.keys.first);
      }
      _verified[file.path] = fingerprint;
    }
    return true;
  } on PathNotFoundException {
    return false;
  }
}
