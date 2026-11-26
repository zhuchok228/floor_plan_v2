import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Миниатюрный архитектурный чертёж-предпросмотр (Blueprint Thumbnail Preview)
class TemplateThumbnail extends StatelessWidget {
  final String type;
  final double width;
  final double height;

  const TemplateThumbnail({
    super.key,
    required this.type,
    this.width = 115,
    this.height = 76,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF334155), width: 1.2),
        boxShadow: const [
          BoxShadow(color: Colors.black38, blurRadius: 4, offset: Offset(0, 2)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: _TemplateThumbnailPainter(type: type),
      ),
    );
  }
}

class _TemplateThumbnailPainter extends CustomPainter {
  final String type;

  const _TemplateThumbnailPainter({required this.type});

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 0.8;
    for (double x = 0; x <= size.width; x += 12) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y <= size.height; y += 12) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final outerWallPaint = Paint()
      ..color = const Color(0xFF38BDF8)
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke;

    final innerWallPaint = Paint()
      ..color = const Color(0xFF94A3B8)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;

    final windowPaint = Paint()
      ..color = const Color(0xFF60A5FA)
      ..strokeWidth = 2.0;

    final doorArcPaint = Paint()
      ..color = const Color(0xFF34D399)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    final furniturePaint = Paint()
      ..color = const Color(0xFF334155)
      ..style = PaintingStyle.fill;

    final furnitureStroke = Paint()
      ..color = const Color(0xFF64748B)
      ..strokeWidth = 0.9
      ..style = PaintingStyle.stroke;

    final plumbingPaint = Paint()
      ..color = const Color(0xFF0284C7).withValues(alpha: 0.7)
      ..style = PaintingStyle.fill;

    const pad = 7.0;
    final w = size.width - pad * 2;
    final h = size.height - pad * 2;

    switch (type) {
      case 'studio':
        final rect = Rect.fromLTWH(pad, pad, w, h);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(3)),
          outerWallPaint,
        );
        canvas.drawLine(
          Offset(pad, pad + h * 0.45),
          Offset(pad + w * 0.35, pad + h * 0.45),
          innerWallPaint,
        );
        canvas.drawLine(
          Offset(pad + w * 0.35, pad),
          Offset(pad + w * 0.35, pad + h * 0.45),
          innerWallPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + 3, pad + 3, w * 0.16, h * 0.36),
            const Radius.circular(2),
          ),
          plumbingPaint,
        );
        canvas.drawRect(
          Rect.fromLTWH(pad + w * 0.45, pad + 2, w * 0.4, 6),
          furniturePaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + w * 0.48, pad + h - 14, w * 0.38, 11),
            const Radius.circular(2),
          ),
          furniturePaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + w * 0.48, pad + h - 14, w * 0.38, 11),
            const Radius.circular(2),
          ),
          furnitureStroke,
        );
        canvas.drawLine(
          Offset(pad + w, pad + h * 0.3),
          Offset(pad + w, pad + h * 0.7),
          windowPaint,
        );
        canvas.drawArc(
          Rect.fromCircle(center: Offset(pad, pad + h * 0.7), radius: 8),
          0,
          math.pi / 2,
          false,
          doorArcPaint,
        );
        break;

      case 'one_room':
        final rect = Rect.fromLTWH(pad, pad, w, h);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(3)),
          outerWallPaint,
        );
        canvas.drawLine(
          Offset(pad + w * 0.52, pad),
          Offset(pad + w * 0.52, pad + h),
          innerWallPaint,
        );
        canvas.drawLine(
          Offset(pad, pad + h * 0.45),
          Offset(pad + w * 0.32, pad + h * 0.45),
          innerWallPaint,
        );
        canvas.drawLine(
          Offset(pad + w * 0.32, pad),
          Offset(pad + w * 0.32, pad + h * 0.45),
          innerWallPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + w * 0.65, pad + 6, w * 0.26, h * 0.42),
            const Radius.circular(2),
          ),
          furniturePaint,
        );
        canvas.drawRect(
          Rect.fromLTWH(pad + 4, pad + h - 12, w * 0.4, 8),
          furniturePaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + 3, pad + 3, w * 0.15, h * 0.36),
            const Radius.circular(2),
          ),
          plumbingPaint,
        );
        canvas.drawLine(
          Offset(pad + w * 0.68, pad),
          Offset(pad + w * 0.88, pad),
          windowPaint,
        );
        canvas.drawLine(
          Offset(pad + 10, pad + h),
          Offset(pad + w * 0.35, pad + h),
          windowPaint,
        );
        break;

      case 'two_room':
        final rect = Rect.fromLTWH(pad, pad, w, h);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(3)),
          outerWallPaint,
        );
        canvas.drawLine(
          Offset(pad + w * 0.48, pad),
          Offset(pad + w * 0.48, pad + h * 0.6),
          innerWallPaint,
        );
        canvas.drawLine(
          Offset(pad, pad + h * 0.6),
          Offset(pad + w * 0.48, pad + h * 0.6),
          innerWallPaint,
        );
        canvas.drawLine(
          Offset(pad + w * 0.72, pad),
          Offset(pad + w * 0.72, pad + h * 0.52),
          innerWallPaint,
        );
        canvas.drawLine(
          Offset(pad + w * 0.48, pad + h * 0.52),
          Offset(pad + w * 0.72, pad + h * 0.52),
          innerWallPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + 8, pad + 6, w * 0.28, h * 0.38),
            const Radius.circular(2),
          ),
          furniturePaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + w * 0.76, pad + 6, w * 0.18, h * 0.36),
            const Radius.circular(2),
          ),
          furniturePaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + w * 0.58, pad + h - 14, w * 0.34, 10),
            const Radius.circular(2),
          ),
          furniturePaint,
        );
        canvas.drawLine(
          Offset(pad + 14, pad),
          Offset(pad + w * 0.38, pad),
          windowPaint,
        );
        canvas.drawLine(
          Offset(pad + w * 0.8, pad),
          Offset(pad + w * 0.95, pad),
          windowPaint,
        );
        canvas.drawLine(
          Offset(pad + w, pad + h * 0.65),
          Offset(pad + w, pad + h * 0.9),
          windowPaint,
        );
        break;

      case 'kitchen_living':
        final rect = Rect.fromLTWH(pad, pad, w, h);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(3)),
          outerWallPaint,
        );
        canvas.drawRect(
          Rect.fromLTWH(pad + 4, pad + 3, w * 0.45, 7),
          furniturePaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + w * 0.1, pad + h * 0.4, w * 0.28, 12),
            const Radius.circular(2),
          ),
          furniturePaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + w * 0.1, pad + h * 0.4, w * 0.28, 12),
            const Radius.circular(2),
          ),
          furnitureStroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + w * 0.55, pad + 8, w * 0.32, 14),
            const Radius.circular(2),
          ),
          furniturePaint,
        );
        final sofaPath = Path()
          ..moveTo(pad + w * 0.55, pad + h - 4)
          ..lineTo(pad + w - 4, pad + h - 4)
          ..lineTo(pad + w - 4, pad + h * 0.45)
          ..lineTo(pad + w - 12, pad + h * 0.45)
          ..lineTo(pad + w - 12, pad + h - 12)
          ..lineTo(pad + w * 0.55, pad + h - 12)
          ..close();
        canvas.drawPath(sofaPath, furniturePaint);
        canvas.drawPath(sofaPath, furnitureStroke);
        canvas.drawLine(
          Offset(pad + w, pad + h * 0.25),
          Offset(pad + w, pad + h * 0.8),
          windowPaint,
        );
        break;

      case 'bathroom':
        final rect = Rect.fromLTWH(pad + 8, pad, w - 16, h);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(3)),
          outerWallPaint,
        );
        canvas.drawOval(
          Rect.fromLTWH(pad + 14, pad + h * 0.46, (w - 16) * 0.48, h * 0.45),
          plumbingPaint,
        );
        final showerRect = Rect.fromLTWH(
          pad + w - 24 - (w - 16) * 0.38,
          pad + 3,
          (w - 16) * 0.38,
          h * 0.44,
        );
        canvas.drawRect(
          showerRect,
          Paint()..color = const Color(0xFF0369A1).withValues(alpha: 0.35),
        );
        canvas.drawLine(
          Offset(showerRect.left, showerRect.top),
          Offset(showerRect.left, showerRect.bottom),
          windowPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + 14, pad + 3, (w - 16) * 0.45, 8),
            const Radius.circular(2),
          ),
          plumbingPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + w - 30, pad + h * 0.6, 12, 16),
            const Radius.circular(3),
          ),
          plumbingPaint,
        );
        break;

      case 'office':
        final rect = Rect.fromLTWH(pad, pad, w, h);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(3)),
          outerWallPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + w * 0.55, pad + h * 0.25, w * 0.35, 16),
            const Radius.circular(2),
          ),
          furniturePaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + w * 0.55, pad + h * 0.25, w * 0.35, 16),
            const Radius.circular(2),
          ),
          furnitureStroke,
        );
        canvas.drawCircle(
          Offset(pad + w * 0.725, pad + h * 0.16),
          5,
          furniturePaint,
        );
        canvas.drawRect(
          Rect.fromLTWH(pad + 4, pad + 4, w * 0.42, 6),
          furniturePaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + 8, pad + h - 14, w * 0.38, 10),
            const Radius.circular(2),
          ),
          furniturePaint,
        );
        canvas.drawLine(
          Offset(pad + w, pad + h * 0.2),
          Offset(pad + w, pad + h * 0.8),
          windowPaint,
        );
        break;

      default:
        final rect = Rect.fromLTWH(pad, pad, w, h);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(3)),
          outerWallPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + w * 0.45, pad + 8, w * 0.45, h * 0.55),
            const Radius.circular(3),
          ),
          furniturePaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(pad + w * 0.45, pad + 8, w * 0.45, h * 0.55),
            const Radius.circular(3),
          ),
          furnitureStroke,
        );
        canvas.drawRect(
          Rect.fromLTWH(pad + w * 0.48, pad + 10, w * 0.17, 7),
          Paint()..color = const Color(0xFF64748B),
        );
        canvas.drawRect(
          Rect.fromLTWH(pad + w * 0.7, pad + 10, w * 0.17, 7),
          Paint()..color = const Color(0xFF64748B),
        );
        canvas.drawRect(
          Rect.fromLTWH(pad + 4, pad + h - 12, w * 0.45, 8),
          furniturePaint,
        );
        canvas.drawLine(
          Offset(pad + w * 0.4, pad),
          Offset(pad + w * 0.8, pad),
          windowPaint,
        );
        break;
    }

    final tp = TextPainter(
      text: const TextSpan(
        text: 'CAD 2D',
        style: TextStyle(
          color: Color(0xFF38BDF8),
          fontSize: 7.5,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(pad + 4, size.height - pad - tp.height - 2));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
