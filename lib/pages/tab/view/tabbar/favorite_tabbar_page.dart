import 'package:blur/blur.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/tab/controller/favorite/favorite_tabbar_controller.dart';
import 'package:eros_fe/pages/tab/controller/search_page_controller.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/widget/cupertino/eh_page_scaffold.dart';
import 'package:eros_fe/widget/cupertino/window_aware_toolbar.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:flutter/cupertino.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:keframe/keframe.dart';

import '../../comm.dart';
import '../constants.dart';
import 'favorite_sub_page.dart';

class FavoriteTabTabBarPage extends StatefulWidget {
  const FavoriteTabTabBarPage({super.key});

  @override
  State<FavoriteTabTabBarPage> createState() => _FavoriteTabTabBarPageState();
}

class _FavoriteTabTabBarPageState extends State<FavoriteTabTabBarPage> {
  final EhTabController ehTabController = EhTabController();
  final LinkScrollBarController linkScrollBarController =
      LinkScrollBarController();
  final controller = Get.find<FavoriteTabBarController>();
  late PageController pageController;

  final EhSettingService _ehSettingService = Get.find();

  @override
  void initState() {
    super.initState();
    pageController = PageController(initialPage: controller.index);
  }

  @override
  Widget build(BuildContext context) {
    final headerMaxHeight = context.mediaQueryPadding.top + groupHeaderMaxHeight;

    return Obx(() {
      final hideTopBarOnScroll = _ehSettingService.hideTopBarOnScroll;

      final scrollView =
          buildNestedScrollView(headerMaxHeight, hideTopBarOnScroll);

      return EhPageScaffold(
        // navigationBar: navigationBar,
        child: SizeCacheWidget(child: scrollView),
      );
    });
  }

  Widget _buildTopBar(
    BuildContext context,
    double offset,
    double maxExtentCallBackValue,
  ) {
    final navBarOpacity = 1.0 -
        (offset / (kMinInteractiveDimensionCupertino - 1)).clamp(0.0, 1.0);
    final customBarOpacity = navBarOpacity;
    return SizedBox(
      height: maxExtentCallBackValue,
      child: Stack(
        children: [
          getNavigationBar(context, opacity: navBarOpacity),
          Align(
            alignment: Alignment.bottomCenter,
            child: FavoriteTabBar(
              pageController: pageController,
              linkScrollBarController: linkScrollBarController,
              controller: controller,
              opacity: customBarOpacity,
            ),
          ),
        ],
      ),
    );
  }

  Widget buildNestedScrollView(
    double headerMaxHeight,
    bool hideTopBarOnScroll,
  ) {
    return ExtendedNestedScrollView(
      floatHeaderSlivers: true,
      onlyOneScrollInBody: true,
      headerSliverBuilder: (BuildContext context, bool innerBoxIsScrolled) {
        return [
          SliverOverlapAbsorber(
            handle: ExtendedNestedScrollView.sliverOverlapAbsorberHandleFor(
              context,
            ),
            sliver: SliverPersistentHeader(
              floating: true,
              pinned: true,
              delegate: FooSliverPersistentHeaderDelegate(
                builder: (context, offset, _) => _buildTopBar(
                  context,
                  offset,
                  headerMaxHeight,
                ),
                minHeight: hideTopBarOnScroll
                    ? context.mediaQueryPadding.top + groupTabBarHeight
                    : headerMaxHeight,
                maxHeight: headerMaxHeight,
              ),
            ),
          ),
        ];
      },
      body: buildBody(),
    );
  }

  Builder buildBody() {
    return Builder(builder: (context) {
      return GestureDetector(
        onPanDown: (e) {
          // 恢复启用 scrollToItem
          linkScrollBarController.enableScrollToItem();
        },
        child: Obx(() {
          final hideTopBarOnScroll = _ehSettingService.hideTopBarOnScroll;
          return PageView(
            key: ValueKey(controller.showBarsBtn), // 登录状态变化后能刷新
            controller: pageController,
            children: [
              ...controller.favcatList.map((e) => FavoriteSubPage(
                    favcat: e.favId,
                    pinned: !hideTopBarOnScroll,
                  )),
            ],
            onPageChanged: (index) {
              linkScrollBarController.scrollToItem(index);
              controller.onPageChanged(index);
            },
          );
        }),
      );
    });
  }

  Widget getNavigationBar(BuildContext context, {double? opacity}) {
    final useWindowToolbar = WindowAwareToolbar.isEnabled(context);
    return Obx(() {
      return WindowAwareToolbar(
        enabled: useWindowToolbar,
        appearance: CupertinoNavigationBar(
          border: null,
          backgroundColor: kEnableImpeller
              ? CupertinoTheme.of(context).barBackgroundColor.withOpacity(1)
              : null,
        ),
        transitionBetweenRoutes: false,
        padding: const EdgeInsetsDirectional.only(end: 4),
        title: Opacity(
          opacity: opacity ?? 1.0,
          child: GestureDetector(
            onTap: () => controller.scrollToTop(context),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    L10n.of(context).tab_favorite,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Obx(() {
                  if (controller.isBackgroundRefresh) {
                    return const CupertinoActivityIndicator(
                      radius: 10,
                    ).paddingSymmetric(horizontal: 8);
                  } else {
                    return const SizedBox();
                  }
                }),
              ],
            ),
          ),
        ),
        leading: Opacity(
          opacity: opacity ?? 1.0,
          child: controller.getLeading(
            context,
            applyWindowInset: !useWindowToolbar,
          ),
        ),
        trailing: Opacity(
          opacity: opacity ?? 1.0,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // 搜索按钮
              CupertinoButton(
                minSize: 40,
                padding: const EdgeInsets.all(0),
                child: const Icon(
                  // FontAwesomeIcons.magnifyingGlass,
                  CupertinoIcons.search,
                  size: 28,
                ),
                onPressed: () {
                  final bool fromTabItem = Get.find<TabHomeController>()
                          .tabMap[controller.heroTag ?? ''] ??
                      false;
                  NavigatorUtil.goSearchPage(
                      searchType: SearchType.favorite,
                      fromTabItem: fromTabItem);
                },
              ),
              CupertinoButton(
                padding: const EdgeInsets.all(0.0),
                minSize: 40,
                child: Stack(
                  alignment: Alignment.centerRight,
                  // mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // const Icon(
                    //   FontAwesomeIcons.arrowDownWideShort,
                    //   size: 20,
                    // ),
                    const Icon(
                      CupertinoIcons.sort_down,
                      size: 28,
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        controller.orderText,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                onPressed: () => controller.setOrder(context),
              ),
              Obx(() {
                if (controller.afterJump) {
                  return CupertinoButton(
                    minSize: 40,
                    padding: const EdgeInsets.all(0),
                    child: const Icon(
                      CupertinoIcons.arrow_up_circle,
                      size: 28,
                    ),
                    onPressed: () {
                      controller.jumpToTop();
                    },
                  );
                } else {
                  return const SizedBox();
                }
              }),
              CupertinoButton(
                minSize: 40,
                padding: const EdgeInsets.all(0),
                child: const Icon(
                  CupertinoIcons.arrow_uturn_down_circle,
                  size: 28,
                ),
                onPressed: () {
                  controller.showJumpDialog(context);
                },
              ),
              // PageSelectorButton(controller: controller),
            ],
          ).paddingOnly(right: 4),
        ),
      );
    });
  }
}

class FavoriteTabBar extends StatelessWidget {
  const FavoriteTabBar({
    super.key,
    required this.pageController,
    required this.linkScrollBarController,
    required this.controller,
    this.opacity = 0.0,
  });

  final PageController pageController;
  final LinkScrollBarController linkScrollBarController;
  final FavoriteTabBarController controller;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final barBackgroundColor = CupertinoTheme.of(context).barBackgroundColor;
    final trim = groupTabBarTrim;
    final tabBarHeight = groupTabBarHeight;
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Obx(() {
          // 不要删除这行
          ehTheme.isDarkMode;
          return Blur(
            blur: 10,
            blurColor: barBackgroundColor,
            colorOpacity: kEnableImpeller ? 1.0 : opacity,
            child: Container(
              height: tabBarHeight,
            ),
          );
        }),
        Container(
          decoration: const BoxDecoration(
            border: kDefaultNavBarBorder,
          ),
          padding: EdgeInsets.only(
            left: context.mediaQueryPadding.left,
            right: context.mediaQueryPadding.right,
          ),
          child: SizedBox(
            height: tabBarHeight,
            child: Obx(() {
              return Row(
                children: [
                  Expanded(
                    child: LinkScrollBar(
                      pageController: pageController,
                      controller: linkScrollBarController,
                      labelTopPadding: trim,
                      items: controller.favcatList
                          .map((e) => LinkTabItem(
                                title: e.favTitle,
                                // icon: LineIcons.dotCircleAlt,
                              ))
                          .toList(),
                      itemPadding: const EdgeInsets.symmetric(horizontal: 8),
                      initIndex: controller.index,
                      onItemChange: (index) => pageController.animateToPage(
                          index,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.ease),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 刷新按钮
                        if (GetPlatform.isDesktop)
                          Builder(builder: (context) {
                            bool isRefresh = false;
                            return StatefulBuilder(
                                builder: (context, setState) {
                              return CupertinoButton(
                                minSize: 40,
                                padding: const EdgeInsets.all(0),
                                child: isRefresh
                                    ? const CupertinoActivityIndicator(
                                        radius: 10)
                                    : const FaIcon(FontAwesomeIcons.rotateRight,
                                        size: 20,
                                      ),
                                onPressed: () async {
                                  setState(() {
                                    isRefresh = true;
                                  });
                                  try {
                                    await controller.reloadData();
                                  } finally {
                                    setState(() {
                                      isRefresh = false;
                                    });
                                  }
                                },
                              );
                            });
                          }),
                        if (controller.showBarsBtn)
                          CupertinoButton(
                            minSize: 40,
                            padding: const EdgeInsets.all(0),
                            child: Padding(
                              padding: EdgeInsets.only(
                                top: trim == 0 ? 0 : trim - kDefIndicatorHeight,
                              ),
                              child: const FaIcon(FontAwesomeIcons.bars, size: 20),
                            ),
                            onPressed: () async {
                              // 跳转收藏夹选择页
                              final result = await Get.toNamed(
                                EHRoutes.selFavorite,
                                id: isLayoutLarge ? 1 : null,
                              );
                              if (!context.mounted || result is! Favcat) {
                                return;
                              }
                              final index = controller.favcatList.indexWhere(
                                (element) => element.favId == result.favId,
                              );
                              if (index < 0 || !pageController.hasClients) {
                                return;
                              }
                              linkScrollBarController.enableScrollToItem();
                              pageController.jumpToPage(index);
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              );
            }),
          ),
        ),
      ],
    );
  }
}
