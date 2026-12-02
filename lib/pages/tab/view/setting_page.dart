import 'dart:math' as math;

import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/item/user_item.dart';
import 'package:eros_fe/pages/tab/controller/setting_controller.dart';
import 'package:eros_fe/utils/cust_lib/persistent_header_builder.dart';
import 'package:eros_fe/widget/cupertino/eh_page_scaffold.dart';
import 'package:eros_fe/widget/cupertino/window_aware_toolbar.dart';
import 'package:eros_fe/widget/cupertino/window_control_insets.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

class SettingTab extends GetView<SettingViewController> {
  const SettingTab({super.key});

  @override
  Widget build(BuildContext context) {
    controller.initData(context);
    final title = L10n.of(context).tab_setting;
    final settings = Get.find<EhSettingService>();
    final useCompactLayout = WindowAwareToolbar.isEnabled(context);

    return EhPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          Obx(() {
            final account = settings.isSafeMode.value
                ? null
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 112),
                    child: const UserWidget(),
                  );

            if (useCompactLayout) {
              return _IPadSettingsHeader(title: title, account: account);
            }

            return SliverLayoutBuilder(
              builder: (context, constraints) {
                // Move the account button before the large-title row clips
                // its tap target during collapse.
                final accountInLargeTitle =
                    account != null &&
                    MediaQuery.orientationOf(context) == Orientation.portrait &&
                    constraints.scrollOffset <= 8;
                return WindowAwareNavigationPadding(
                  includeRoot: true,
                  child: CupertinoSliverNavigationBar(
                    heroTag: 'setting',
                    alwaysShowMiddle: false,
                    middle: Text(title),
                    largeTitle: accountInLargeTitle
                        ? Row(
                            children: [
                              Expanded(child: Text(title)),
                              Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end: 16,
                                ),
                                child: account,
                              ),
                            ],
                          )
                        : Text(title),
                    trailing: accountInLargeTitle ? null : account,
                  ),
                );
              },
            );
          }),
          SliverSafeArea(
            top: false,
            sliver: SliverCupertinoListSection.insetGrouped(
              itemCount: controller.itemCount,
              itemBuilder: (context, index) {
                return controller.cupertinoListTileBuilder(index);
              },
            ),
          ),
          if (useCompactLayout)
            SliverLayoutBuilder(
              builder: (context, constraints) => SliverToBoxAdapter(
                child: SizedBox(
                  height: math.max(
                    0,
                    constraints.viewportMainAxisExtent +
                        _IPadSettingsHeader.collapseDistance -
                        constraints.precedingScrollExtent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _IPadSettingsHeader extends StatelessWidget {
  const _IPadSettingsHeader({required this.title, required this.account});

  static const compactHeight = 44.0;
  static const expandedHeight = 58.0;
  static const collapseDistance = expandedHeight - compactHeight;

  final String title;
  final Widget? account;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final theme = CupertinoTheme.of(context);
    final sides = WindowControlInsets.toolbarPaddingOf(context, safeArea: safe);

    return SliverPersistentHeader(
      pinned: true,
      delegate: PersistentHeaderBuilder(
        min: safe.top + compactHeight,
        max: safe.top + expandedHeight,
        builder: (context, offset) {
          final collapsed = offset >= collapseDistance;
          return SizedBox.expand(
            child: ColoredBox(
              color: CupertinoDynamicColor.resolve(
                theme.barBackgroundColor,
                context,
              ),
              child: Padding(
                padding: EdgeInsets.only(top: safe.top),
                child: collapsed
                    ? Padding(
                        padding: EdgeInsets.only(
                          left: safe.left,
                          right: safe.right,
                        ),
                        child: WindowAwareToolbarContent(
                          title: Text(title),
                          trailing: account,
                          automaticallyImplyLeading: false,
                        ),
                      )
                    : Align(
                        alignment: Alignment.topCenter,
                        child: SizedBox(
                          height: compactHeight,
                          child: Padding(
                            padding: EdgeInsets.only(
                              left: sides.left + 16,
                              right: sides.right + 16,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Semantics(
                                    header: true,
                                    child: Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          theme.textTheme.navLargeTitleTextStyle,
                                    ),
                                  ),
                                ),
                                if (account case final account?) ...[
                                  const SizedBox(width: 8),
                                  account,
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}
