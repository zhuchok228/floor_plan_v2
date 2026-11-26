import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

Widget buildWebGl3DBridgeWidget({
  required String htmlContent,
  required Widget fallbackChild,
}) {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return fallbackChild;
  }
  if (!(Platform.isIOS || Platform.isAndroid || Platform.isMacOS)) {
    return fallbackChild;
  }
  if (WebViewPlatform.instance == null) {
    return fallbackChild;
  }
  return _MobileWebGlView(
    htmlContent: htmlContent,
    fallbackChild: fallbackChild,
  );
}

class _MobileWebGlView extends StatefulWidget {
  final String htmlContent;
  final Widget fallbackChild;

  const _MobileWebGlView({
    required this.htmlContent,
    required this.fallbackChild,
  });

  @override
  State<_MobileWebGlView> createState() => _MobileWebGlViewState();
}

class _MobileWebGlViewState extends State<_MobileWebGlView> {
  WebViewController? _controller;

  @override
  void initState() {
    super.initState();
    try {
      final ctrl = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..loadHtmlString(widget.htmlContent);
      _controller = ctrl;
    } catch (_) {
      _controller = null;
    }
  }

  @override
  void didUpdateWidget(covariant _MobileWebGlView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.htmlContent != widget.htmlContent) {
      _controller?.loadHtmlString(widget.htmlContent);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null) return widget.fallbackChild;
    return WebViewWidget(controller: _controller!);
  }
}
