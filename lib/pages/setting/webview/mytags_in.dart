import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/pages/setting/controller/web_setting_controller.dart';
import 'package:eros_fe/network/session_cookies.dart';
import 'package:eros_fe/widget/cupertino/window_control_insets.dart';
import 'package:eros_fe/widget/cupertino/eh_page_scaffold.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

import 'eh_webview.dart';

class InWebMyTags extends StatelessWidget {
  const InWebMyTags({super.key});

  @override
  Widget build(BuildContext context) {
    final baseUrl = Api.getBaseUrl();
    InAppWebViewController? inAppWebViewController;

    final EhPageScaffold cpf = EhPageScaffold.menu(
      navigationBar: CupertinoNavigationBar(
        padding: const EdgeInsetsDirectional.only(end: 6),
        middle: Text(L10n.of(context).ehentai_my_tags),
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
          ],
        ),
      ).withWindowAwareBackButton(),
      child: SafeArea(
        child: InAppWebView(
          initialUrlRequest:
              URLRequest(url: WebUri('$baseUrl/mytags')),
          onWebViewCreated: (InAppWebViewController controller) {
            inAppWebViewController = controller;
          },
          initialSettings: inAppWebViewSettings,
          shouldOverrideUrlLoading: (controller, navigationAction) async {
            final uri = navigationAction.request.url;
            return uri != null && SessionCookies.trusted(uri) &&
                    uri.origin == baseUrl && uri.path == '/mytags'
                ? NavigationActionPolicy.ALLOW
                : NavigationActionPolicy.CANCEL;
          },
        ),
      ),
    );

    return GetBuilder<WebSettingController>(
        init: WebSettingController(),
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
