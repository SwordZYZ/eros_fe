import 'package:eros_fe/route/right_pane_navigator.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/item/setting_item.dart';
import 'package:flutter/cupertino.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

class SettingViewController extends GetxController {
  // 菜单文案
  List<String> _itemTitles = <String>[];

  List<FaIconData> _icons = <FaIconData>[];

  List<String> _routes = <String>[];

  List<Widget> get itemList {
    final _slivers = <Widget>[];
    for (int _index = 0; _index < _itemTitles.length; _index++) {
      _slivers.add(
        SettingItems(
          bottomDivider: _index != _itemTitles.length - 1,
          text: _itemTitles[_index],
          icon: _icons[_index],
          route: _routes[_index],
        ),
      );
    }
    return _slivers;
  }

  Widget cupertinoListTileBuilder(int index) {
    return EhCupertinoListTile(
      title: Text(_itemTitles[index]),
      leading: FaIcon(_icons[index], color: CupertinoColors.systemGrey),
      trailing: const CupertinoListTileChevron(),
      onTap: () {
        final route = _routes[index];
        RightPaneNavigator.open(route);
      },
    );
  }

  int get itemCount => _itemTitles.length;

  void initData(BuildContext context) {
    _itemTitles = <String>[
      L10n.of(context).eh,
      L10n.of(context).layout,
      L10n.of(context).read,
      L10n.of(context).download,
      L10n.of(context).search,
      L10n.of(context).advanced,
      L10n.of(context).security,
      L10n.of(context).about,
    ];

    _icons = <FaIconData>[
      FontAwesomeIcons.cookieBite,
      FontAwesomeIcons.layerGroup,
      FontAwesomeIcons.bookOpen,
      FontAwesomeIcons.download,
      FontAwesomeIcons.magnifyingGlass,
      FontAwesomeIcons.screwdriverWrench,
      FontAwesomeIcons.shieldHalved,
      FontAwesomeIcons.circleInfo,
    ];

    _routes = <String>[
      EHRoutes.ehSetting,
      EHRoutes.layoutSetting,
      EHRoutes.readSetting,
      EHRoutes.downloadSetting,
      EHRoutes.searchSetting,
      EHRoutes.advancedSetting,
      EHRoutes.securitySetting,
      EHRoutes.about,
    ];
  }
}
