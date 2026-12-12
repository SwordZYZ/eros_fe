import 'dart:io';

import 'package:dio/io.dart';
import 'package:eros_fe/index.dart';
import 'package:flutter_socks_proxy/socks_proxy.dart';
import 'package:get/get.dart';
import 'package:system_network_proxy/system_network_proxy.dart';
import 'package:system_proxy/system_proxy.dart';

class HttpProxyAdapter extends IOHttpClientAdapter {
  HttpProxyAdapter({required this.proxy, String Function(String)? resolve}) {
    createHttpClient = () {
      final client = createProxyHttpClient()..badCertificateCallback = null;
      if (proxy.isNotEmpty) {
        // logger.d('set proxy $proxy');
        client.findProxy = (url) => proxy;
      }
      // Resolve the socket address without changing the TLS server name.
      if (resolve != null && (proxy.isEmpty || proxy == 'DIRECT')) {
        client.connectionFactory = (uri, proxyHost, proxyPort) async {
          if (proxyHost != null) {
            // The proxy client establishes TLS after CONNECT.
            return Socket.startConnect(proxyHost, proxyPort!);
          }
          final task = await Socket.startConnect(resolve(uri.host), uri.port);
          if (uri.scheme != 'https') return task;
          // The custom factory owns the TLS handshake for direct connections.
          return ConnectionTask.fromSocket(
            task.socket.then(
              (socket) => SecureSocket.secure(socket, host: uri.host),
            ),
            task.cancel,
          );
        };
      }
      return client;
    };
  }

  final String proxy;
}

Future<String> getProxy({
  ProxyType proxyType = ProxyType.system,
  String? proxyHost,
  int? proxyPort,
  String? proxyUsername,
  String? proxyPassword,
}) async {
  String proxy = '$proxyHost:$proxyPort';
  if (proxyUsername != null &&
      proxyUsername.isNotEmpty &&
      proxyPassword != null &&
      proxyPassword.isNotEmpty) {
    proxy = '$proxyUsername:$proxyPassword@$proxy';
  }
  switch (proxyType) {
    case ProxyType.system:
      if (GetPlatform.isMobile) {
        Map<String, String>? systemProxy = await SystemProxy.getProxySettings();
        if (systemProxy != null) {
          proxy = 'PROXY ${systemProxy['host']}:${systemProxy['port']}';
        } else {
          proxy = 'DIRECT';
        }
      }

      if (GetPlatform.isDesktop) {
        final proxyEnable = await SystemNetworkProxy.getProxyEnable();
        final proxyServer = await SystemNetworkProxy.getProxyServer();
        logger.d('proxyEnable: $proxyEnable proxyServer: $proxyServer');
        if (proxyEnable && proxyServer.isNotEmpty) {
          proxy = 'PROXY $proxyServer';
        } else {
          proxy = 'DIRECT';
        }
      }
      break;
    case ProxyType.http:
      proxy = 'PROXY $proxy';
      break;
    case ProxyType.socks5:
      proxy = 'SOCKS5 $proxy';
      break;
    case ProxyType.socks4:
      proxy = 'SOCKS4 $proxy';
      break;
    case ProxyType.direct:
      proxy = 'DIRECT';
      break;
  }

  return proxy;
}
