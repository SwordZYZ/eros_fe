import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/item/controller/galleryitem_controller.dart';
import 'package:eros_fe/pages/item/gallery_item_flow.dart';
import 'package:eros_fe/pages/item/gallery_item_flow_large.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';
import 'package:waterfall_flow/waterfall_flow.dart';

import 'gallery_viewport_center.dart';

class EhWaterfallFlow extends StatelessWidget {
  const EhWaterfallFlow(
    this.galleryProviders,
    this.tabTag, {
    this.next,
    this.lastComplete,
    this.large = false,
    this.centerKey,
    this.lastTopItemIndex,
    super.key,
  });

  final List<GalleryProvider> galleryProviders;
  final dynamic tabTag;
  final String? next;
  final VoidCallback? lastComplete;
  final bool large;
  final Key? centerKey;
  final int? lastTopItemIndex;

  EhSettingService get _ehSettingService => Get.find();

  @override
  Widget build(BuildContext context) {
    final double _padding = large
        ? EHConst.waterfallFlowLargeCrossAxisSpacing
        : EHConst.waterfallFlowCrossAxisSpacing;

    final crossAxisSpacing = large
        ? EHConst.waterfallFlowLargeCrossAxisSpacing
        : EHConst.waterfallFlowCrossAxisSpacing;

    final mainAxisSpacing = large
        ? EHConst.waterfallFlowLargeMainAxisSpacing
        : EHConst.waterfallFlowMainAxisSpacing;

    return SliverPadding(
      padding: EdgeInsets.all(_padding),
      sliver: _keepAnchorDuringDrag(
        SliverWaterfallFlow(
          key: key,
          gridDelegate: SliverWaterfallFlowDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: getMaxCrossAxisExtent(),
            crossAxisSpacing: crossAxisSpacing,
            mainAxisSpacing: mainAxisSpacing,
            lastChildLayoutTypeBuilder: (int index) =>
                index == galleryProviders.length
                ? LastChildLayoutType.foot
                : LastChildLayoutType.none,
          ),
          delegate: SliverChildBuilderDelegate((
            BuildContext context,
            int index,
          ) {
            if (galleryProviders.length - 1 < index) {
              return const SizedBox.shrink();
            }

            if (index == galleryProviders.length - 1 &&
                (next?.isNotEmpty ?? false)) {
              // 加载完成最后一项的回调
              lastComplete?.call();
            }

            final GalleryProvider _provider = galleryProviders[index];
            GalleryItemController.bindToCard(_provider);

            final itemKey = index == lastTopItemIndex
                ? centerKey
                : ValueKey(_provider.gid);
            // A column change remounts masonry children. The card must lay
            // out its real content and height on the first frame.
            return GalleryViewportCard(
              gid: _provider.gid ?? '',
              index: index,
              child: large
                  ? GalleryItemFlowLarge(
                      key: itemKey,
                      galleryProvider: _provider,
                      tabTag: tabTag,
                    )
                  : GalleryItemFlow(
                      key: itemKey,
                      galleryProvider: _provider,
                      tabTag: tabTag,
                    ),
            );
          }, childCount: galleryProviders.length),
        ),
      ),
    );
  }

  Widget _keepAnchorDuringDrag(Widget sliver) {
    if (!large) return sliver;
    return GalleryViewportMasonry(
      itemCount: galleryProviders.length,
      galleryIdAt: (index) => galleryProviders[index].gid,
      sliver: sliver,
    );
  }

  double getMaxCrossAxisExtent() {
    if (large) {
      final itemConfig = _ehSettingService.getItemConfig(
        ListModeEnum.waterfallLarge,
      );
      const defaultMaxCrossAxisExtent =
          EHConst.waterfallFlowLargeMaxCrossAxisExtent;
      if (itemConfig?.enableCustomWidth ?? false) {
        return itemConfig?.customWidth?.toDouble() ?? defaultMaxCrossAxisExtent;
      } else {
        return defaultMaxCrossAxisExtent;
      }
    } else {
      final itemConfig = _ehSettingService.getItemConfig(
        ListModeEnum.waterfall,
      );
      final defaultMaxCrossAxisExtent = Get.context!.isPhone
          ? EHConst.waterfallFlowMaxCrossAxisExtent
          : EHConst.waterfallFlowMaxCrossAxisExtentTablet;
      if (itemConfig?.enableCustomWidth ?? false) {
        return itemConfig?.customWidth?.toDouble() ?? defaultMaxCrossAxisExtent;
      } else {
        return defaultMaxCrossAxisExtent;
      }
    }
  }
}
