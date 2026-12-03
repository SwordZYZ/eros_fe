import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/pages/gallery/gallery_repository.dart';
import 'package:get/get.dart';

import 'controller/archiver_controller.dart';
import 'controller/comment_controller.dart';
import 'controller/gallery_fav_controller.dart';
import 'controller/gallery_page_controller.dart';
import 'controller/rate_controller.dart';
import 'controller/taginfo_controller.dart';
import 'controller/torrent_controller.dart';

void initPageController({String? tag}) {
  final galleryTag = tag ?? pageCtrlTag;
  Get.lazyPut(() => CommentController(galleryTag: galleryTag), tag: galleryTag);

  Get.lazyPut(() => RateController(galleryTag: galleryTag), tag: galleryTag);

  Get.lazyPut(() => TorrentController(galleryTag: galleryTag), tag: galleryTag);

  Get.lazyPut(() => ArchiverController(galleryTag: galleryTag), tag: galleryTag);

  Get.lazyPut(() => GalleryFavController(galleryTag: galleryTag), tag: galleryTag);

  Get.lazyPut(() => TagInfoController(galleryTag: galleryTag), tag: galleryTag);
}

void deletePageController({String? tag}) {
  if (tag == null) return;
  Get.delete<CommentController>(tag: tag);
  Get.delete<RateController>(tag: tag);
  Get.delete<TorrentController>(tag: tag);
  Get.delete<ArchiverController>(tag: tag);
  Get.delete<GalleryFavController>(tag: tag);
  Get.delete<TagInfoController>(tag: tag);
  Get.delete<GalleryPageController>(tag: tag);
  Get.delete<GalleryRepository>(tag: tag);
}
