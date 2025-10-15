import 'dart:io';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

void main() => runApp(const MyApp());

/// React dev server port
const int FRONT_PORT = 3000;

/// Android 에뮬레이터용 localhost 매핑
String hostForEmulator() {
  if (Platform.isAndroid) return '10.0.2.2';
  if (Platform.isIOS) return 'localhost';
  return 'localhost';
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    final initialUrl = Uri.parse('https://squirrellogistics.vercel.app');
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: WebApp(initialUrl: initialUrl),
    );
  }
}

class WebApp extends StatefulWidget {
  const WebApp({super.key, required this.initialUrl});
  final Uri initialUrl;

  @override
  State<WebApp> createState() => _WebAppState();
}

class _WebAppState extends State<WebApp> {
  late final WebViewController _controller;
  double _progress = 0;

  bool _isSameOrigin(Uri uri) {
    final allowedHosts = {
      '10.0.2.2',
      'localhost',
      '127.0.0.1',
      widget.initialUrl.host,
    };
    return allowedHosts.contains(uri.host);
  }

  @override
  void initState() {
    super.initState();

    final params = const PlatformWebViewControllerCreationParams();
    final controller = WebViewController.fromPlatformCreationParams(params)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000))
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) => setState(() => _progress = p / 100),
          onNavigationRequest: (req) async {
            final uri = Uri.parse(req.url);

            // React → Flutter custom scheme 콜백
            if (uri.scheme == "flutter" && uri.host == "postcode") {
              final address = uri.queryParameters["address"];
              final type = uri.queryParameters["type"];

              print("주소 검색 결과: $address");
              // React로도 다시 넘기고 싶으면:
              _controller.runJavaScript(
                "window.setSelectedAddress('$address', '$type');",
              );
              return NavigationDecision.prevent;
            }

            // Daum postcode 페이지는 외부 브라우저로 열기
            if (uri.host.contains("postcode.map.daum.net")) {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
              return NavigationDecision.prevent;
            }

            return NavigationDecision.navigate;
          },
          onPageFinished: (url) {
            _controller.runJavaScript("window.IS_FLUTTER_WEBVIEW = true;");
          },
        ),
      )
      ..loadRequest(widget.initialUrl);

    _controller = controller;

    const overrideWindowOpenJS = '''
      (function() {
        window.IS_FLUTTER_WEBVIEW = true;
        console.log("✅ Flutter WebView flag injected");

        const _open = window.open;
        window.open = function(url, name, features) {
          if (url && url.indexOf('postcode') !== -1) {
            url = url.replace(/^http:/, 'https:'); // http → https
            console.log("📮 forcing https postcode:", url);
            window.location.href = url;
            return null;
          }
          return _open.apply(window, arguments);
        };

        const observer = new MutationObserver(() => {
          document.querySelectorAll("iframe[src^='http://postcode.map.daum.net']").forEach(iframe => {
            iframe.src = iframe.src.replace(/^http:/, "https:");
            console.log("🔄 patched iframe src:", iframe.src);
          });
        });
        observer.observe(document.body, { childList: true, subtree: true });
      })();
      ''';

    // 로드 직후 JS 주입
    Future.delayed(const Duration(seconds: 1), () {
      _controller.runJavaScript(overrideWindowOpenJS);
    });
  }

  Future<bool> _onWillPop() async {
    if (await _controller.canGoBack()) {
      _controller.goBack();
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        body: SafeArea(
          child: Stack(
            children: [
              WebViewWidget(controller: _controller),
              if (_progress < 1)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    value: _progress == 0 ? null : _progress,
                  ),
                ),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () => _controller.reload(),
          child: const Icon(Icons.refresh),
        ),
      ),
    );
  }
}
