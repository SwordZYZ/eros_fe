import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/session_cookies.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:get/get.dart';

class WebSettingController extends GetxController {
  final UserController session = Get.find();
  late final int generation = session.generation;
  late Future<void> setcookieFuture;

  @override
  void onInit() {
    super.onInit();
    final uri = WebUri(Api.getBaseUrl());
    final expected = generation;
    setcookieFuture = session.sessionLock.synchronized(() async {
      if (expected != session.generation) return;
      final manager = CookieManager.instance();
      await manager.deleteAllCookies();
      final cookies = SessionCookies.forUri(uri, session.user.value);
      for (final entry in cookies.entries) {
        final saved = await manager.setCookie(
          url: uri,
          name: entry.key,
          value: entry.value,
          isSecure: true,
          isHttpOnly: true,
        );
        if (!saved) throw StateError('Web session setup failed');
      }
    });
  }
}
