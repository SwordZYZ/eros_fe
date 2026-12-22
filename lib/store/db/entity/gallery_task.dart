import 'package:copy_with_extension/copy_with_extension.dart';
import 'package:eros_fe/common/global.dart';
import 'package:get/get.dart';
import 'package:isar_community/isar.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:path/path.dart' as path;

part 'gallery_task.g.dart';

// Older downloads appended an encoded gallery name directly to the picked
// tree. ExternalStorageProvider needs the parent tree and a child document ID.
String _galleryDirectory(String value) {
  const prefix = 'content://com.android.externalstorage.documents/tree/';
  if (!value.startsWith(prefix)) {
    return value;
  }
  final uri = Uri.tryParse(value);
  if (uri == null || uri.hasQuery || uri.hasFragment) {
    return value;
  }
  try {
    final parts = uri.pathSegments;
    if (parts.length != 2 || parts.first != 'tree') {
      return value;
    }
    final id = parts.last;
    final colon = id.indexOf(':');
    final slash = id.lastIndexOf('/');
    if (colon <= 0 || slash <= colon || id.contains('\u0000')) {
      return value;
    }
    final names = id.substring(colon + 1).split('/');
    if (names.any((name) => name.isEmpty || name == '.' || name == '..')) {
      return value;
    }
    final tree = Uri.encodeComponent(id.substring(0, slash));
    return '$prefix$tree/document/${Uri.encodeComponent(id)}';
  } on FormatException {
    return value;
  }
}

@CopyWith()
@JsonSerializable()
@Collection()
class GalleryTask {
  GalleryTask({
    required this.gid,
    required this.token,
    this.url,
    required this.title,
    required this.dirPath,
    required this.fileCount,
    this.completCount,
    this.status,
    this.coverImage,
    this.addTime,
    this.coverUrl,
    this.rating,
    this.category,
    this.uploader,
    this.jsonString,
    this.tag,
    this.downloadOrigImage,
    this.showKey,
  });

  factory GalleryTask.fromJson(Map<String, dynamic> json) =>
      _$GalleryTaskFromJson(json);

  Map<String, dynamic> toJson() => _$GalleryTaskToJson(this);

  // @primaryKey
  @Index(unique: true, replace: true)
  final Id gid;
  final String token;
  final String? url;
  final String title;
  final String? dirPath;
  final int fileCount;
  final int? completCount;
  final int? status;
  final String? coverImage;
  final int? addTime;
  final String? coverUrl;
  final double? rating;
  final String? category;
  final String? uploader;
  final String? jsonString;
  final String? tag;
  final bool? downloadOrigImage;
  final String? showKey;

  String? get realDirPath {
    if (dirPath == null) {
      return dirPath;
    }
    if (GetPlatform.isIOS) {
      final List<String> pathList = path.split(dirPath!).reversed.toList();
      // logger.t('$pathList');
      return path.join(Global.appDocPath, pathList[1], pathList[0]);
    } else {
      return _galleryDirectory(dirPath!);
    }
  }

  @override
  String toString() {
    return 'GalleryTask{gid: $gid, token: $token, url: $url, title: $title, dirPath: $dirPath, fileCount: $fileCount, completCount: $completCount, status: $status, coverImage: $coverImage, addTime: $addTime, coverUrl: $coverUrl, rating: $rating, category: $category, uploader: $uploader, jsonString: $jsonString, tag: $tag, downloadOrigImage: $downloadOrigImage, showKey: $showKey}';
  }
}
