import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/route/back_destination_title.dart';
import 'package:eros_fe/route/right_pane_navigator.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/pages/gallery/gallery_repository.dart';
import 'package:eros_fe/pages/gallery/comm.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/gallery/view/const.dart';
import 'package:eros_fe/pages/gallery/view/gallery_widget.dart';
import 'package:eros_fe/pages/gallery/view/sliver/gallery_page_sliver.dart';
import 'package:eros_fe/widget/cupertino/eh_page_scaffold.dart';
import 'package:eros_fe/utils/toast.dart';
import 'package:eros_fe/widget/cupertino/window_aware_toolbar.dart';
import 'package:eros_fe/widget/cupertino/window_control_insets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_easyrefresh/easy_refresh.dart';
import 'package:get/get.dart';
import 'package:keframe/keframe.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sliver_tools/sliver_tools.dart';

import 'header_sliver.dart';
import 'slivers.dart';

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key, this.gid});

  final String? gid;

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> {
  late final GalleryPageController _controller;
  late final String _tag;
  bool _routeScoped = false;
  bool _initialized = false;

  GalleryPageState get pageState => _controller.gState;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final route = ModalRoute.of(context);
      final argument = route?.settings.arguments;
      _routeScoped = widget.gid == null &&
          (argument is String || argument is GalleryPageLinkRoute);
      _tag = switch (argument) {
        GalleryPageLinkRoute link => link.tag,
        String tag when _routeScoped => tag,
        _ => widget.gid ?? pageCtrlTag,
      };
      Get.lazyPut<GalleryPageController>(
        () => GalleryPageController(routeGid: _tag, routeScoped: _routeScoped),
        tag: _tag,
        fenix: !_routeScoped,
      );
      _controller = Get.find(tag: _tag);
      initPageController(tag: _tag);
      if (route != null && argument is GalleryPageLinkRoute) {
        final pane = route.navigator?.context;
        final parentRoute = pane == null ? null : ModalRoute.of(pane);
        _controller.requestReadPage(
          argument.page,
          canOpen: () => route.isCurrent &&
              (parentRoute?.isCurrent ?? true) &&
              (argument.canOpen?.call() ?? true),
        );
      }
    }
    _controller.scrollController = PrimaryScrollController.of(context);
  }

  @override
  void dispose() {
    if (_routeScoped) {
      Get.delete<GalleryPageController>(tag: _tag);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showSubtitleBelowBar = WindowAwareToolbar.isEnabled(context) ||
        (!kIsWeb &&
            defaultTargetPlatform == TargetPlatform.iOS &&
            MediaQuery.orientationOf(context) == Orientation.landscape);

    Widget body = CustomScrollView(
      cacheExtent: 1000,
      controller: GetPlatform.isDesktop ? _controller.scrollController : null,
      slivers: [
        GalleryNavigationBar(
          controller: _controller,
          showLargeSubtitle: !showSubtitleBelowBar,
        ),
        EhCupertinoSliverRefreshControl(onRefresh: _controller.handOnRefresh),
        if (showSubtitleBelowBar)
          SliverToBoxAdapter(
            child: _GallerySubtitle(tag: _tag, belowNavigationBar: true),
          ),
        GalleryHeadTile(controller: _controller),
        GalleryBody(controller: _controller),
      ],
    );

    body = SizeCacheWidget(
      child: EasyRefresh(
        enableControlFinishRefresh: false,
        enableControlFinishLoad: false,
        onLoad: () async {
          if (pageState.images.isNotEmpty) {
            Get.toNamed(
              EHRoutes.galleryAllThumbnails,
              id: RightPaneNavigator.idFor(context),
            );
          }
        },
        footer: BezierBounceFooter(
          backgroundColor: Colors.transparent,
          color: CupertinoColors.inactiveGray,
        ),
        child: body,
      ),
    );

    return EhPageScaffold(child: body);
  }
}

class GalleryNavigationBar extends StatelessWidget {
  const GalleryNavigationBar({
    super.key,
    required this.controller,
    this.showLargeSubtitle = true,
  });
  final GalleryPageController controller;
  final bool showLargeSubtitle;

  GalleryPageState get pageState => controller.gState;

  @override
  Widget build(BuildContext context) {
    final GalleryProvider? provider = pageState.galleryProvider;
    BackDestinationTitle.register(context, pageState.mainTitle);
    final backLabel = NavigationBackLabel.of(context);
    final leading = NavigationBackLabel.longTitleButton(backLabel);
    final subtitle = showLargeSubtitle
        ? _GallerySubtitle(tag: controller.galleryTag)
        : const SizedBox.shrink();
    final title = Obx(
        () {
          Widget coverOpacity = AnimatedOpacity(
            opacity: pageState.hideNavigationBtn ? 0.0 : 1.0,
            duration: 300.milliseconds,
            curve: Curves.ease,
            child: GetBuilder<GalleryPageController>(
              id: GetIds.PAGE_VIEW_HEADER,
              tag: controller.galleryTag,
              builder: (logic) {
                return NavigationBarImage(
                  imageUrl: logic.gState.galleryProvider?.imgUrl ?? '',
                  scrollController: logic.scrollController,
                );
              },
            ),
          );

          return coverOpacity;
        },
      );
    final actions = Obx(() {
        bool isRefresh = false;
        Widget buttons = Row(
          key: const ValueKey('buttons'),
          mainAxisSize: MainAxisSize.min,
          children: [
            // Refresh button
            if (GetPlatform.isDesktop)
              StatefulBuilder(builder: (context, setState) {
                return CupertinoButton(
                  padding: const EdgeInsets.all(0),
                  minSize: 40,
                  child: isRefresh
                      ? const CupertinoActivityIndicator(
                          radius: 12,
                        )
                      : const MouseRegionClick(
                          child: Icon(
                            CupertinoIcons.arrow_clockwise,
                            size: 24,
                          ),
                        ),
                  onPressed: () async {
                    setState(() {
                      isRefresh = true;
                    });
                    try {
                      await controller.handOnRefresh();
                    } finally {
                      setState(() {
                        isRefresh = false;
                      });
                    }
                  },
                );
              }),

            CupertinoButton(
              padding: const EdgeInsets.all(0),
              minSize: 38,
              child: const MouseRegionClick(
                child: Icon(CupertinoIcons.tag_circle, size: 28),
              ),
              onPressed: () {
                controller.addTag(context);
              },
            ),
            Builder(
              builder: (buttonContext) => CupertinoButton(
                padding: const EdgeInsets.only(bottom: 4),
                minSize: 38,
                child: const MouseRegionClick(
                  child: Icon(CupertinoIcons.share, size: 26),
                ),
                onPressed: provider == null
                    ? null
                    : () async {
                        final box = buttonContext.findRenderObject() as RenderBox;
                        final origin = box.localToGlobal(Offset.zero) & box.size;
                        final uri = Uri.parse(
                          '${Api.getBaseUrl()}/g/${provider.gid}/${provider.token}',
                        );
                        try {
                          await SharePlus.instance.share(
                            ShareParams(uri: uri, sharePositionOrigin: origin),
                          );
                        } catch (error, stack) {
                          logger.e('Gallery share failed', error: error, stackTrace: stack);
                          showToast(error.toString());
                        }
                      },
              ),
            ),
          ],
        );

        Widget gt = GalleryTrailing(
          firstChild: buttons,
          secondChild: Row(
            key: const ValueKey('ReadButton'),
            mainAxisSize: MainAxisSize.min,
            children: [
              ReadButton(
                gid: provider?.gid ?? '0',
                galleryTag: controller.galleryTag,
              ).paddingOnly(right: 4),
            ],
          ),
          crossFadeState: pageState.hideNavigationBtn
              ? CrossFadeState.showFirst
              : CrossFadeState.showSecond,
          duration: 300.milliseconds,
        );

        return gt;
      });

    if (WindowAwareToolbar.isEnabled(context)) {
      return PinnedHeaderSliver(
        child: WindowAwareToolbar(
          title: title,
          enabled: true,
          trailing: actions,
          useNavigationBackLabel: true,
          padding: const EdgeInsetsDirectional.only(end: 10),
        ),
      );
    }

    if (WindowControlInsets.of(context).horizontal > 0) {
      return CupertinoSliverNavigationBar(
        automaticallyImplyLeading: false,
        automaticallyImplyTitle: false,
        padding: EdgeInsetsDirectional.zero,
        largeTitle: subtitle,
        middle: const SizedBox.shrink(),
        leading: WindowAwareToolbarContent(
          title: title,
          trailing: actions,
          useNavigationBackLabel: true,
          padding: const EdgeInsetsDirectional.only(end: 10),
        ),
      );
    }

    return CupertinoSliverNavigationBar(
      previousPageTitle: leading == null ? backLabel : '',
      leading: leading,
      padding: NavigationBackLabel.padding(
        const EdgeInsetsDirectional.only(end: 10), leading,
      ),
      largeTitle: subtitle,
      middle: title,
      trailing: actions,
    );
  }
}

class _GallerySubtitle extends StatelessWidget {
  const _GallerySubtitle({required this.tag, this.belowNavigationBar = false});

  final String tag;

  final bool belowNavigationBar;

  @override
  Widget build(BuildContext context) {
    return GetBuilder<GalleryPageController>(
      id: GetIds.PAGE_VIEW_HEADER,
      tag: tag,
      builder: (logic) => Obx(() {
        final subtitle = logic.gState.subTitle;
        if (subtitle.trim().isEmpty) {
          return const SizedBox.shrink();
        }
        final text = SelectionArea(
          child: Text(
            subtitle,
            textAlign: TextAlign.start,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              height: 1.2,
              color: CupertinoDynamicColor.resolve(
                CupertinoColors.secondaryLabel,
                context,
              ),
              fontWeight: FontWeight.normal,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
        return belowNavigationBar
            ? SafeArea(
                top: false,
                bottom: false,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 4),
                  child: text,
                ),
              )
            : text;
      }),
    );
  }
}

class GalleryHeadTile extends StatelessWidget {
  const GalleryHeadTile({Key? key, required this.controller}) : super(key: key);

  final GalleryPageController controller;

  GalleryPageState get pageState => controller.gState;

  @override
  Widget build(BuildContext context) {
    final GalleryProvider? provider = pageState.galleryProvider;
    final dynamic tabTag = pageState.galleryRepository?.tabTag;
    return MultiSliver(children: [
      if (pageState.fromUrl)
        GallerySliverSafeArea(
          child: GalleryObxSliver(
            (state) => GalleryHeaderSliver(
              initGalleryProvider: state,
              pageController: controller,
              tabTag: tabTag,
            ),
            pageController: controller,
          ),
        )
      else if (provider != null)
        GallerySliverSafeArea(
          child: GalleryHeaderSliver(
            initGalleryProvider: provider,
            pageController: controller,
            tabTag: tabTag,
          ),
        ),
    ]);
  }
}

class GalleryBody extends StatelessWidget {
  const GalleryBody({super.key, required this.controller});

  final GalleryPageController controller;

  EhSettingService get _ehSettingService => Get.find();

  GalleryPageState get pageState => controller.gState;

  @override
  Widget build(BuildContext context) {
    return GalleryObxSliver(
      (GalleryProvider state) {
        return GallerySliverSafeArea(
          child: MultiSliver(children: [
            GalleryActions(controller: controller, provider: state),
            if (_ehSettingService.showGalleryTags) TagTile(provider: state),
            ChapterTile(controller: controller, provider: state),
            if (_ehSettingService.showComments)
              CommentTile(controller: controller, provider: state),
            if (!_ehSettingService.hideGalleryThumbnails)
              ThumbTile(
                controller: controller,
                provider: state,
                horizontal: _ehSettingService.horizontalThumbnails,
              )
            else
              const MorePreviewButton(hasMorePreview: true),
          ]),
        );
      },
      showLoading: true,
      pageController: controller,
    );
  }
}

class TagTile extends StatelessWidget {
  const TagTile({super.key, required this.provider, this.pageController});
  final GalleryProvider provider;
  final GalleryPageController? pageController;

  @override
  Widget build(BuildContext context) {
    return MultiSliver(children: [
      MiniTitle(title: L10n.of(context).tags),
      SliverPadding(
        padding: const EdgeInsets.only(
          left: kPadding,
          right: kPadding,
          bottom: 20,
        ),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              return TagGroupItem(
                  tagGroupData: (provider.tagGroup ?? [])[index]);
            },
            childCount: (provider.tagGroup ?? []).length,
          ),
        ),
      ),
    ]);
  }
}

class ChapterTile extends StatelessWidget {
  const ChapterTile({
    super.key,
    required this.provider,
    required this.controller,
  });

  final GalleryProvider provider;
  final GalleryPageController controller;

  @override
  Widget build(BuildContext context) {
    return MultiSliver(children: [
      if (provider.chapter?.isNotEmpty ?? false)
        MiniTitle(title: L10n.of(context).chapter),
      Container(
        padding: EdgeInsets.only(
            bottom: (provider.chapter?.isNotEmpty ?? false) ? 20 : 0),
        child: ChapterGridView(
          controller: controller,
          chapter: provider.chapter,
          maxLine: 3,
        ),
      ),
    ]);
  }
}

class CommentTile extends StatelessWidget {
  const CommentTile({
    super.key,
    required this.provider,
    required this.controller,
  });
  final GalleryProvider provider;
  final GalleryPageController controller;

  @override
  Widget build(BuildContext context) {
    return MultiSliver(children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () =>
            Get.toNamed(
              EHRoutes.galleryComment,
              arguments: controller.galleryTag,
              id: RightPaneNavigator.idFor(context),
            ),
        child: Row(
          children: [
            MiniTitle(title: L10n.of(context).gallery_comments),
            const Spacer(),
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.only(
          left: kPadding,
          right: kPadding,
          bottom: 20,
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.deferToChild,
          onTap: () => Get.toNamed(
            EHRoutes.galleryComment,
            arguments: controller.galleryTag,
            id: RightPaneNavigator.idFor(context),
          ),
          child: Obx(() {
            return TopCommentEx(
              galleryTag: controller.galleryTag,
              key: ValueKey(
                  controller.gState.comments.map((e) => e.id).join('')),
              comments: controller.gState.comments,
              uploader: controller.gState.galleryProvider?.uploader,
            );
          }),
        ),
      ),
    ]);
  }
}

class ThumbTile extends StatelessWidget {
  const ThumbTile({
    super.key,
    required this.provider,
    required this.controller,
    this.horizontal = false,
  });
  final GalleryProvider provider;
  final GalleryPageController controller;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final pageState = controller.gState;

    if (horizontal) {
      return MultiSliver(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Get.toNamed(
                EHRoutes.galleryAllThumbnails,
                id: RightPaneNavigator.idFor(context),
              );
            },
            child: Row(
              children: [
                MiniTitle(title: L10n.of(context).thumbnails),
                const Spacer(),
              ],
            ),
          ),
          ThumbHorizontalList(
            images: pageState.firstPageImage,
            gid: provider.gid ?? '',
            referer: controller.gState.url,
          ),
        ],
      );
    } else {
      return MultiSliver(children: [
        SliverPadding(
          padding: const EdgeInsets.only(
            left: kPadding,
            right: kPadding,
            bottom: 20,
          ),
          sliver: ThumbSliverGrid(
            images: pageState.firstPageImage,
            gid: provider.gid ?? '',
            referer: controller.gState.url,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: MorePreviewButton(hasMorePreview: pageState.hasMoreImage),
        ),
      ]);
    }
  }
}
