import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:eros_fe/index.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:shared_storage/shared_storage.dart' as ss;
import 'package:synchronized/synchronized.dart';

/// Only serialize publication and deletion, never the HTTP transfers.
final _directoryLocks = <String, Lock>{};

Future<T> withGalleryDirectory<T>(
  String directory,
  Future<T> Function() body,
) async {
  final lock = _directoryLocks.putIfAbsent(directory, Lock.new);
  try {
    return await lock.synchronized(body);
  } finally {
    if (!lock.locked && identical(_directoryLocks[directory], lock)) {
      _directoryLocks.remove(directory);
    }
  }
}

void checkDownloadToken(CancelToken? token) {
  if (token?.isCancelled == true) {
    throw token!.cancelError!;
  }
}

/// Documents returned by the external storage provider are relative to the
/// granted tree. Keep the volume identifier and escape the display name once.
String galleryDocumentPath(String directory, String name) =>
    '$directory%2F${Uri.encodeComponent(name)}';

class GalleryDocuments {
  const GalleryDocuments();

  Future<List<ss.UriPermission>?> permissions() => ss.persistedUriPermissions();

  Future<bool> hasGrant(Uri uri) async {
    final grants = await permissions();
    return grants?.any(
          (grant) =>
              grant.isReadPermission &&
              grant.isWritePermission &&
              grant.uri.authority == uri.authority &&
              grant.uri.pathSegments.length >= 2 &&
              uri.pathSegments.length >= 2 &&
              grant.uri.pathSegments[0] == 'tree' &&
              uri.pathSegments[0] == 'tree' &&
              grant.uri.pathSegments[1] == uri.pathSegments[1],
        ) ??
        false;
  }

  Stream<ss.DocumentFile> children(Uri root) => ss.listFiles(
    root,
    columns: const [
      ss.DocumentFileColumn.id,
      ss.DocumentFileColumn.displayName,
      ss.DocumentFileColumn.mimeType,
      ss.DocumentFileColumn.size,
    ],
  );

  Future<bool> exists(Uri uri) async => await ss.exists(uri) == true;
  Future<Uint8List?> read(Uri uri) => ss.getDocumentContent(uri);
  Future<ss.DocumentFile?> find(Uri parent, String name) =>
      ss.findFile(parent, name);
  Future<ss.DocumentFile?> create(Uri parent, String name, Uint8List bytes) =>
      ss
          .createFileAsBytes(
            parent,
            mimeType: 'application/octet-stream',
            displayName: name,
            bytes: bytes,
          )
          .timeout(const Duration(minutes: 2));
  Future<ss.DocumentFile?> rename(Uri uri, String name) =>
      ss.renameTo(uri, name);
  Future<void> remove(Uri uri) async {
    if (await ss.delete(uri) != true) {
      throw const FileSystemException('Cannot remove gallery document');
    }
  }

  bool _matches(Uri parent, ss.DocumentFile doc, [int? length]) {
    final name = doc.name;
    if (name == null ||
        name.isEmpty ||
        name.contains('/') ||
        doc.isFile != true ||
        (length != null && doc.size != length) ||
        doc.uri.authority != parent.authority) {
      return false;
    }
    final expected = Uri.parse(galleryDocumentPath(parent.toString(), name));
    return doc.uri.scheme == expected.scheme &&
        listEquals(doc.uri.pathSegments, expected.pathSegments);
  }

  Future<void> _restore(Uri backup, String name) async {
    final restored = await rename(backup, name);
    if (restored?.name != name) {
      throw const FileSystemException('Cannot restore previous document');
    }
  }

  /// Run under the gallery directory lock. The provider may change both the
  /// name and URI on rename. Never delete the requested path on failure.
  Future<String> publish(
    Uri parent,
    String name,
    Uint8List bytes, {
    CancelToken? token,
  }) async {
    checkDownloadToken(token);
    if (bytes.isEmpty || !await hasGrant(parent)) {
      throw const FileSystemException('Gallery storage unavailable');
    }
    final prefix = '.${generateUuidv4()}';
    checkDownloadToken(token);
    final staged = await create(parent, '$prefix.bin', bytes);
    if (staged == null ||
        !(staged.name?.contains(prefix.substring(1)) ?? false) ||
        staged.uri.authority != parent.authority ||
        staged.uri == parent) {
      throw const FileSystemException(
        'Cannot create temporary gallery document',
      );
    }
    var owned = staged;
    ss.DocumentFile? backup;
    try {
      if (!_matches(parent, staged, bytes.length)) {
        throw const FileSystemException('Invalid temporary gallery document');
      }
      checkDownloadToken(token);
      final old = await find(parent, name);
      checkDownloadToken(token);
      if (old != null) {
        if (old.name != name || !_matches(parent, old)) {
          throw const FileSystemException('Invalid gallery destination');
        }
        backup = await rename(old.uri, '$prefix.bak');
        if (backup == null ||
            !_matches(parent, backup) ||
            backup.uri == old.uri) {
          backup = null;
          throw const FileSystemException('Cannot preserve previous document');
        }
      }
      checkDownloadToken(token);
      final saved = await rename(staged.uri, name);
      if (saved == null) {
        throw const FileSystemException('Cannot publish gallery document');
      }
      owned = saved;
      if (!_matches(parent, saved, bytes.length) ||
          (name == '.info' && saved.name != name)) {
        throw const FileSystemException('Unusable gallery document');
      }
      checkDownloadToken(token);
    } catch (_) {
      try {
        if (_matches(parent, owned)) {
          await remove(owned.uri);
        }
      } finally {
        if (backup != null) {
          await _restore(backup.uri, name);
        }
      }
      rethrow;
    }
    if (backup != null) {
      await remove(backup.uri);
    }
    return owned.name!;
  }
}
