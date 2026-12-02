import 'package:eros_fe/common/controller/history_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/tab/controller/history_view_controller.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/pages/tab/view/list/tab_base.dart';
import 'package:eros_fe/utils/cust_lib/persistent_header_builder.dart';
import 'package:eros_fe/utils/cust_lib/sliver/sliver_persistent_header.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:eros_fe/route/back_destination_title.dart';
import 'package:eros_fe/widget/cupertino/eh_page_scaffold.dart';
import 'package:eros_fe/widget/cupertino/window_aware_toolbar.dart';
import 'package:eros_fe/widget/refresh.dart';
import 'package:flutter/cupertino.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:keframe/keframe.dart';

import '../comm.dart';

class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key});

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  final controller = Get.find<HistoryViewController>();
  final EhTabController ehTabController = EhTabController();

  @override
  void initState() {
    super.initState();

    ehTabController.scrollToTopCall = () => controller.scrollToTop(context);
    ehTabController.scrollToTopRefreshCall = () =>
        controller.scrollToTopRefresh(context);
    if (controller.heroTag != null) {
      tabPages.scrollControllerMap[controller.heroTag!] = ehTabController;
    }
  }

  @override
  Widget build(BuildContext context) {
    logger.t('build Historyview');
    final String _title = L10n.of(context).tab_history;
    BackDestinationTitle.register(context, _title);

    final useWindowToolbar = WindowAwareToolbar.isEnabled(context);
    bool isRefresh = false;
    final navigationBar = WindowAwareToolbar(
      enabled: useWindowToolbar,
      useNavigationBackLabel: true,
      transitionBetweenRoutes: false,
      padding: const EdgeInsetsDirectional.only(end: 4),
      leading: controller.getLeading(
        context,
        applyWindowInset: !useWindowToolbar,
      ),
      title: GestureDetector(
        onTap: () => controller.scrollToTop(context),
        child: Text(_title),
      ),
      trailing: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (GetPlatform.isDesktop)
            StatefulBuilder(
              builder: (context, setState) {
                return CupertinoButton(
                  padding: const EdgeInsets.all(0),
                  minSize: 40,
                  child: isRefresh
                      ? const CupertinoActivityIndicator(radius: 10)
                      : const Icon(CupertinoIcons.arrow_clockwise, size: 24),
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
              },
            ),
          // 清除按钮
          CupertinoButton(
            minSize: 40,
            padding: const EdgeInsets.all(0),
            child: const FaIcon(FontAwesomeIcons.solidTrashCan, size: 20),
            onPressed: () {
              controller.clearHistory();
            },
          ),
        ],
      ),
    );
    return Obx(() {
      final hideOnScroll = Get.find<EhSettingService>().hideTopBarOnScroll;
      return EhPageScaffold(
        navigationBar: hideOnScroll ? null : navigationBar,
        child: SizeCacheWidget(
          child: CustomScrollView(
            slivers: [
              if (hideOnScroll)
                SliverFloatingPinnedPersistentHeader(
                  delegate: SliverFloatingPinnedPersistentHeaderBuilder(
                    minExtentProtoType: SizedBox(
                      height: context.mediaQueryPadding.top,
                    ),
                    maxExtentProtoType: navigationBar,
                    builder: (_, _, maxExtent) => ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        minHeight: maxExtent,
                        maxHeight: maxExtent,
                        child: navigationBar,
                      ),
                    ),
                  ),
                ),
              SliverSafeArea(
                top: !hideOnScroll,
                left: false,
                right: false,
                bottom: false,
                sliver: EhCupertinoSliverRefreshControl(
                  onRefresh: controller.syncHistory,
                ),
              ),
              SliverSafeArea(
                top: false,
                sliver: GetBuilder<HistoryController>(
                  init: HistoryController(),
                  builder: (logic) => getGallerySliverList(
                    logic.histories,
                    controller.heroTag,
                    key: controller.sliverAnimatedListKey,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}
