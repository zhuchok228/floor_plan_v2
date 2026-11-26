import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

int _nextBridgeViewId = 0;

Widget buildWebGl3DBridgeWidget({
  required String htmlContent,
  required Widget fallbackChild,
}) {
  return _WebGlIframeView(htmlContent: htmlContent);
}

class _WebGlIframeView extends StatefulWidget {
  final String htmlContent;

  const _WebGlIframeView({required this.htmlContent});

  @override
  State<_WebGlIframeView> createState() => _WebGlIframeViewState();
}

class _WebGlIframeViewState extends State<_WebGlIframeView> {
  late final String _viewType;
  web.HTMLIFrameElement? _iframe;

  @override
  void initState() {
    super.initState();
    _viewType = 'fpl-webgl-3d-${_nextBridgeViewId++}';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final el = web.HTMLIFrameElement()
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..srcdoc = widget.htmlContent.toJS;
      _iframe = el;
      return el;
    });
  }

  @override
  void didUpdateWidget(covariant _WebGlIframeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.htmlContent != widget.htmlContent && _iframe != null) {
      _iframe!.srcdoc = widget.htmlContent.toJS;
    }
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
