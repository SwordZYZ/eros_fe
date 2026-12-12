import 'dart:convert';
import 'dart:io';

import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/login/view/login_cookie.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

const TextStyle kTextStyle = TextStyle(
  fontSize: 18,
  textBaseline: TextBaseline.alphabetic,
  height: 1.2,
);

class LoginController extends GetxController {
  final FocusNode nodePwd = FocusNode();

  //账号的控制器
  final TextEditingController usernameController = TextEditingController();

  //密码的控制器
  final TextEditingController passwdController = TextEditingController();

  // ibp_member_id
  final TextEditingController idController = TextEditingController();

  // ibp_pass_hash
  final TextEditingController hashController = TextEditingController();

  final UserController userController = Get.find();

  bool loadingLogin = false;

  bool obscurePasswd = true;

  Future<void> pressLogin() async {
    if (usernameController.text.isEmpty || passwdController.text.isEmpty) {
      showToast('username or password is empty');
      return;
    }
    await _login(() async {
      final name = usernameController.text;
      final result = await userLogin(name, passwdController.text);
      return result?.copyWith(username: name.oN);
    });
  }

  Future<void> pressLoginCookie() => _login(() async {
    final id = idController.text.trim();
    return User(
      username: id.isEmpty ? '' : id[0] + '****',
      memberId: id,
      passHash: hashController.text.trim(),
    );
  }, cookiePage: true);

  Future<void> handOnWeblogin() async {
    if (!Platform.isIOS && !Platform.isAndroid) {
      showToast('Platform not yet supported');
      return;
    }
    await _login(() async {
      final generation = userController.generation;
      await userController.clearWebCookies();
      if (isClosed || generation != userController.generation) return null;
      try {
        return await Get.toNamed<User>(
          EHRoutes.webLogin,
          preventDuplicates: false,
        );
      } finally {
        // A cancelled or failed Web login must not prefill the next account.
        if (generation == userController.generation) {
          await userController.clearWebCookies();
        }
      }
    });
  }

  Future<void> _login(
    Future<User?> Function() obtain, {
    bool cookiePage = false,
  }) async {
    if (loadingLogin) return;
    final generation = userController.generation;
    loadingLogin = true;
    update();
    try {
      final next = await obtain();
      if (next == null || isClosed || generation != userController.generation)
        return;
      final verified = await verifyLogin(next);
      if (verified == null) {
        showToast('Login fail');
        return;
      }
      if (isClosed ||
          !await userController.replaceSession(verified, generation))
        return;
      passwdController.clear();
      asyncGetUserInfo();
      if (!cookiePage) Api.selEhProfile();
      Get.back(result: cookiePage ? true : null);
    } catch (_) {
      showToast('Login fail');
    } finally {
      loadingLogin = false;
      if (!isClosed) update();
    }
  }

  Future<void> asyncGetUserInfo([String? memberId]) async {
    final generation = userController.generation;
    memberId ??= userController.user.value.memberId;
    if (memberId == null) {
      return;
    }
    // 异步获取昵称和头像
    late User? info;
    try {
      info = await getUserInfo(memberId);
    } catch (_) {
      return;
    }
    if (generation != userController.generation ||
        memberId != userController.user.value.memberId)
      return;

    userController.user(
      userController.user.value.copyWith(
        nickName: info?.nickName?.oN,
        avatarUrl: info?.avatarUrl?.oN,
      ),
    );
    userController.update();
  }

  Future<void> readCookieFromClipboard() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (isClosed) return;
    final fields = parseLoginClipboard(text);
    idController.text = fields.memberId ?? '';
    hashController.text = fields.passHash ?? '';
  }

  static User parseLoginClipboard(String text) {
    if (text.contains('{')) {
      try {
        final entries = (jsonDecode(text) as List).cast<Map<String, dynamic>>();
        final cookies = {
          for (final entry in entries) entry['name']: entry['value'],
        };
        return User(
          memberId: cookies['ipb_member_id'] as String?,
          passHash: cookies['ipb_pass_hash'] as String?,
        );
      } catch (_) {
        return const User();
      }
    }
    final fields = <String, String>{};
    for (final match in RegExp(
      r'(?:^|[;\s&])(ipb_member_id|ipb_pass_hash)\s*[:=]\s*([^;\s&]+)',
    ).allMatches(text)) {
      fields[match[1]!] = match[2]!;
    }
    if (fields.isNotEmpty || text.contains('=')) {
      return User(
        memberId: fields['ipb_member_id'],
        passHash: fields['ipb_pass_hash'],
      );
    }
    final parts = text.trim().split(RegExp(r'[\s:;&]+'));
    return User(
      memberId: parts.firstWhereOrNull(RegExp(r'^[1-9]\d*$').hasMatch),
      passHash: parts.firstWhereOrNull(RegExp(r'^[\da-fA-F]{32}$').hasMatch),
    );
  }

  void switchObscure() {
    obscurePasswd = !obscurePasswd;
    update();
  }

  Future<void> hanOnCookieLogin() async {
    if (loadingLogin) return;
    final result = await Get.to(() => const LoginCookie());
    if (isClosed) return;
    idController.clear();
    hashController.clear();
    if (result != null && result is bool && result) {
      Api.selEhProfile();
      Get.back();
    }
  }
}
