import 'package:get/get.dart';

// String get pageCtrlTag =>
//     Get.find<ControllerTagService>().pageCtrlDepth.toString();

String get searchPageCtrlTag =>
    Get.find<ControllerTagService>().searchPageCtrlDepth.toString();

String get pageCtrlTag => Get.find<ControllerTagService>().currGid;
// String get searchPageCtrlTag => Get.find<ControllerTagService>().currSearchText;

class ControllerTagService extends GetxService {
  final pageGids = <String>[];
  final _galleryEntries = <Object>[];
  String get currGid => pageGids.isNotEmpty ? pageGids.last : '';

  /// [pageCtrlDepth] 画廊页面的路由深度
  /// 用作控制器的唯一标识
  /// 画廊页会在路由中同时存在多个但是不会平行
  /// 所以使用该变量可获取当前深度的控制器实例
  int pageCtrlDepth = 0;

  // 路由入栈时 深度+1
  Object pushPageCtrl({String? gid}) {
    final entry = Object();
    pageCtrlDepth++;
    _galleryEntries.add(entry);
    pageGids.add(gid ?? '');
    return entry;
  }

  // 出栈 深度-1 放在onClose事件中
  void popPageCtrl({Object? entry}) {
    final index = entry == null
        ? _galleryEntries.length - 1
        : _galleryEntries.indexOf(entry);
    if (index < 0) return;
    _galleryEntries.removeAt(index);
    pageGids.removeAt(index);
    pageCtrlDepth--;
  }

  final searchTextList = <String>[];
  String get currSearchText => searchTextList.last;

  /// [searchPageCtrlDepth] 搜索页深度
  /// 作为控制器唯一标识
  int searchPageCtrlDepth = 0;

  void pushSearchPageCtrl({String? searchText}) {
    searchPageCtrlDepth++;
    if (searchText != null) {
      searchTextList.add(searchText);
    } else {
      searchTextList.add(searchPageCtrlDepth.toString());
    }
    // logger.d('pushSearchPageCtrl to $searchPageCtrlDepth');
  }

  void popSearchPageCtrl() {
    searchPageCtrlDepth--;
    searchTextList.removeLast();
    // logger.d('pushSearchPageCtrl to $searchPageCtrlDepth');
  }
}
