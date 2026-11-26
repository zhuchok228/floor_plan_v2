import 'package:flutter/material.dart';

import 'webgl_bridge_stub.dart'
    if (dart.library.js_interop) 'webgl_bridge_web.dart'
    if (dart.library.io) 'webgl_bridge_io.dart';

class WebGl3DBridgeView extends StatelessWidget {
  final String htmlContent;
  final Widget fallbackChild;

  const WebGl3DBridgeView({
    super.key,
    required this.htmlContent,
    required this.fallbackChild,
  });

  @override
  Widget build(BuildContext context) {
    return buildWebGl3DBridgeWidget(
      htmlContent: htmlContent,
      fallbackChild: fallbackChild,
    );
  }
}
