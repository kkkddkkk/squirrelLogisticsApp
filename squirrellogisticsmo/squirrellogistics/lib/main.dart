import 'dart:io';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

void main() => runApp(const MyApp());

/// React dev server port (ex: 3000 / 5173 등)
const int FRONT_PORT = 3000;

/// Android 에뮬레이터용 호스트 매핑
String hostForEmulator() {
  if (Platform.isAndroid) return '10.0.2.2'; // PC의 localhost
  if (Platform.isIOS) return 'localhost'; // iOS 시뮬레이터는 그대로
  return 'localhost';
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    final initialUrl = Uri.parse('http://${hostForEmulator()}:$FRONT_PORT');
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
    // 개발 중 동일 오리진(10.0.2.2/localhost/127.0.0.1)은 웹뷰 내 탐색 허용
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

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000))
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) => setState(() => _progress = p / 100),
          onNavigationRequest: (req) async {
            final uri = Uri.parse(req.url);
            // 동일 오리진은 웹뷰에서 열고, 그 외는 외부 브라우저로
            if (_isSameOrigin(uri)) return NavigationDecision.navigate;

            final ok = await launchUrl(
              uri,
              mode: LaunchMode.externalApplication,
            );
            return ok
                ? NavigationDecision.prevent
                : NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(widget.initialUrl);
  }

  Future<bool> _onWillPop() async {
    if (await _controller.canGoBack()) {
      _controller.goBack();
      return false; // 앱 종료 막기
    }
    return true; // 더 이상 뒤로갈 페이지 없으면 앱 종료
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
