import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/network/session_cookies.dart';
import 'package:eros_fe/widget/cupertino/eh_page_scaffold.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:get/get.dart';

class WebLoginViewIn extends StatelessWidget {
  WebLoginViewIn({super.key});

  final CookieManager _cookieManager = CookieManager.instance();

  @override
  Widget build(BuildContext context) {
    bool completed = false;
    final String title = L10n.of(context).login_web;

    final InAppWebViewSettings settings = InAppWebViewSettings(
      useShouldOverrideUrlLoading: true,
      mediaPlaybackRequiresUserGesture: false,
      useHybridComposition: true,
      allowsInlineMediaPlayback: true,
    );

    final EhPageScaffold cpf = EhPageScaffold.menu(
      navigationBar: CupertinoNavigationBar(
        middle: Text(title),
        transitionBetweenRoutes: false,
      ),
      child: SafeArea(
        child: InAppWebView(
          initialUrlRequest: URLRequest(url: WebUri(EHConst.URL_SIGN_IN)),
          initialSettings: settings,
          onPermissionRequest: (controller, request) async =>
              PermissionResponse(action: PermissionResponseAction.DENY),
          shouldOverrideUrlLoading: (controller, action) async =>
              action.isForMainFrame == false ||
                  SessionCookies.loginOrigin(action.request.url)
              ? NavigationActionPolicy.ALLOW
              : NavigationActionPolicy.CANCEL,
          onLoadStop: (controller, uri) async {
            if (completed ||
                uri == null ||
                !SessionCookies.loginComplete(uri)) {
              return;
            }
            Future<Map<String, String>> cookiesFor(WebUri url) async {
              final cookies = await _cookieManager.getCookies(url: url);
              return {
                for (final c in cookies)
                  if (c.value != null && (c.path == null || c.path == '/'))
                    c.name: c.value.toString(),
              };
            }

            final login = await cookiesFor(uri);
            final site = await cookiesFor(WebUri(EHConst.EH_BASE_URL));
            if (!context.mounted) return;
            final ua = await controller.evaluateJavascript(
              source: 'navigator.userAgent',
            );
            if (await controller.getUrl() != uri ||
                completed ||
                !context.mounted ||
                ModalRoute.of(context)?.isCurrent != true) {
              return;
            }
            final user = SessionCookies.webLogin(
              uri,
              login,
              site,
              ua is String ? ua : null,
            );
            if (user == null) return;
            completed = true;
            Get.back<User>(result: user);
          },
        ),
      ),
    );

    return cpf;
  }
}
