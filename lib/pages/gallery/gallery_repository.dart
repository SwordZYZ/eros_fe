import '../../models/gallery_provider.dart';

class GalleryRepository {
  GalleryRepository({
    this.tabTag,
    this.item,
    this.url,
    this.jumpSer,
  });

  final dynamic tabTag;
  final GalleryProvider? item;
  final String? url;
  final int? jumpSer;
}

/// The route and pending page request for a right-pane page link.
typedef GalleryPageLinkRoute = ({
  String gid,
  String tag,
  int page,
  bool Function()? canOpen,
});
