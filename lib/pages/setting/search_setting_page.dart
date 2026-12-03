import 'package:eros_fe/route/right_pane_navigator.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/widget/cupertino/window_control_insets.dart';
import 'package:eros_fe/widget/cupertino/eh_page_scaffold.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

class SearchSettingPage extends StatelessWidget {
  const SearchSettingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return EhPageScaffold.menu(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      navigationBar: CupertinoNavigationBar(
        middle: Text(L10n.of(context).search),
      ).withWindowAwareBackButton(),
      child: CustomScrollView(slivers: [
        SliverSafeArea(
          sliver: SliverCupertinoListSection.listInsetGrouped(children: [
            EhCupertinoListTile(
              title: Text(L10n.of(context).quick_search),
              trailing: const CupertinoListTileChevron(),
              onTap: () async {
                await Get.toNamed(
                  EHRoutes.quickSearchManage,
                  id: RightPaneNavigator.idFor(context),
                );
              },
            ),
          ]),
        ),
      ]),
    );
  }
}
