import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/units/unit_formatter.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/engineering_item.dart';
import '../../domain/models/project_document.dart';
import 'cad_2d_painter.dart' show CadTextPainterCache;
import 'dimension_painter.dart';

abstract final class EngineeringPainter {
  static void paint(
    Canvas canvas,
    ProjectDocument doc, {
    required double canvasScale,
    required bool isDarkTheme,
    required RenovationPhaseFilter phaseFilter,
    required CadTextPainterCache textCache,
    Set<String> selectedEngineeringIds = const {},
    Set<String> selectedHeatedFloorIds = const {},
  }) {
    final layers = doc.layerSettings;
    final qScale = CadTextPainterCache.quantizeScale(canvasScale);

    // 1. Heated floor zones (serpentine loops + net m² / W badge)
    if (layers.showHeatedFloorLayer) {
      for (final hf in doc.heatedFloorZones) {
        if (hf.polygon.length < 3) continue;
        final path = Path()..moveTo(hf.polygon[0].x, hf.polygon[0].y);
        double minX = hf.polygon[0].x, maxX = hf.polygon[0].x;
        double minY = hf.polygon[0].y, maxY = hf.polygon[0].y;
        for (int i = 1; i < hf.polygon.length; i++) {
          final p = hf.polygon[i];
          path.lineTo(p.x, p.y);
          if (p.x < minX) minX = p.x;
          if (p.x > maxX) maxX = p.x;
          if (p.y < minY) minY = p.y;
          if (p.y > maxY) maxY = p.y;
        }
        path.close();

        final bool isHfSel = selectedHeatedFloorIds.contains(hf.id);
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFFF97316)
                .withValues(alpha: isHfSel ? 0.24 : 0.14)
            ..style = PaintingStyle.fill,
        );
        canvas.drawPath(
          path,
          Paint()
            ..color =
                isHfSel ? const Color(0xFF0D99FF) : const Color(0xFFEA580C)
            ..style = PaintingStyle.stroke
            ..strokeWidth = (isHfSel ? 2.6 : 1.6) / canvasScale,
        );

        // Water underfloor heating: Snail spiral pattern («улитка») clipped to inset polygon
        canvas.save();
        canvas.clipPath(path);
        final pipePaint = Paint()
          ..color = const Color(0xFFEF4444).withValues(alpha: 0.70)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 1.6 / canvasScale;

        final stepCm = (hf.pipeSpacingMm > 0 ? hf.pipeSpacingMm / 10.0 : 15.0).clamp(10.0, 30.0);
        final double doubleStep = stepCm * 2.0;

        double curMinX = minX + stepCm * 0.5;
        double curMaxX = maxX - stepCm * 0.5;
        double curMinY = minY + stepCm * 0.5;
        double curMaxY = maxY - stepCm * 0.5;

        final forwardPts = <Offset>[];
        final returnPts = <Offset>[];

        while (curMaxX - curMinX >= doubleStep && curMaxY - curMinY >= doubleStep) {
          // Feed loop inward
          forwardPts.add(Offset(curMinX, curMinY));
          forwardPts.add(Offset(curMaxX, curMinY));
          forwardPts.add(Offset(curMaxX, curMaxY));
          forwardPts.add(Offset(curMinX + doubleStep, curMaxY));
          forwardPts.add(Offset(curMinX + doubleStep, curMinY + doubleStep));

          // Return loop outward (interleaved between feed pipes)
          returnPts.add(Offset(curMinX + stepCm, curMinY + stepCm));
          returnPts.add(Offset(curMinX + stepCm, curMaxY - stepCm));
          returnPts.add(Offset(curMaxX - stepCm, curMaxY - stepCm));
          returnPts.add(Offset(curMaxX - stepCm, curMinY + stepCm));

          curMinX += doubleStep;
          curMaxX -= doubleStep;
          curMinY += doubleStep;
          curMaxY -= doubleStep;
        }

        final snailPath = Path();
        if (forwardPts.isNotEmpty) {
          snailPath.moveTo(forwardPts.first.dx, forwardPts.first.dy);
          for (int i = 1; i < forwardPts.length; i++) {
            snailPath.lineTo(forwardPts[i].dx, forwardPts[i].dy);
          }
          for (int i = returnPts.length - 1; i >= 0; i--) {
            snailPath.lineTo(returnPts[i].dx, returnPts[i].dy);
          }
        }
        canvas.drawPath(snailPath, pipePaint);
        canvas.restore();

        if (hf.thermostatPosition != null) {
          final tPos = Offset(
            hf.thermostatPosition!.x,
            hf.thermostatPosition!.y,
          );
          final r = 7.0 / canvasScale.clamp(0.6, 2.0);
          canvas.drawCircle(
            tPos,
            r,
            Paint()..color = const Color(0xFFEA580C),
          );
          canvas.drawCircle(
            tPos,
            r,
            Paint()
              ..color = Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4 / canvasScale,
          );
        }

        final cx = (minX + maxX) * 0.5;
        final cy = (minY + maxY) * 0.5;
        final tp = textCache.getOrLayout(
          text:
              'Тёплый пол: ${hf.netAreaSqM.toStringAsFixed(1)} м² (${hf.totalWatts.round()} Вт)',
          fontSize: 9.5 / qScale,
          colorArgb: isDarkTheme ? 0xFFFDBA74 : 0xFF9A3412,
          fontWeight: FontWeight.bold,
        );
        final rect = Rect.fromCenter(
          center: Offset(cx, cy),
          width: tp.width + 8 / canvasScale,
          height: tp.height + 4 / canvasScale,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(4 / canvasScale)),
          Paint()
            ..color = (isDarkTheme ? const Color(0xFF0F172A) : Colors.white)
                .withValues(alpha: 0.9),
        );
        tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2));
      }
    }

    // 2. Engineering items (Plumbing VK, Thermostat, HVAC)
    for (final item in doc.engineeringItems) {
      if (!isStatusVisibleInPhase(item.status, phaseFilter)) continue;
      if (item.system == EngineeringSystem.plumbing &&
          !layers.showPlumbingLayer) {
        continue;
      }
      if (item.system == EngineeringSystem.heatedFloor &&
          !layers.showHeatedFloorLayer) {
        continue;
      }
      if (item.system == EngineeringSystem.hvac && !layers.showHvacLayer) {
        continue;
      }

      final pos = Offset(item.position.x, item.position.y);
      final color = _colorForItem(item);
      final bool isSel = selectedEngineeringIds.contains(item.id);
      const selColor = Color(0xFF0D99FF);

      if (item.endPosition != null) {
        final end = Offset(item.endPosition!.x, item.endPosition!.y);
        if (isSel) {
          canvas.drawLine(
            pos,
            end,
            Paint()
              ..color = selColor.withValues(alpha: 0.45)
              ..strokeWidth = 8.0 / canvasScale
              ..strokeCap = StrokeCap.round
              ..style = PaintingStyle.stroke,
          );
          final hr = 5.0 / canvasScale.clamp(0.6, 2.0);
          canvas.drawCircle(pos, hr, Paint()..color = selColor);
          canvas.drawCircle(end, hr, Paint()..color = selColor);
        }
        final linePaint = Paint()
          ..color = isSel ? selColor : color
          ..strokeWidth =
              (item.kind == EngineeringKind.pipeDrain50 ? 3.2 : 2.2) /
                  canvasScale
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;
        canvas.drawLine(pos, end, linePaint);

        final mid = Offset((pos.dx + end.dx) * 0.5, (pos.dy + end.dy) * 0.5);
        final label = item.kind == EngineeringKind.pipeDrain50
            ? 'Ø50 (${item.slopeCmPerM.toStringAsFixed(1)} см/м)'
            : '${item.name} (${item.lengthMeters.toStringAsFixed(1)} м)';
        _paintBadge(
          canvas,
          mid,
          label,
          isSel ? selColor : color,
          isDarkTheme,
          canvasScale,
          qScale,
          textCache,
        );
      } else if (item.kind == EngineeringKind.radiator) {
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.rotate(item.rotationDeg * math.pi / 180.0);
        final rect = Rect.fromCenter(center: Offset.zero, width: 80, height: 14);
        canvas.drawRect(
          rect,
          Paint()
            ..color = (isSel ? selColor : color).withValues(alpha: 0.22)
            ..style = PaintingStyle.fill,
        );
        canvas.drawRect(
          rect,
          Paint()
            ..color = isSel ? selColor : color
            ..style = PaintingStyle.stroke
            ..strokeWidth = (isSel ? 2.6 : 1.6) / canvasScale,
        );
        for (double x = -32; x <= 32; x += 8) {
          canvas.drawLine(
            Offset(x, -7),
            Offset(x, 7),
            Paint()
              ..color = isSel ? selColor : color
              ..strokeWidth = 1.0 / canvasScale,
          );
        }
        canvas.restore();
        _paintBadge(
          canvas,
          pos + Offset(0, -14 / canvasScale.clamp(0.7, 1.8)),
          'Радиатор ${item.powerWatts.round()} Вт',
          isSel ? selColor : color,
          isDarkTheme,
          canvasScale,
          qScale,
          textCache,
        );
      } else {
        final r = 8.5 / canvasScale.clamp(0.6, 2.0);
        if (isSel) {
          canvas.drawCircle(
            pos,
            r + 4.0 / canvasScale,
            Paint()
              ..color = selColor.withValues(alpha: 0.35)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.4 / canvasScale,
          );
        }
        canvas.drawCircle(
          pos,
          r,
          Paint()..color = isDarkTheme ? const Color(0xFF0F172A) : Colors.white,
        );
        canvas.drawCircle(
          pos,
          r,
          Paint()
            ..color = isSel ? selColor : color
            ..style = PaintingStyle.stroke
            ..strokeWidth = (isSel ? 2.6 : 2.0) / canvasScale,
        );
        _paintBadge(
          canvas,
          pos + Offset(0, -r - 8 / canvasScale),
          item.name,
          isSel ? selColor : color,
          isDarkTheme,
          canvasScale,
          qScale,
          textCache,
        );
      }
    }
  }

  static void paintPipePreview(
    Canvas canvas, {
    required Offset start,
    required Offset end,
    required EngineeringKind kind,
    required double canvasScale,
    required UnitFormat unitFormat,
    required bool isDarkTheme,
    required CadTextPainterCache textCache,
  }) {
    final color = switch (kind) {
      EngineeringKind.pipeCold => const Color(0xFF0EA5E9),
      EngineeringKind.pipeHot => const Color(0xFFEF4444),
      EngineeringKind.pipeDrain50 => const Color(0xFF78716C),
      EngineeringKind.acDrainLine => const Color(0xFF8B5CF6),
      _ => const Color(0xFF0D99FF),
    };
    final dashPaint = Paint()
      ..color = color
      ..strokeWidth = 2.6 / canvasScale
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    DimensionPainter.paintDashedLine(canvas, start, end, dashPaint, canvasScale);
    final dotR = 4.5 / canvasScale.clamp(0.6, 2.0);
    canvas.drawCircle(start, dotR, Paint()..color = color);
    canvas.drawCircle(end, dotR, Paint()..color = color);
    final lenM = (end - start).distance / 100.0;
    if (lenM >= 0.05) {
      final mid = Offset((start.dx + end.dx) * 0.5, (start.dy + end.dy) * 0.5);
      final qScale = CadTextPainterCache.quantizeScale(canvasScale);
      _paintBadge(
        canvas,
        mid + Offset(0, -14 / canvasScale),
        UnitFormatter.formatLength(lenM, unitFormat),
        color,
        isDarkTheme,
        canvasScale,
        qScale,
        textCache,
      );
    }
  }

  static Color _colorForItem(EngineeringItem item) {
    return switch (item.kind) {
      EngineeringKind.coldWaterRiser ||
      EngineeringKind.pipeCold =>
        const Color(0xFF0EA5E9),
      EngineeringKind.hotWaterRiser ||
      EngineeringKind.pipeHot ||
      EngineeringKind.towelRail =>
        const Color(0xFFEF4444),
      EngineeringKind.sewerRiser110 ||
      EngineeringKind.pipeDrain50 =>
        const Color(0xFF78716C),
      EngineeringKind.manifold => const Color(0xFF06B6D4),
      EngineeringKind.thermostat => const Color(0xFFEA580C),
      EngineeringKind.radiator => const Color(0xFFF97316),
      EngineeringKind.splitIndoor ||
      EngineeringKind.splitOutdoor ||
      EngineeringKind.acDrainLine =>
        const Color(0xFF8B5CF6),
    };
  }

  static void _paintBadge(
    Canvas canvas,
    Offset center,
    String text,
    Color accent,
    bool isDarkTheme,
    double canvasScale,
    double qScale,
    CadTextPainterCache textCache,
  ) {
    final tp = textCache.getOrLayout(
      text: text,
      fontSize: 8.5 / qScale,
      colorArgb: isDarkTheme ? 0xFFFFFFFF : 0xFF0F172A,
      fontWeight: FontWeight.w600,
    );
    final bg = Rect.fromCenter(
      center: center,
      width: tp.width + 6 / canvasScale,
      height: tp.height + 3 / canvasScale,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bg, Radius.circular(3 / canvasScale)),
      Paint()
        ..color = (isDarkTheme ? const Color(0xFF0F172A) : Colors.white)
            .withValues(alpha: 0.92),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bg, Radius.circular(3 / canvasScale)),
      Paint()
        ..color = accent.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8 / canvasScale,
    );
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }
}
