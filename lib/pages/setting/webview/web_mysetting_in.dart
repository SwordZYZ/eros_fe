import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/session_cookies.dart';
import 'package:eros_fe/pages/setting/controller/web_setting_controller.dart';
import 'package:eros_fe/widget/cupertino/eh_page_scaffold.dart';
import 'package:eros_fe/widget/cupertino/window_control_insets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

import 'eh_webview.dart';

class InWebMySetting extends StatelessWidget {
  const InWebMySetting({super.key});

  @override
  Widget build(BuildContext context) {
    final CookieManager cookieManager = CookieManager.instance();
    final EhSettingService ehSettingService = Get.find();

    InAppWebViewController? inAppWebViewController;

    final baseUrl = Api.getBaseUrl();

    final settings = Get.put(WebSettingController());
    final EhPageScaffold cpf = EhPageScaffold.menu(
      navigationBar: CupertinoNavigationBar(
        padding: const EdgeInsetsDirectional.only(end: 6),
        middle: Text(L10n.of(context).ehentai_settings),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            CupertinoButton(
              padding: const EdgeInsets.all(0),
              child: const FaIcon(FontAwesomeIcons.rotateRight,
                size: 22,
              ),
              onPressed: () async {
                inAppWebViewController?.reload();
              },
            ),
            CupertinoButton(
              padding: const EdgeInsets.all(0),
              child: const FaIcon(FontAwesomeIcons.circleCheck,
                size: 22,
              ),
              onPressed: () async {
                // 保存配置
                inAppWebViewController?.evaluateJavascript(
                    source:
                        'document.querySelector("#apply > input[type=submit]").click();');
              },
            ),
          ],
        ),
      ).withWindowAwareBackButton(),
      child: SafeArea(
        child: InAppWebView(
          initialUrlRequest: URLRequest(
            url: WebUri(
              '$baseUrl/uconfig.php',
            ),
          ),
          initialSettings: inAppWebViewSettings,
          onWebViewCreated: (InAppWebViewController controller) {
            inAppWebViewController = controller;
          },
          shouldOverrideUrlLoading: (controller, navigationAction) async {
            final uri = navigationAction.request.url;

            if (uri == null || !SessionCookies.trusted(uri) || uri.origin != baseUrl) {
              return NavigationActionPolicy.CANCEL;
            }

            if (uri.path != '/uconfig.php' && kReleaseMode) {
              return NavigationActionPolicy.CANCEL;
            }

            return NavigationActionPolicy.ALLOW;
          },
          onLoadStop: (InAppWebViewController controller, Uri? url) async {
            if (url == null || !SessionCookies.trusted(url) || url.origin != baseUrl) return;
            final cookies = await cookieManager.getCookies(url: WebUri.uri(url));
            final sp = cookies.firstWhereOrNull((c) => c.name == 'sp')?.value?.toString() ?? '';
            if (settings.generation != settings.session.generation) return;
            await settings.session.writeProfileCookie(url, sp, settings.generation);
            if (settings.generation == settings.session.generation) {
              ehSettingService.selectProfile = sp;
            }
          },
        ),
      ),
    );

    return GetBuilder<WebSettingController>(
        builder: (controller) {
          return FutureBuilder<void>(
              future: controller.setcookieFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CupertinoActivityIndicator());
                }
                if (snapshot.hasError || controller.generation != controller.session.generation) {
                  return const Center(child: Icon(CupertinoIcons.exclamationmark_triangle));
                }
                return cpf;
              });
        });
  }
}
