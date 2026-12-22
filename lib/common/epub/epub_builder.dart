import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as pimage;
import 'package:jinja/jinja.dart';
import 'package:mime/mime.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:path/path.dart' as path;

Future<void> compactEpub((String, String) input) async {
  final (output, directory) = input;
  final encoder = ZipFileEncoder()..create(output);
  try {
    // EPUB readers identify the file by its first, uncompressed entry.
    await encoder.addFile(
      File(path.join(directory, 'mimetype')),
      'mimetype',
      ZipFileEncoder.STORE,
    );
    for (final entity in Directory(
      directory,
    ).listSync(recursive: true, followLinks: false)) {
      if (entity is File && path.basename(entity.path) != 'mimetype') {
        final relative = path.relative(entity.path, from: directory);
        await encoder.addFile(entity, path.posix.joinAll(path.split(relative)));
      }
    }
  } finally {
    await encoder.close();
  }
}

Future<void> buildEpub(
  GalleryTask task,
  List<String> pages,
  String tempPath,
) async {
  final metaPath = path.join(tempPath, 'META-INF');
  _createDir(metaPath);

  // OEBPS 目录创建
  final oebpsPath = path.join(tempPath, 'OEBPS');
  _createDir(oebpsPath);

  final contentPath = path.join(oebpsPath, 'content');
  _createDir(contentPath);

  final resourcesPath = path.join(contentPath, 'resources');
  _createDir(resourcesPath);

  // mimetype
  final fileMimetype = File(path.join(tempPath, 'mimetype'));
  fileMimetype.writeAsStringSync('application/epub+zip');

  // css 创建
  final cssText = await rootBundle.loadString(
    'assets/templates/epub/OEBPS/content/resources/index_0.css',
  );
  final fileCss = File(path.join(resourcesPath, 'index_0.css'));
  fileCss.writeAsStringSync(cssText);

  // container
  final containerText = await rootBundle.loadString(
    'assets/templates/epub/META-INF/container.xml',
  );
  final fileContainer = File(path.join(metaPath, 'container.xml'));
  fileContainer.writeAsStringSync(containerText);

  final imageData = await File(pages.first).readAsBytes();
  const coverName = 'cover.jpg';
  final fileNameList = <Map<String, String>>[];
  for (final file in pages) {
    final stem = (fileNameList.length + 1).toString().padLeft(4, '0');
    final header = await File(
      file,
    ).openRead(0, 32).expand((chunk) => chunk).toList();
    final mime = lookupMimeType(file, headerBytes: header);
    final ext = switch (mime) {
      'image/jpeg' => '.jpg',
      'image/png' => '.png',
      'image/gif' => '.gif',
      'image/webp' => '.webp',
      _ => path.extension(file).toLowerCase(),
    };
    if (!RegExp(r'^\.[a-z0-9]+$').hasMatch(ext)) {
      throw const FormatException('Invalid image extension');
    }
    final name = '$stem$ext';
    await File(file).copy(path.join(resourcesPath, name));
    fileNameList.add({
      'withoutExtension': stem,
      'name': name,
      'extension': ext == '.jpg' ? 'jpeg' : ext.substring(1),
    });
  }

  final image = pimage.decodeImage(imageData);
  if (image == null) {
    throw EhError(error: 'read image error');
  }

  final paletteGenerator = await PaletteGenerator.fromImageProvider(
    MemoryImage(imageData),
    maximumColorCount: 20,
  );

  // 获取主色
  final dColor = paletteGenerator.darkMutedColor?.color ?? Colors.black;

  final backgroundColor = pimage.ColorRgba8(
    dColor.red,
    dColor.green,
    dColor.blue,
    dColor.alpha,
  );

  final cover = _buildCover(image, backgroundColor);

  logger.d('${cover.width} ${cover.height}');

  final coverImage = pimage.encodeJpg(cover, quality: 80);

  File(path.join(resourcesPath, coverName)).writeAsBytesSync(coverImage);

  // 模板操作
  final environment = Environment();

  // index 模板内容读取
  final indexTemplateText = await rootBundle.loadString(
    'assets/templates/epub/OEBPS/content/index.html.tpl',
  );
  final indexTemplate = environment.fromString(indexTemplateText);

  // metadata 模板内容读取
  final metadataTemplateText = await rootBundle.loadString(
    'assets/templates/epub/OEBPS/metadata.xml.tpl',
  );
  final metadataTemplate = environment.fromString(metadataTemplateText);

  // toc 模板内容读取
  final tocTemplateText = await rootBundle.loadString(
    'assets/templates/epub/OEBPS/toc.ncx.tpl',
  );
  final tocTemplate = environment.fromString(tocTemplateText);

  final title = htmlEscape.convert(task.title);
  final uid = 'urn:eros:gallery:${task.gid}';
  // 写入index
  for (final _imgFile in fileNameList) {
    final _xhtml = indexTemplate.render({
      'fileName': _imgFile['name'],
      'title': title,
    });
    final _xhtmlFile = File(
      path.join(contentPath, 'index_${_imgFile['withoutExtension']}.xhtml'),
    );
    _xhtmlFile.createSync(recursive: true);
    _xhtmlFile.writeAsStringSync('$_xhtml');
  }

  // 写入 metadata.opf
  final metadata = metadataTemplate.render({
    'title': title,
    'language': 'und',
    'uid': uid,
    'fileNameList': fileNameList,
    'coverName': coverName,
    'coverExtension': path.extension(coverName) == '.jpg'
        ? 'jpeg'
        : path.extension(coverName).split('.').last.toLowerCase(),
  });
  final metadataFile = File(path.join(oebpsPath, 'metadata.opf'));
  metadataFile.createSync();
  metadataFile.writeAsStringSync(metadata);

  // 写入 toc.ncx
  final toc = tocTemplate.render({'title': title, 'uid': uid});
  final tocFile = File(path.join(oebpsPath, 'toc.ncx'));
  tocFile.createSync();
  tocFile.writeAsStringSync('$toc');
}

enum CoverTransformType {
  // 缩放
  resize,

  // 高宽比低于最大值，大于目标，按宽度缩放后，裁切高度
  cropHeight,

  // 高宽比低于目标，大于最小值，按高度缩放后，裁切宽度
  cropWidth,

  // 按宽度缩放后，填充高度
  fillHeight,

  // 高宽比超出最大值，按高度缩放后，填充宽度
  fillWidth,
}

pimage.Image _buildCover(pimage.Image image, pimage.Color backgroundColor) {
  pimage.Image cover = image;

  const coverAspectRatio = 3 / 2;
  const maxAspectRatio = 16 / 9;
  const minAspectRatio = 1.0;

  const coverWidth = 600;
  final coverHeight = (coverWidth * coverAspectRatio).round();

  // 源图片高宽比
  final double _aspectRatio = image.height / image.width;

  CoverTransformType _transformType = CoverTransformType.resize;

  if (_aspectRatio > maxAspectRatio) {
    // 高宽比超出最大值，按高度缩放后，填充宽度
    _transformType = CoverTransformType.fillWidth;
  } else if (_aspectRatio <= maxAspectRatio &&
      _aspectRatio > coverAspectRatio) {
    // 高宽比低于最大值，大于目标，按宽度缩放后，裁切高度
    _transformType = CoverTransformType.cropHeight;
  } else if (_aspectRatio == coverAspectRatio) {
    // 目标比例一致， 只进行缩放
    _transformType = CoverTransformType.resize;
  } else if (_aspectRatio < coverAspectRatio &&
      _aspectRatio >= minAspectRatio) {
    // 高宽比低于目标，大于最小值，按高度缩放后，裁切宽度
    _transformType = CoverTransformType.cropWidth;
  } else if (_aspectRatio < minAspectRatio) {
    // 高宽比低于最小值，按宽度缩放后，填充高度
    _transformType = CoverTransformType.fillHeight;
  }

  switch (_transformType) {
    case CoverTransformType.resize:
      // 只进行缩放
      cover = pimage.copyResize(
        cover,
        width: coverWidth,
        interpolation: pimage.Interpolation.cubic,
      );
      break;
    case CoverTransformType.cropHeight:
      // 按宽度缩放后，裁切高度
      // 按照 coverWidth copyResize
      cover = pimage.copyResize(
        cover,
        width: coverWidth,
        interpolation: pimage.Interpolation.cubic,
      );

      final int _cropHeight = (cover.height - coverHeight) ~/ 2;
      cover = pimage.copyCrop(
        cover,
        x: 0,
        y: _cropHeight,
        width: cover.width,
        height: coverHeight,
      );
      break;
    case CoverTransformType.cropWidth:
      // 裁切宽度超过的部分
      // 按照 coverHeight copyResize
      cover = pimage.copyResize(
        cover,
        height: coverHeight,
        interpolation: pimage.Interpolation.cubic,
      );

      // 裁切宽度
      final int _cropWidth = (cover.width - coverWidth) ~/ 2;
      cover = pimage.copyCrop(
        cover,
        x: _cropWidth,
        y: 0,
        width: coverWidth,
        height: cover.height,
      );
      break;
    case CoverTransformType.fillHeight:
      // 按照 coverWidth copyResize
      cover = pimage.copyResize(
        cover,
        width: coverWidth,
        interpolation: pimage.Interpolation.cubic,
      );

      // 填充
      cover = pimage.copyExpandCanvas(
        cover,
        newWidth: coverWidth,
        newHeight: coverHeight,
        backgroundColor: backgroundColor,
      );

      break;
    case CoverTransformType.fillWidth:
      // 按照 coverHeight copyResize
      cover = pimage.copyResize(
        cover,
        height: coverHeight,
        interpolation: pimage.Interpolation.cubic,
      );
      // 填充
      cover = pimage.copyExpandCanvas(
        cover,
        newWidth: coverWidth,
        newHeight: coverHeight,
        backgroundColor: backgroundColor,
      );
      break;
  }

  return cover;
}

void _createDir(String path) {
  final _dir = Directory(path);
  if (!_dir.existsSync()) {
    _dir.createSync(recursive: true);
  }
}
