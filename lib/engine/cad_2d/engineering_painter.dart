import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/units/unit_formatter.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/engineering_item.dart';
import '../../domain/models/project_document.dart';
import '../../features/engineering/engineering_calculator.dart';
import 'cad_2d_painter.dart' show CadTextPainterCache;
import 'dimension_painter.dart';

abstract final class EngineeringPainter {
  /// Subdivides [bounds] into [loopCount] nearly-square, non-overlapping cells
  /// covering 100% of [bounds].
  static List<Rect> subdivideBoundsIntoLoops(Rect bounds, int loopCount) {
    if (loopCount <= 1 || bounds.width <= 0 || bounds.height <= 0) {
      return [bounds];
    }

    int bestCols = 1;
    int bestRows = loopCount;
    double bestScore = double.infinity;

    for (int cols = 1; cols <= loopCount; cols++) {
      final rows = (loopCount / cols).ceil();
      final cellW = bounds.width / cols;
      final cellH = bounds.height / rows;
      final ratio = cellW > cellH ? cellW / cellH : cellH / cellW;
      final wasteSlots = cols * rows - loopCount;
      final score = ratio + wasteSlots * 0.25;
      if (score < bestScore) {
        bestScore = score;
        bestCols = cols;
        bestRows = rows;
      }
    }

    final cells = <Rect>[];
    final rowH = bounds.height / bestRows;
    int remaining = loopCount;

    for (int r = 0; r < bestRows; r++) {
      final top = bounds.top + r * rowH;
      final bottom = r == bestRows - 1 ? bounds.bottom : top + rowH;
      final rowsLeft = bestRows - r;
      final colsInRow = (remaining / rowsLeft).ceil().clamp(1, bestCols);
      final colW = bounds.width / colsInRow;
      for (int c = 0; c < colsInRow; c++) {
        final left = bounds.left + c * colW;
        final right = c == colsInRow - 1 ? bounds.right : left + colW;
        cells.add(Rect.fromLTRB(left, top, right, bottom));
      }
      remaining -= colsInRow;
    }

    return cells;
  }

  /// Builds a true crossing-free, diagonal-free bifilar snail spiral («улитка»):
  /// - [supply] spirals CW inward with stride 2 * stepCm.
  /// - In the center, pipe turns 180° by stepCm.
  /// - [returnPts] spirals CCW outward strictly interleaved midway between
  ///   supply pipes (offset by stepCm), exiting right next to the inlet.
  static ({List<Offset> supply, List<Offset> returnPts})
      buildSnailSpiralPolylines(Rect cell, double stepCm) {
    final s = stepCm.clamp(6.0, 40.0);
    final margin = s * 0.5;
    final x0 = cell.left + margin;
    final y0 = cell.top + margin;
    final x1 = cell.right - margin;
    final y1 = cell.bottom - margin;

    if (x1 - x0 < 2.0 * s || y1 - y0 < 2.0 * s) {
      if (x1 - x0 < s * 0.5 || y1 - y0 < s * 0.5) {
        return (supply: const [], returnPts: const []);
      }
      final midX = (x0 + x1) * 0.5;
      return (
        supply: [Offset(x0, y1), Offset(x0, y0), Offset(midX, y0)],
        returnPts: [Offset(midX, y0), Offset(x1, y0), Offset(x1, y1)],
      );
    }

    final twoS = 2.0 * s;
    final maxRingsX = ((x1 - x0) / (4.0 * s)).floor();
    final maxRingsY = ((y1 - y0) / (4.0 * s)).floor();
    final kCount = math.min(maxRingsX, maxRingsY);

    if (kCount <= 0) {
      final midX = (x0 + x1) * 0.5;
      return (
        supply: [Offset(x0, y1), Offset(x0, y0), Offset(midX, y0)],
        returnPts: [Offset(midX, y0), Offset(x1, y0), Offset(x1, y1)],
      );
    }

    final supply = <Offset>[Offset(x0, y1)];
    for (int k = 0; k < kCount; k++) {
      final l = x0 + k * twoS;
      final t = y0 + k * twoS;
      final r = x1 - k * twoS;
      final b = y1 - k * twoS;

      supply.add(Offset(l, t)); // UP
      supply.add(Offset(r, t)); // RIGHT
      supply.add(Offset(r, b)); // DOWN
      if (k < kCount - 1) {
        supply.add(Offset(l + twoS, b)); // LEFT aligned with next L
      }
    }

    final innerL = x0 + (kCount - 1) * twoS;
    final innerT = y0 + (kCount - 1) * twoS;
    final innerR = x1 - (kCount - 1) * twoS;
    final innerB = y1 - (kCount - 1) * twoS;

    // 180-degree center U-turn transition from supply end (innerR, innerB)
    final returnPts = <Offset>[
      Offset(innerR, innerB),
      Offset(innerR - s, innerB),
    ];

    for (int k = kCount - 1; k >= 0; k--) {
      final l = x0 + k * twoS;
      final t = y0 + k * twoS;
      final r = x1 - k * twoS;
      final b = y1 - k * twoS;

      if (k < kCount - 1) {
        returnPts.add(Offset(r - s, b - s)); // RIGHT from previous exit
      }
      returnPts.add(Offset(r - s, t + s)); // UP
      returnPts.add(Offset(l + s, t + s)); // LEFT
      if (k > 0) {
        returnPts.add(Offset(l + s, b + s)); // DOWN aligned with outer ring's b-s
      } else {
        returnPts.add(Offset(x0 + s, y1)); // DOWN exit next to inlet (x0, y1)
      }
    }

    // Also include inner center fill loop if large center rectangle remains
    if (innerR - innerL >= twoS * 2.2 && innerB - innerT >= twoS * 2.2) {
      // Nothing extra needed since kCount already maximizes rings up to < 4S
    }

    return (supply: supply, returnPts: returnPts);
  }

  /// Builds a clean axis-aligned serpentine (meander) polyline inside [cell].
  static List<Offset> buildSerpentinePolyline(Rect cell, double stepCm) {
    final s = stepCm.clamp(6.0, 40.0);
    final margin = s * 0.5;
    final x0 = cell.left + margin;
    final y0 = cell.top + margin;
    final x1 = cell.right - margin;
    final y1 = cell.bottom - margin;
    if (x1 - x0 < s || y1 - y0 < s) return const [];

    final pts = <Offset>[];
    double y = y0;
    bool leftToRight = true;
    while (y <= y1 + 1e-3) {
      final curY = y.clamp(y0, y1);
      if (leftToRight) {
        pts.add(Offset(x0, curY));
        pts.add(Offset(x1, curY));
      } else {
        pts.add(Offset(x1, curY));
        pts.add(Offset(x0, curY));
      }
      leftToRight = !leftToRight;
      y += s;
    }
    return pts;
  }

  /// Converts an axis-aligned polyline into a smooth Path with rounded bends.
  static Path buildRoundedPath(List<Offset> pts, double cornerRadius) {
    final path = Path();
    if (pts.isEmpty) return path;
    if (pts.length <= 2) {
      path.moveTo(pts.first.dx, pts.first.dy);
      for (int i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      return path;
    }

    path.moveTo(pts.first.dx, pts.first.dy);
    for (int i = 1; i < pts.length - 1; i++) {
      final pPrev = pts[i - 1];
      final pCurr = pts[i];
      final pNext = pts[i + 1];

      final vIn = pCurr - pPrev;
      final vOut = pNext - pCurr;
      final lenIn = vIn.distance;
      final lenOut = vOut.distance;

      if (lenIn < 1e-3 || lenOut < 1e-3) {
        path.lineTo(pCurr.dx, pCurr.dy);
        continue;
      }

      final r = math.min(cornerRadius, math.min(lenIn, lenOut) * 0.45);
      final pStartCorner = pCurr - (vIn / lenIn) * r;
      final pEndCorner = pCurr + (vOut / lenOut) * r;
      path.lineTo(pStartCorner.dx, pStartCorner.dy);
      path.quadraticBezierTo(pCurr.dx, pCurr.dy, pEndCorner.dx, pEndCorner.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
    return path;
  }

  static void paintHeatedFloorZonePreview(
    Canvas canvas,
    Rect rect, {
    required double canvasScale,
    required bool isDarkTheme,
    required CadTextPainterCache textCache,
  }) {
    if (rect.width < 1 && rect.height < 1) return;
    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0xFFF97316).withValues(alpha: 0.16)
        ..style = PaintingStyle.fill,
    );
    final borderPaint = Paint()
      ..color = const Color(0xFFEA580C)
      ..strokeWidth = 2.0 / canvasScale
      ..style = PaintingStyle.stroke;
    DimensionPainter.paintDashedLine(
        canvas, rect.topLeft, rect.topRight, borderPaint, canvasScale);
    DimensionPainter.paintDashedLine(
        canvas, rect.topRight, rect.bottomRight, borderPaint, canvasScale);
    DimensionPainter.paintDashedLine(
        canvas, rect.bottomRight, rect.bottomLeft, borderPaint, canvasScale);
    DimensionPainter.paintDashedLine(
        canvas, rect.bottomLeft, rect.topLeft, borderPaint, canvasScale);

    final areaSqM = (rect.width * rect.height) / 10000.0;
    final estPipeM = areaSqM / 0.15 * 1.10 + 8.0;
    final estLoops = math.max(1, (estPipeM / 80.0).ceil());
    final label =
        'Зона ТП: ${areaSqM.toStringAsFixed(1)} м² · ~${estPipeM.round()} м ($estLoops конт.)';
    final qScale = CadTextPainterCache.quantizeScale(canvasScale);
    _paintBadge(
      canvas,
      rect.center,
      label,
      const Color(0xFFEA580C),
      isDarkTheme,
      canvasScale,
      qScale,
      textCache,
    );
  }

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

    // 1. Heated floor zones (multi-loop snail / serpentine + badges)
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
                .withValues(alpha: isHfSel ? 0.22 : 0.12)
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

        final calc = EngineeringCalculator.calculateHeatedFloor(hf);
        final stepCm =
            (hf.pipeSpacingMm > 0 ? hf.pipeSpacingMm / 10.0 : 15.0)
                .clamp(10.0, 30.0);
        final bounds = Rect.fromLTRB(minX, minY, maxX, maxY);
        final cells = subdivideBoundsIntoLoops(bounds, calc.loops);

        canvas.save();
        canvas.clipPath(path);

        final supplyPaint = Paint()
          ..color = const Color(0xFFEF4444).withValues(alpha: 0.78)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 1.6 / canvasScale;

        final returnPaint = Paint()
          ..color = const Color(0xFF3B82F6).withValues(alpha: 0.72)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 1.5 / canvasScale;

        final dividerPaint = Paint()
          ..color = const Color(0xFFEA580C).withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0 / canvasScale;

        for (int i = 0; i < cells.length; i++) {
          final rawCell = cells[i];
          final cell = cells.length > 1
              ? rawCell.deflate(math.min(stepCm * 0.25, 4.0))
              : rawCell;

          if (cells.length > 1) {
            DimensionPainter.paintDashedLine(
              canvas,
              cell.topLeft,
              cell.topRight,
              dividerPaint,
              canvasScale,
            );
            DimensionPainter.paintDashedLine(
              canvas,
              cell.bottomLeft,
              cell.bottomRight,
              dividerPaint,
              canvasScale,
            );
          }

          if (hf.layoutScheme == 'serpentine') {
            final pts = buildSerpentinePolyline(cell, stepCm);
            if (pts.isNotEmpty) {
              canvas.drawPath(
                buildRoundedPath(pts, stepCm * 0.42),
                supplyPaint,
              );
            }
          } else {
            final snail = buildSnailSpiralPolylines(cell, stepCm);
            if (snail.supply.length >= 2) {
              canvas.drawPath(
                buildRoundedPath(snail.supply, stepCm * 0.42),
                supplyPaint,
              );
            }
            if (snail.returnPts.length >= 2) {
              canvas.drawPath(
                buildRoundedPath(snail.returnPts, stepCm * 0.42),
                returnPaint,
              );
            }
          }

          if (cells.length > 1 &&
              cell.width * canvasScale > 55 &&
              cell.height * canvasScale > 34) {
            _paintBadge(
              canvas,
              Offset(cell.center.dx, cell.bottom - 14 / canvasScale),
              'К${i + 1} · ${calc.loopLengthM.round()} м',
              const Color(0xFFEA580C),
              isDarkTheme,
              canvasScale,
              qScale,
              textCache,
            );
          }
        }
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

        // Place summary badge near the top edge of the zone so it never overlaps
        // the room name badge centered inside the room.
        final cx = (minX + maxX) * 0.5;
        final double badgeY = (maxY - minY) * canvasScale > 70
            ? minY + 18.0 / canvasScale
            : (minY + maxY) * 0.5;
        final loopWord = calc.loops == 1 ? 'конт.' : 'конт.';
        final summaryText =
            'ТП: ${calc.activeAreaSqM.toStringAsFixed(1)} м² · ${calc.totalPipeM.round()} м (${calc.loops} $loopWord)';
        final tp = textCache.getOrLayout(
          text: summaryText,
          fontSize: 9.0 / qScale,
          colorArgb: isDarkTheme ? 0xFFFDBA74 : 0xFF9A3412,
          fontWeight: FontWeight.bold,
        );
        final rect = Rect.fromCenter(
          center: Offset(cx, badgeY),
          width: tp.width + 8 / canvasScale,
          height: tp.height + 4 / canvasScale,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(4 / canvasScale)),
          Paint()
            ..color = (isDarkTheme ? const Color(0xFF0F172A) : Colors.white)
                .withValues(alpha: 0.92),
        );
        tp.paint(canvas, Offset(cx - tp.width / 2, badgeY - tp.height / 2));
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
