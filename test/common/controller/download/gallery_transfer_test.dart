import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:eros_fe/common/controller/download/download_task_manager.dart';
import 'package:eros_fe/common/controller/download/gallery_export.dart';
import 'package:eros_fe/common/controller/download/gallery_task_backup.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:path/path.dart' as path;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory source;
  late GalleryTask task;
  final data = image.encodePng(image.Image(width: 16, height: 24));
  final pages = [
    for (var i = 1; i <= 2; i++)
      GalleryImageTask(gid: 42, token: '', ser: i, filePath: '00$i.png'),
  ];

  setUp(() async {
    source = await Directory.systemTemp.createTemp('gallery-test-');
    task = GalleryTask(
      gid: 42,
      token: '0abc123456',
      title: 'A/B & C',
      fileCount: 2,
      dirPath: source.path,
      status: TaskStatus.complete.value,
      addTime: 123,
      showKey: 'private-key',
      url: 'private-url',
      downloadOrigImage: true,
      jsonString: 'private-data',
    );
    for (final page in pages) {
      await File(path.join(source.path, page.filePath)).writeAsBytes(data);
    }
    await File(path.join(source.path, '.info')).writeAsString('private-info');
    await File(path.join(source.path, '0001.png')).writeAsString('stale page');
  });
  tearDown(() => source.delete(recursive: true));

  test(
    'portable backup restores only readable pages and strips private data',
    () async {
      final bytes = GalleryTaskBackup.encode([
        GalleryTaskBackup(task, {1: '001.png', 2: '002.png'}),
      ]);
      expect(utf8.decode(bytes), isNot(contains('private-')));
      expect(utf8.decode(bytes), isNot(contains(source.path)));
      final entry = GalleryTaskBackup.decode(bytes).single;
      final (complete, images) = await entry.reconcile(source.path);
      expect(complete.status, TaskStatus.complete.value);
      expect(complete.downloadOrigImage, isTrue);
      expect(complete.url, '/g/42/0abc123456/');
      expect(complete.coverImage, '001.png');
      expect(images.map((e) => e.ser), [1, 2]);
      await File(path.join(source.path, '001.png')).writeAsString('bad');
      final (partial, valid) = await entry.reconcile(source.path);
      expect(partial.status, TaskStatus.paused.value);
      expect(partial.completCount, 1);
      expect(partial.coverImage, isNull);
      expect(valid.single.ser, 2);
    },
  );

  test(
    'rejects other formats, duplicate galleries and unsafe page references',
    () {
      final good = GalleryTaskBackup(task, {});
      expect(
        () => GalleryTaskBackup.decode(utf8.encode('{}')),
        throwsFormatException,
      );
      expect(
        () => GalleryTaskBackup.decode(GalleryTaskBackup.encode([good, good])),
        throwsFormatException,
      );
      for (final name in ['../001.png', '/001.png', '002.png', '.info']) {
        final root = jsonDecode(utf8.decode(GalleryTaskBackup.encode([good])));
        root['tasks'].single['pages'] = {'1': name};
        expect(
          () => GalleryTaskBackup.decode(utf8.encode(jsonEncode(root))),
          throwsFormatException,
        );
      }
      expect(
        () => GalleryTaskBackup.encode([
          GalleryTaskBackup(task.copyWith(token: ''), {}),
        ]),
        throwsFormatException,
      );
    },
  );

  test(
    'mixed legacy page names stay portable without leaking source paths',
    () async {
      final bytes = GalleryTaskBackup.encode([
        GalleryTaskBackup(task, {1: '001', 2: '002 (1).png'}),
        GalleryTaskBackup(task.copyWith(gid: 43), {
          1: '/secret/001.jpg',
          2: '../002.jpg',
        }),
      ]);
      final entries = GalleryTaskBackup.decode(bytes);
      expect(entries.first.pages, {1: '001', 2: '002 (1).png'});
      expect(entries.last.pages, isEmpty);
      expect(utf8.decode(bytes), isNot(contains('/secret')));
      final (paused, images) = await entries.last.reconcile(source.path);
      expect(paused.status, TaskStatus.paused.value);
      expect(images, isEmpty);
    },
  );

  test('ZIP contains just the verified pages in reading order', () async {
    final file = await exportGallery(
      task,
      pages,
      GalleryFormat.zip,
      await source.createTemp(),
    );
    expect(path.basename(file.path), '42_A_B & C.zip');
    final zip = ZipDecoder().decodeBytes(
      await file.readAsBytes(),
      verify: true,
    );
    expect(zip.files.map((f) => f.name), ['001.png', '002.png']);
    expect(zip.files.first.content, data);
    await expectLater(
      exportGallery(task, pages.reversed.toList(), GalleryFormat.zip, source),
      throwsFormatException,
    );
  });

  test(
    'EPUB has uncompressed mimetype, metadata, page resources and spine',
    () async {
      await File(
        path.join(source.path, '001.png'),
      ).rename(path.join(source.path, '001'));
      final file = await exportGallery(
        task,
        [pages.first.copyWith(filePath: '001'), pages.last],
        GalleryFormat.epub,
        await source.createTemp(),
      );
      final bytes = await file.readAsBytes();
      expect(bytes.sublist(8, 10), [0, 0]);
      final zip = ZipDecoder().decodeBytes(bytes, verify: true);
      String read(String name) =>
          utf8.decode(zip.findFile(name)!.content as List<int>);
      expect(zip.files.first.name, 'mimetype');
      expect(read('mimetype'), 'application/epub+zip');
      expect(read('META-INF/container.xml'), contains('OEBPS/metadata.opf'));
      final opf = read('OEBPS/metadata.opf');
      expect(opf, contains('<dc:title>A&#47;B &amp; C</dc:title>'));
      expect(opf, contains('resources/cover.jpg'));
      expect(opf.indexOf('idref="index0001"'), greaterThan(0));
      expect(
        opf.indexOf('idref="index0002"'),
        greaterThan(opf.indexOf('idref="index0001"')),
      );
      expect(read('OEBPS/toc.ncx'), contains('index_0001.xhtml'));
      expect(
        read('OEBPS/content/index_0002.xhtml'),
        contains('resources/0002.png'),
      );
      expect(zip.findFile('OEBPS/content/resources/0002.png')!.content, data);
      expect(zip.files.where((f) => f.name.endsWith('.png')), hasLength(2));
    },
  );
}
