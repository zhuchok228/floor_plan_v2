import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../domain/models/editor_enums.dart';
import '../../domain/models/wall.dart';
import '../../domain/models/wall_opening.dart';
import 'cad_2d_painter.dart' show CadShaderCache, CadTextPainterCache;

abstract final class WallOpeningPainter {
  static void paintStaticGeometry(
    Canvas canvas,
    WallOpening op,
    Wall? hostWall,
    bool plusYIsInterior,
    bool isDarkTheme,
    CadShaderCache shaderCache,
    ui.Image? Function(String?) resolveImage,
    int assetEpoch,
  ) {
    final opPos = Offset(op.position.x, op.position.y);
    final double wallThick =
        hostWall != null ? hostWall.totalEffectiveThicknessCm : op.depthCm;

    canvas.save();
    canvas.translate(opPos.dx, opPos.dy);
    canvas.rotate(op.rotation);

    if (op.type == OpeningType.window) {
      final double w = op.widthMeters * 100.0;
      final double halfW = w / 2.0;
      final double halfT = wallThick / 2.0;
      final double intSign = plusYIsInterior ? 1.0 : -1.0;

      final bool isTwoSashes =
          op.widthMeters >= 0.95 || op.subtypeName.toLowerCase().contains('двух');
      final bool isThreeSashes =
          op.widthMeters >= 1.9 || op.subtypeName.toLowerCase().contains('трех');

      final openingBg = Rect.fromLTWH(-halfW, -halfT, w, wallThick);
      canvas.drawRect(
        openingBg,
        Paint()..color = isDarkTheme ? const Color(0xFF0F172A) : Colors.white,
      );

      final jambPaint = Paint()
        ..color =
            isDarkTheme ? const Color(0xFFCBD5E1) : const Color(0xFF1E293B)
        ..strokeWidth = 1.8;
      canvas.drawLine(Offset(-halfW, -halfT), Offset(-halfW, halfT), jambPaint);
      canvas.drawLine(Offset(halfW, -halfT), Offset(halfW, halfT), jambPaint);

      final double sillY = intSign * (halfT + 2.5);
      final sillPaint = Paint()
        ..color =
            isDarkTheme ? const Color(0xFF94A3B8) : const Color(0xFF64748B)
        ..strokeWidth = 1.5;
      canvas.drawLine(
        Offset(-halfW - 4.0, sillY),
        Offset(halfW + 4.0, sillY),
        sillPaint,
      );
      canvas.drawLine(
        Offset(-halfW - 4.0, sillY),
        Offset(-halfW - 4.0, intSign * halfT),
        sillPaint,
      );
      canvas.drawLine(
        Offset(halfW + 4.0, sillY),
        Offset(halfW + 4.0, intSign * halfT),
        sillPaint,
      );

      final double extSillY = -intSign * (halfT + 1.8);
      canvas.drawLine(
        Offset(-halfW, extSillY),
        Offset(halfW, extSillY),
        Paint()
          ..color = const Color(0xFF94A3B8)
          ..strokeWidth = 1.0,
      );

      final double frameCenterY = -intSign * (halfT * 0.35);
      final double frameDepth = math.min(7.5, wallThick * 0.42);
      final frameRect = Rect.fromCenter(
        center: Offset(0, frameCenterY),
        width: w - 2.0,
        height: frameDepth,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(frameRect, const Radius.circular(1.5)),
        Paint()
          ..color =
              isDarkTheme ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(frameRect, const Radius.circular(1.5)),
        Paint()
          ..color = const Color(0xFF64748B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );

      final glassPaint = Paint()
        ..color = const Color(0xFF0284C7)
        ..strokeWidth = 1.2;
      final sashBorderPaint = Paint()
        ..color = const Color(0xFF64748B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9;

      if (!isTwoSashes && !isThreeSashes) {
        final sashRect = Rect.fromCenter(
          center: Offset(0, frameCenterY),
          width: w - 5.0,
          height: frameDepth - 2.2,
        );
        canvas.drawRect(sashRect, sashBorderPaint);
        canvas.drawLine(
          Offset(-halfW + 3.5, frameCenterY - 1.1),
          Offset(halfW - 3.5, frameCenterY - 1.1),
          glassPaint,
        );
        canvas.drawLine(
          Offset(-halfW + 3.5, frameCenterY + 1.1),
          Offset(halfW - 3.5, frameCenterY + 1.1),
          glassPaint,
        );
      } else if (!isThreeSashes) {
        final impost = Rect.fromCenter(
          center: Offset(0, frameCenterY),
          width: 5.5,
          height: frameDepth,
        );
        canvas.drawRect(
          impost,
          Paint()
            ..color =
                isDarkTheme ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        );
        canvas.drawRect(
          impost,
          Paint()
            ..color = const Color(0xFF64748B)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );

        final sashW = (w - 11.0) / 2.0;
        final leftMidX = -halfW + 2.5 + sashW / 2.0;
        final rightMidX = halfW - 2.5 - sashW / 2.0;

        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(leftMidX, frameCenterY),
            width: sashW,
            height: frameDepth - 2.2,
          ),
          sashBorderPaint,
        );
        canvas.drawLine(
          Offset(-halfW + 3.5, frameCenterY - 1.1),
          Offset(-3.5, frameCenterY - 1.1),
          glassPaint,
        );
        canvas.drawLine(
          Offset(-halfW + 3.5, frameCenterY + 1.1),
          Offset(-3.5, frameCenterY + 1.1),
          glassPaint,
        );

        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(rightMidX, frameCenterY),
            width: sashW,
            height: frameDepth - 2.2,
          ),
          sashBorderPaint,
        );
        canvas.drawLine(
          Offset(3.5, frameCenterY - 1.1),
          Offset(halfW - 3.5, frameCenterY - 1.1),
          glassPaint,
        );
        canvas.drawLine(
          Offset(3.5, frameCenterY + 1.1),
          Offset(halfW - 3.5, frameCenterY + 1.1),
          glassPaint,
        );
      } else {
        const impostW = 4.5;
        final sashW = (w - 2 * impostW - 6.0) / 3.0;
        final i1X = -halfW + 3.0 + sashW + impostW / 2.0;
        final i2X = halfW - 3.0 - sashW - impostW / 2.0;

        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(i1X, frameCenterY),
            width: impostW,
            height: frameDepth,
          ),
          Paint()..color = const Color(0xFF64748B),
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(i2X, frameCenterY),
            width: impostW,
            height: frameDepth,
          ),
          Paint()..color = const Color(0xFF64748B),
        );

        for (final mX in [
          -halfW + 3.0 + sashW / 2.0,
          0.0,
          halfW - 3.0 - sashW / 2.0,
        ]) {
          canvas.drawRect(
            Rect.fromCenter(
              center: Offset(mX, frameCenterY),
              width: sashW,
              height: frameDepth - 2.2,
            ),
            sashBorderPaint,
          );
          canvas.drawLine(
            Offset(mX - sashW / 2.0 + 1.0, frameCenterY - 1.0),
            Offset(mX + sashW / 2.0 - 1.0, frameCenterY - 1.0),
            glassPaint,
          );
          canvas.drawLine(
            Offset(mX - sashW / 2.0 + 1.0, frameCenterY + 1.0),
            Offset(mX + sashW / 2.0 - 1.0, frameCenterY + 1.0),
            glassPaint,
          );
        }
      }
    } else if (op.type == OpeningType.door) {
      final rect = Rect.fromCenter(
        center: Offset.zero,
        width: op.widthMeters * 100.0,
        height: wallThick,
      );
      final p = Paint();
      final opImg = resolveImage(op.textureId);
      if (opImg != null && op.textureId != null) {
        p.shader = shaderCache.getOrCreateShader(
          textureId: op.textureId!,
          image: opImg,
          assetEpoch: assetEpoch,
          scale: 0.5,
        );
      } else {
        p.color = Colors.white;
      }
      canvas.drawRect(rect, p);
      canvas.drawRect(
        rect,
        Paint()
          ..color = Colors.brown
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
      final dirX = op.flipHorizontal ? -1.0 : 1.0;
      final dirY = op.flipVertical ? -1.0 : 1.0;
      final hinge = Offset(-op.widthMeters * 50.0 * dirX, 0);
      final tip = Offset(
        -op.widthMeters * 50.0 * dirX,
        op.widthMeters * 100.0 * dirY,
      );
      canvas.drawLine(
        hinge,
        tip,
        Paint()
          ..color = Colors.brown
          ..strokeWidth = 3.0,
      );
      canvas.drawArc(
        Rect.fromCircle(center: hinge, radius: op.widthMeters * 100.0),
        dirX > 0
            ? (dirY > 0 ? 0.0 : -math.pi / 2)
            : (dirY > 0 ? math.pi / 2 : -math.pi),
        math.pi / 2,
        false,
        Paint()
          ..color = Colors.orange.withValues(alpha: 0.6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    canvas.restore();
  }

  static void paintDynamicOverlay(
    Canvas canvas,
    WallOpening op,
    Wall? hostWall,
    bool plusYIsInterior,
    bool isSelected,
    double canvasScale,
    bool isDarkTheme,
    UnitFormat unitFormat,
    CadTextPainterCache textCache,
  ) {
    final opPos = Offset(op.position.x, op.position.y);
    final double wallThick =
        hostWall != null ? hostWall.totalEffectiveThicknessCm : op.depthCm;
    final double w = op.widthMeters * 100.0;
    final double halfW = w / 2.0;
    final double halfT = wallThick / 2.0;

    canvas.save();
    canvas.translate(opPos.dx, opPos.dy);
    canvas.rotate(op.rotation);

    if (op.type == OpeningType.window) {
      if (isSelected) {
        canvas.drawRect(
          Rect.fromLTWH(-halfW - 1, -halfT - 1, w + 2, wallThick + 2),
          Paint()
            ..color = const Color(0xFF0D99FF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2 / canvasScale,
        );
      }

      final bool isTwoSashes =
          op.widthMeters >= 0.95 || op.subtypeName.toLowerCase().contains('двух');
      final bool isThreeSashes =
          op.widthMeters >= 1.9 || op.subtypeName.toLowerCase().contains('трех');
      final sashTag =
          isThreeSashes ? '3-ств.' : (isTwoSashes ? '2-ств.' : '1-ств.');
      final String wStr = (unitFormat == UnitFormat.millimeters)
          ? '${(op.widthMeters * 1000.0).round()} мм'
          : '${op.widthMeters.toStringAsFixed(2)} м';
      final String hStr = (unitFormat == UnitFormat.millimeters)
          ? '${(op.heightMeters * 1000.0).round()} мм'
          : '${op.heightMeters.toStringAsFixed(2)} м';
      final String sillStr = (unitFormat == UnitFormat.millimeters)
          ? '${(op.sillHeightMeters * 1000.0).round()} мм'
          : '${op.sillHeightMeters.toStringAsFixed(2)} м';

      final tp = textCache.getOrLayout(
        text: '$sashTag $wStr × $hStr\nh_под = $sillStr',
        fontSize: 8.5 / CadTextPainterCache.quantizeScale(canvasScale, min: 0.6, max: 1.8),
        colorArgb: 0xFF0369A1,
        fontWeight: FontWeight.bold,
      );

      final double intSign = plusYIsInterior ? 1.0 : -1.0;
      final labelY = (intSign > 0)
          ? halfT + 12.0 / canvasScale
          : -halfT - tp.height - 12.0 / canvasScale;

      final labelBg = Rect.fromCenter(
        center: Offset(0, labelY + tp.height / 2),
        width: tp.width + 6 / canvasScale,
        height: tp.height + 4 / canvasScale,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(labelBg, Radius.circular(3 / canvasScale)),
        Paint()
          ..color = (isDarkTheme ? const Color(0xFF0F172A) : Colors.white)
              .withValues(alpha: 0.90),
      );
      tp.paint(canvas, Offset(-tp.width / 2, labelY));
    } else if (op.type == OpeningType.door && isSelected) {
      final rect = Rect.fromCenter(
        center: Offset.zero,
        width: op.widthMeters * 100.0,
        height: wallThick,
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = const Color(0xFF0D99FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5 / canvasScale,
      );
    }

    canvas.restore();
  }
}
