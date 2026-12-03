import 'package:get/get.dart';

String get searchPageCtrlTag => Get.find<ControllerTagService>().currentSearchTag;

String get pageCtrlTag => Get.find<ControllerTagService>().currentGalleryTag;

class ControllerTagService extends GetxService {
  final _galleryRoutes = <({Object entry, String gid, String tag})>[];

  String get currGid => _galleryRoutes.isEmpty ? '' : _galleryRoutes.last.gid;
  String get currentGalleryTag =>
      _galleryRoutes.isEmpty ? '' : _galleryRoutes.last.tag;

  Object pushPageCtrl({String? gid, String? tag}) {
    final entry = Object();
    _galleryRoutes.add((entry: entry, gid: gid ?? '', tag: tag ?? gid ?? ''));
    return entry;
  }

  void popPageCtrl({Object? entry}) {
    final index = entry == null
        ? _galleryRoutes.length - 1
        : _galleryRoutes.indexWhere((route) => identical(route.entry, entry));
    if (index >= 0) _galleryRoutes.removeAt(index);
  }

  final _searchTags = <String>[];
  int _nextSearchTag = 0;
  String get currentSearchTag => _searchTags.isEmpty ? '0' : _searchTags.last;

  String pushSearchPageCtrl() {
    final tag = (++_nextSearchTag).toString();
    _searchTags.add(tag);
    return tag;
  }

  void popSearchPageCtrl(String tag) {
    _searchTags.remove(tag);
  }
}
