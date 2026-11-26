import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class SingleTexturePreviewPainter extends CustomPainter {
  final ui.Image image;
  const SingleTexturePreviewPainter({required this.image});

  @override
  void paint(Canvas canvas, Size size) {
    final shader = ui.ImageShader(
      image,
      ui.TileMode.repeated,
      ui.TileMode.repeated,
      (Matrix4.identity()..scaleByDouble(0.45, 0.45, 1.0, 1.0)).storage,
    );
    try {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = shader
          ..filterQuality = FilterQuality.medium,
      );
    } finally {
      shader.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant SingleTexturePreviewPainter oldDelegate) =>
      oldDelegate.image != image;
}
