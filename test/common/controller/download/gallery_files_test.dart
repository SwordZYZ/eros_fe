import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/download/download_path_manager.dart';
import 'package:eros_fe/common/controller/download/gallery_files.dart';
import 'package:eros_fe/common/controller/download/gallery_image_check.dart';
import 'package:eros_fe/common/controller/download/image_download_processor.dart';
import 'package:eros_fe/common/controller/download/storage_adapter.dart';
import 'package:eros_fe/common/controller/download_state.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_storage/shared_storage.dart' as ss;

const root =
    'content://com.android.externalstorage.documents/tree/AF01-173B%3ABooks';
const folder = '$root/document/AF01-173B%3ABooks%2FA';

class _Cache extends Fake implements CacheController {}

class _Processor extends ImageDownloadProcessor {
  _Processor(this.cache, GalleryDocuments docs)
    : super(DownloadState(), _Cache(), documents: docs);
  final File cache;
  @override
  Future<File?> cachedImage(String url) async => cache;
}

class _Documents extends GalleryDocuments {
  bool writable = true;
  bool folderExists = true;
  int reads = 0;
  bool failRead = false;
  bool failCreate = false;
  bool failRename = false;
  bool shortWrite = false;
  bool changeName = false;
  void Function()? onCreate;
  void Function()? onRename;
  final files = <String, Uint8List>{};

  @override
  Future<List<ss.UriPermission>> permissions() async => [
    ss.UriPermission(
      uri: Uri.parse(root),
      isReadPermission: true,
      isWritePermission: writable,
      persistedTime: 0,
      isTreeDocumentFile: true,
    ),
  ];

  ss.DocumentFile doc(String name) => ss.DocumentFile.fromMap({
    'name': name,
    'isFile': true,
    'size': files[name]!.length,
    'uri': galleryDocumentPath(folder, name),
  });

  @override
  Stream<ss.DocumentFile> children(Uri uri) async* {
    expect(uri.toString(), root);
    yield ss.DocumentFile.fromMap({
      'name': 'A',
      'isDirectory': true,
      'uri': folder,
    });
  }

  @override
  Future<bool> exists(Uri uri) async =>
      folderExists &&
      (uri.toString() == folder || files.containsKey(_name(uri)));

  @override
  Future<Uint8List?> read(Uri uri) async {
    reads++;
    return failRead ? null : files[_name(uri)];
  }

  String _name(Uri uri) => uri.pathSegments.last.split('/').last;

  @override
  Future<ss.DocumentFile?> find(Uri parent, String name) async {
    expect(parent.toString(), folder);
    return files.containsKey(name) ? doc(name) : null;
  }

  @override
  Future<ss.DocumentFile?> create(
    Uri parent,
    String name,
    Uint8List bytes,
  ) async {
    if (failCreate) {
      return null;
    }
    files[name] = shortWrite ? Uint8List(0) : bytes;
    onCreate?.call();
    return doc(name);
  }

  @override
  Future<ss.DocumentFile?> rename(Uri uri, String name) async {
    final old = _name(uri);
    if (old.endsWith('.bin')) {
      onRename?.call();
      if (failRename) {
        return null;
      }
      if (changeName) {
        name = '1 (2) #%.gif';
      }
    }
    files[name] = files.remove(old)!;
    return doc(name);
  }

  @override
  Future<void> remove(Uri uri) async {
    expect(files.remove(_name(uri)), isNotNull);
  }
}

class _Restore extends StorageAdapter {
  _Restore(GalleryDocuments docs) : super(documents: docs);
  final restored = <String, String>{};
  @override
  Future<void> loadInfo(String info, String dirPath) async {
    restored[dirPath] = info;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('migrating legacy folders retains the storage volume', () {
    expect(
      DownloadPathManager.legacyDownloadTree(
        '/storage/AF01-173B/Books',
      ).toString(),
      root,
    );
    for (final path in ['/storage/emulated/0/Books', '/sdcard/Books']) {
      expect(
        DownloadPathManager.legacyDownloadTree(path).pathSegments.last,
        'primary:Books',
      );
    }
  });
  late _Documents docs;
  late _Processor processor;
  late Directory dir;
  late File cache;
  final body = base64Decode('R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==');
  setUp(() async {
    docs = _Documents();
    dir = await Directory.systemTemp.createTemp('gallery-files-');
    cache = await File('${dir.path}/cached').writeAsBytes(body);
    processor = _Processor(cache, docs);
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });

  test(
    'legacy SAF gallery uses its exact parent grant for reads and writes',
    () async {
      GalleryTask task(String path) => GalleryTask(
        gid: 1,
        token: 't',
        title: 'A',
        dirPath: path,
        fileCount: 1,
      );
      final old = task('$root%2FA');
      final directory = old.realDirPath!;
      expect(directory, folder);
      expect(old.dirPath, '$root%2FA');
      expect(task(folder).realDirPath, folder);
      expect(directory.split('/document/').first, root);
      expect(await docs.hasGrant(Uri.parse(directory)), isTrue);
      await docs.publish(Uri.parse(directory), '0001.gif', body);
      expect(
        await isReadableGalleryPage(directory, '0001.gif', documents: docs),
        isTrue,
      );
      for (final other in ['Books2', 'Books%2FChild', 'Other']) {
        final path = task('${root.replaceFirst("Books", other)}%2FA');
        expect(await docs.hasGrant(Uri.parse(path.realDirPath!)), isFalse);
      }
      final wrongVolume = task(
        '${root.replaceFirst("AF01-173B", "primary")}%2FA',
      );
      expect(await docs.hasGrant(Uri.parse(wrongVolume.realDirPath!)), isFalse);
      docs.writable = false;
      expect(await docs.hasGrant(Uri.parse(directory)), isFalse);
      for (final raw in [
        root,
        '/tmp/A',
        '$root%2F..',
        '$root%2F%2E',
        '$root%2FA?x',
        'content://other/tree/AF01-173B%3ABooks%2FA',
      ]) {
        expect(task(raw).realDirPath, raw);
      }
      expect(
        task('$root%2FSub%2FNew%20%252F').realDirPath,
        '$root%2FSub/document/AF01-173B%3ABooks%2FSub%2FNew%20%252F',
      );
    },
  );

  test(
    'restore keeps external tree and child URI, rejects missing read/write grant',
    () async {
      docs.files['.info'] = Uint8List.fromList([65]);
      final adapter = _Restore(docs);
      await adapter.restoreGalleryTasksWithSAF(root);
      expect(adapter.restored, {folder: 'A'});
      expect(
        await docs.hasGrant(
          Uri.parse(root.replaceFirst('AF01-173B', 'primary')),
        ),
        isFalse,
      );
      docs.writable = false;
      await expectLater(
        adapter.restoreGalleryTasksWithSAF(root),
        throwsA(isA<FileSystemException>()),
      );
    },
  );

  test('missing SAF pages never reach the native stream reader', () async {
    expect(
      await isReadableGalleryPage(folder, '002.png', documents: docs),
      isFalse,
    );
    expect(docs.reads, 0);
  });

  test('lost SAF directory is not a repairable page', () async {
    docs.folderExists = false;
    await expectLater(
      isReadableGalleryPage(folder, '002.png', documents: docs),
      throwsA(isA<FileSystemException>()),
    );
    expect(docs.reads, 0);
  });

  test('unreadable existing SAF page is not treated as missing', () async {
    docs.files['002.png'] = body;
    docs.failRead = true;
    await expectLater(
      isReadableGalleryPage(folder, '002.png', documents: docs),
      throwsA(isA<FileSystemException>()),
    );
    expect(docs.reads, 1);
  });

  test('SAF distinguishes a bad page from revoked storage access', () async {
    const name = '1 (2) #%.gif';
    Future<bool> read() => isReadableGalleryPage(folder, name, documents: docs);
    docs.files[name] = body;
    expect(await read(), isTrue);
    docs.files[name] = Uint8List(0);
    expect(await read(), isFalse);
    docs.files[name] = Uint8List.fromList([71, 73, 70, 56, 57, 97, 1, 2]);
    expect(await read(), isFalse);
    docs.files.clear();
    expect(await read(), isFalse);
    docs.writable = false;
    await expectLater(read(), throwsA(isA<FileSystemException>()));
  });

  test(
    'cache publishes provider name and reader resolves the exact document',
    () async {
      docs.changeName = true;
      String? saved;
      await processor.downloadToPath(
        'url',
        folder,
        '1',
        onDownloadCompleteWithFileName: (name) async {
          saved = name;
        },
      );
      expect(saved, '1 (2) #%.gif');
      expect(
        await docs.read(Uri.parse(galleryDocumentPath(folder, saved!))),
        body,
      );
      expect(docs.files, hasLength(1));
    },
  );

  for (final fault in [
    'permission',
    'create',
    'short',
    'rename',
    'cancel-create',
    'cancel-rename',
    'success',
  ]) {
    test('same-name cached replacement: $fault', () async {
      final token = CancelToken();
      docs.files['1.gif'] = Uint8List.fromList([9]);
      docs.writable = fault != 'permission';
      docs.failCreate = fault == 'create';
      docs.shortWrite = fault == 'short';
      docs.failRename = fault == 'rename';
      if (fault == 'cancel-create') {
        docs.onCreate = token.cancel;
      }
      if (fault == 'cancel-rename') {
        docs.onRename = token.cancel;
      }
      final recorded = <String>[];
      final transfer = processor.downloadToPath(
        'url',
        folder,
        '1',
        cancelToken: token,
        onDownloadCompleteWithFileName: (name) async {
          recorded.add(name);
        },
      );
      if (fault == 'success') {
        await transfer;
        expect(recorded, ['1.gif']);
        expect(docs.files['1.gif'], body);
      } else {
        await expectLater(transfer, throwsA(isA<Exception>()));
        expect(recorded, isEmpty);
        expect(docs.files['1.gif'], [9]);
      }
      expect(docs.files, hasLength(1));
    });
  }
  test(
    'late cancelled publication cannot touch the recreated directory',
    () async {
      final token = CancelToken();
      final gate = Completer<void>();
      final locked = withGalleryDirectory(dir.path, () => gate.future);
      final older = processor.downloadToPath(
        'url',
        dir.path,
        '1',
        cancelToken: token,
      );
      for (
        var i = 0;
        i < 100 && !dir.listSync().any((f) => f.path.endsWith('.part'));
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(dir.listSync().any((f) => f.path.endsWith('.part')), isTrue);
      token.cancel();
      final check = expectLater(older, throwsA(isA<DioException>()));
      await dir.delete(recursive: true);
      await dir.create();
      final newer = await File('${dir.path}/1.gif').writeAsBytes([8]);
      gate.complete();
      await locked;
      await check;
      expect(await newer.readAsBytes(), [8]);
      expect(dir.listSync(), hasLength(1));
    },
  );
}
