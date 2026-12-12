import 'dart:io';

import 'package:eros_fe/common/controller/base_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/extension.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/session_cookies.dart';
import 'package:eros_fe/pages/tab/controller/favorite/favorite_tabbar_controller.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart'
    show CookieManager;
import 'package:get/get.dart';
import 'package:synchronized/synchronized.dart';

class UserController extends ProfileController {
  bool get isLogin => SessionCookies.valid(user.value);

  final sessionLock = Lock();
  int _generation = 0;
  int get generation => _generation;

  Rx<User> user = kDefUser.obs;

  final EhSettingService _ehSettingService = Get.find();

  // Only the site preference is read from the legacy jar.
  Future<String?> readProfileCookie(Uri uri) =>
      sessionLock.synchronized(() async {
        final cookies = await (await Api.cookieJar).loadForRequest(uri);
        return cookies.firstWhereOrNull((c) => c.name == 'sp')?.value;
      });

  Future<void> writeProfileCookie(Uri uri, String value, int expected) =>
      sessionLock.synchronized(() async {
        if (expected != generation || !SessionCookies.trusted(uri)) return;
        final cookie = Cookie('sp', value)
          ..path = '/'
          ..secure = true;
        if (value.isEmpty) cookie.maxAge = 0;
        await (await Api.cookieJar).saveFromResponse(uri, [cookie]);
      });

  Future<void> clearWebCookies() => sessionLock.synchronized(() async {
    if (GetPlatform.isMobile) await CookieManager.instance().deleteAllCookies();
  });

  Future<void> clearSessionData() async {
    await Future.wait([
      (await Api.cookieJar).deleteAll(),
      if (Api.cacheOption.store != null) Api.cacheOption.store!.clean(),
      if (GetPlatform.isMobile) CookieManager.instance().deleteAllCookies(),
    ]);
  }

  Future<bool> replaceSession(User next, int expectedGeneration) =>
      sessionLock.synchronized(() async {
        if (expectedGeneration != generation || !SessionCookies.valid(next)) {
          return false;
        }
        await clearSessionData();
        if (expectedGeneration != generation) return false;
        _generation++;
        user(next);
        return true;
      });

  Future<void> logOut() {
    _generation++;
    user(kDefUser);
    _ehSettingService.isSiteEx.value = false;
    return sessionLock.synchronized(clearSessionData);
  }

  @override
  void onInit() {
    super.onInit();
    user(Global.profile.user);
    everProfile<User>(user, (User value) {
      Global.profile = Global.profile.copyWith(user: value);
      if (Get.isRegistered<FavoriteTabBarController>()) {
        logger.d('everProfile User  => update FavoriteTabBarController');
        Get.find<FavoriteTabBarController>().onInit();
        Get.find<FavoriteTabBarController>().update();
      }
    });
  }

  Future<void> showLogOutDialog(BuildContext context) async {
    return showCupertinoDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext context) {
        return CupertinoAlertDialog(
          title: Text('Logout'),
          actions: <Widget>[
            CupertinoDialogAction(
              child: Text(L10n.of(context).cancel),
              onPressed: () {
                Get.back();
              },
            ),
            CupertinoDialogAction(
              child: Text(L10n.of(context).ok),
              onPressed: () async {
                await logOut();
                Get.back();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> removeIgneous() => sessionLock.synchronized(() async {
    _generation++;
    user(user.value.copyWith(igneous: ''.oN));
  });
}
