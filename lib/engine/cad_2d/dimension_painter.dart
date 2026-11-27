import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/geometry/clearance_ops.dart';
import '../../core/units/unit_formatter.dart';
import '../../domain/models/interior_object.dart';
import '../../domain/models/wall.dart';
import '../../domain/models/wall_opening.dart';
import 'cad_2d_painter.dart' show CadTextPainterCache;

abstract final class DimensionPainter {
  static void paintWallDimensionBadge(
    Canvas canvas,
    Wall wall,
    (double, double) deductions,
    double canvasScale,
    UnitFormat unitFormat,
    CadTextPainterCache textCache,
  ) {
    final wStart = Offset(wall.start.x, wall.start.y);
    final wEnd = Offset(wall.end.x, wall.end.y);
    final double axialLenPx = (wEnd - wStart).distance;
    final double axialLenM = wall.lengthInMeters;
    if (axialLenM < 0.05 || axialLenPx < 1.0) return;

    final dir = (wEnd - wStart) / axialLenPx;
    final (startDeduction, endDeduction) = deductions;
    final double internalLenPx =
        (axialLenPx - startDeduction - endDeduction).clamp(0.0, double.infinity);
    final double internalLenM = internalLenPx / 100.0;

    final innerStart = wStart + dir * startDeduction;
    final innerEnd = wEnd - dir * endDeduction;
    final mid = Offset(
      (innerStart.dx + innerEnd.dx) / 2,
      (innerStart.dy + innerEnd.dy) / 2,
    );

    final String wallLenText = (unitFormat == UnitFormat.millimeters)
        ? '${(internalLenM * 1000.0).round()} мм'
        : '${internalLenM.toStringAsFixed(2)} м';

    final qScale = CadTextPainterCache.quantizeScale(canvasScale);
    final tp = textCache.getOrLayout(
      text: wallLenText,
      fontSize: 11.0 / qScale,
      colorArgb: 0xFF0F172A,
      fontWeight: FontWeight.bold,
    );

    final bg = Rect.fromCenter(
      center: mid,
      width: tp.width + 8 / canvasScale,
      height: tp.height + 4 / canvasScale,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bg, Radius.circular(5 / canvasScale)),
      Paint()..color = Colors.white.withValues(alpha: 0.95),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bg, Radius.circular(5 / canvasScale)),
      Paint()
        ..color = const Color(0xFF0D99FF).withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 / canvasScale,
    );
    tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
  }

  static void paintOpeningDimensions(
    Canvas canvas,
    WallOpening op,
    Wall wall,
    double canvasScale,
    UnitFormat unitFormat,
    CadTextPainterCache textCache,
  ) {
    final wStart = Offset(wall.start.x, wall.start.y);
    final wEnd = Offset(wall.end.x, wall.end.y);
    final wallVec = wEnd - wStart;
    final wallLen = wallVec.distance;
    if (wallLen < 1.0) return;

    final dir = wallVec / wallLen;
    final normal = Offset(-dir.dy, dir.dx);
    final offsetNormal = normal * (25.0 / canvasScale);

    final opPos = Offset(op.position.x, op.position.y);
    final centerDist = (opPos - wStart).distance;
    final wPx = op.widthMeters * 100.0;

    final edge1Dist = centerDist - wPx / 2;
    final edge2Dist = centerDist + wPx / 2;

    final ptStart = wStart + offsetNormal;
    final ptEdge1 = wStart + dir * edge1Dist + offsetNormal;
    final ptEdge2 = wStart + dir * edge2Dist + offsetNormal;
    final ptEnd = wEnd + offsetNormal;

    final paint = Paint()
      ..color = const Color(0xFF475569)
      ..strokeWidth = 1.2 / canvasScale;

    canvas.drawLine(ptStart, ptEdge1, paint);
    canvas.drawLine(ptEdge2, ptEnd, paint);

    final tick = normal * (4.0 / canvasScale);
    canvas.drawLine(ptStart - tick, ptStart + tick, paint);
    canvas.drawLine(ptEdge1 - tick, ptEdge1 + tick, paint);
    canvas.drawLine(ptEdge2 - tick, ptEdge2 + tick, paint);
    canvas.drawLine(ptEnd - tick, ptEnd + tick, paint);

    final dimConnPaint = Paint()
      ..color = const Color(0xFF94A3B8).withValues(alpha: 0.6)
      ..strokeWidth = 1.0 / canvasScale
      ..style = PaintingStyle.stroke;

    paintDashedLine(canvas, wStart, ptStart, dimConnPaint, canvasScale);
    paintDashedLine(
      canvas,
      wStart + dir * edge1Dist,
      ptEdge1,
      dimConnPaint,
      canvasScale,
    );
    paintDashedLine(
      canvas,
      wStart + dir * edge2Dist,
      ptEdge2,
      dimConnPaint,
      canvasScale,
    );
    paintDashedLine(canvas, wEnd, ptEnd, dimConnPaint, canvasScale);

    _paintDimText(
      canvas,
      ptStart,
      ptEdge1,
      edge1Dist / 100.0,
      canvasScale,
      unitFormat,
      textCache,
    );
    _paintDimText(
      canvas,
      ptEdge2,
      ptEnd,
      (wallLen - edge2Dist) / 100.0,
      canvasScale,
      unitFormat,
      textCache,
    );
  }

  static void paintCustomDimension(
    Canvas canvas,
    Offset p1,
    Offset p2, {
    required double canvasScale,
    required UnitFormat unitFormat,
    required CadTextPainterCache textCache,
    bool isPreview = false,
    bool isSelected = false,
  }) {
    final vec = p2 - p1;
    final len = vec.distance;
    if (len < 2.0) return;

    final dir = vec / len;
    final normal = Offset(-dir.dy, dir.dx);
    final tick = normal * ((isSelected ? 8.0 : 6.0) / canvasScale);

    final color = isPreview
        ? const Color(0xFF0D99FF)
        : (isSelected ? const Color(0xFFEF4444) : const Color(0xFFD97706));
    final linePaint = Paint()
      ..color = color
      ..strokeWidth = (isSelected ? 3.0 : 1.8) / canvasScale;

    if (isSelected) {
      final haloPaint = Paint()
        ..color = const Color(0xFFEF4444).withValues(alpha: 0.28)
        ..strokeWidth = 10.0 / canvasScale
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(p1, p2, haloPaint);
      canvas.drawCircle(
        p1,
        5.0 / canvasScale,
        Paint()..color = const Color(0xFFEF4444),
      );
      canvas.drawCircle(
        p2,
        5.0 / canvasScale,
        Paint()..color = const Color(0xFFEF4444),
      );
    }

    canvas.drawLine(p1, p2, linePaint);
    canvas.drawLine(p1 - tick, p1 + tick, linePaint);
    canvas.drawLine(p2 - tick, p2 + tick, linePaint);

    _paintDimText(
      canvas,
      p1,
      p2,
      len / 100.0,
      canvasScale,
      unitFormat,
      textCache,
      badgeColor:
          isSelected ? const Color(0xFFFEE2E2) : const Color(0xFFFEF3C7),
    );
  }

  /// Returns traffic-light color for a clearance distance.
  /// green ≥ 0.70 m, yellow 0.50–0.70 m, red < 0.50 m.
  static Color _clearanceColor(double? distM) {
    if (distM == null) return const Color(0xFF64748B);
    if (distM >= 0.70) return const Color(0xFF059669); // green
    if (distM >= 0.50) return const Color(0xFFD97706); // amber
    return const Color(0xFFDC2626); // red
  }

  static void paintFurnitureClearances(
    Canvas canvas,
    InteriorObject obj,
    List<Wall> walls,
    double canvasScale,
    UnitFormat unitFormat,
    bool isSelected,
    CadTextPainterCache textCache, {
    FurnitureWallDistances? precomputedDists,
    /// When true (Clearance Radar mode) always draw all 4 directions with
    /// traffic-light colour coding regardless of selection state.
    bool radarMode = false,
  }) {
    final dists = precomputedDists ??
        ClearanceOps.computeFurnitureWallDistances(
          obj.toGeo(),
          walls.map((w) => w.toGeo()).toList(),
        );
    final halfW = dists.halfExtentXCm;
    final halfD = dists.halfExtentYCm;

    // In radar mode use traffic-light colour per direction; otherwise monochrome.
    Color resolveDirColor(double? distM) => radarMode
        ? _clearanceColor(distM)
        : (isSelected
            ? const Color(0xFF059669)
            : const Color(0xFF64748B).withValues(alpha: 0.65));

    final linePaint = Paint()
      ..color = resolveDirColor(null) // set per-direction below
      ..strokeWidth = (isSelected || radarMode ? 1.6 : 1.1) / canvasScale;

    final badgeBg =
        isSelected ? const Color(0xFFD1FAE5) : const Color(0xFFF1F5F9);
    Color resolveDirBadgeBg(double? distM) {
      if (!radarMode) return badgeBg;
      if (distM == null) return const Color(0xFFF1F5F9);
      if (distM >= 0.70) return const Color(0xFFD1FAE5); // soft green
      if (distM >= 0.50) return const Color(0xFFFEF3C7); // soft amber
      return const Color(0xFFFEE2E2); // soft red
    }

    final pos = Offset(obj.position.x, obj.position.y);

    if (dists.leftWallPt != null &&
        dists.leftDistM != null &&
        dists.leftDistM! >= 0.02) {
      final wPt = Offset(dists.leftWallPt!.x, dists.leftWallPt!.y);
      final objEdge = Offset(pos.dx - halfW, pos.dy);
      linePaint.color = resolveDirColor(dists.leftDistM);
      paintDashedLine(canvas, wPt, objEdge, linePaint, canvasScale);
      _paintDimText(
        canvas,
        wPt,
        objEdge,
        dists.leftDistM!,
        canvasScale,
        unitFormat,
        textCache,
        badgeColor: resolveDirBadgeBg(dists.leftDistM),
      );
    }
    if (dists.rightWallPt != null &&
        dists.rightDistM != null &&
        dists.rightDistM! >= 0.02) {
      final wPt = Offset(dists.rightWallPt!.x, dists.rightWallPt!.y);
      final objEdge = Offset(pos.dx + halfW, pos.dy);
      linePaint.color = resolveDirColor(dists.rightDistM);
      paintDashedLine(canvas, objEdge, wPt, linePaint, canvasScale);
      _paintDimText(
        canvas,
        objEdge,
        wPt,
        dists.rightDistM!,
        canvasScale,
        unitFormat,
        textCache,
        badgeColor: resolveDirBadgeBg(dists.rightDistM),
      );
    }
    if (dists.topWallPt != null &&
        dists.topDistM != null &&
        dists.topDistM! >= 0.02) {
      final wPt = Offset(dists.topWallPt!.x, dists.topWallPt!.y);
      final objEdge = Offset(pos.dx, pos.dy - halfD);
      linePaint.color = resolveDirColor(dists.topDistM);
      paintDashedLine(canvas, wPt, objEdge, linePaint, canvasScale);
      _paintDimText(
        canvas,
        wPt,
        objEdge,
        dists.topDistM!,
        canvasScale,
        unitFormat,
        textCache,
        badgeColor: resolveDirBadgeBg(dists.topDistM),
      );
    }
    if (dists.bottomWallPt != null &&
        dists.bottomDistM != null &&
        dists.bottomDistM! >= 0.02) {
      final wPt = Offset(dists.bottomWallPt!.x, dists.bottomWallPt!.y);
      final objEdge = Offset(pos.dx, pos.dy + halfD);
      linePaint.color = resolveDirColor(dists.bottomDistM);
      paintDashedLine(canvas, objEdge, wPt, linePaint, canvasScale);
      _paintDimText(
        canvas,
        objEdge,
        wPt,
        dists.bottomDistM!,
        canvasScale,
        unitFormat,
        textCache,
        badgeColor: resolveDirBadgeBg(dists.bottomDistM),
      );
    }
  }

  static void paintWallPreview(
    Canvas canvas,
    Offset start,
    Offset end,
    double thicknessCm,
    double canvasScale,
    UnitFormat unitFormat,
    CadTextPainterCache textCache,
  ) {
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = const Color(0xFF0D99FF)
        ..strokeWidth = thicknessCm
        ..strokeCap = StrokeCap.butt,
    );

    final pVec = end - start;
    final pLen = pVec.distance;
    if (pLen > 5.0) {
      final liveLenM = pLen / 100.0;
      final liveLenText = (unitFormat == UnitFormat.millimeters)
          ? '${(liveLenM * 1000.0).round()} мм'
          : '${liveLenM.toStringAsFixed(2)} м';
      final pMid = (start + end) / 2.0;
      final pDir = pVec / pLen;
      final pNorm = Offset(-pDir.dy, pDir.dx);
      final badgeCenter =
          pMid + pNorm * (thicknessCm / 2.0 + 16.0 / canvasScale);

      final qScale = CadTextPainterCache.quantizeScale(canvasScale);
      final tp = textCache.getOrLayout(
        text: liveLenText,
        fontSize: 11.0 / qScale,
        colorArgb: 0xFFFFFFFF,
        fontWeight: FontWeight.bold,
      );
      final bg = Rect.fromCenter(
        center: badgeCenter,
        width: tp.width + 12 / canvasScale,
        height: tp.height + 6 / canvasScale,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bg, Radius.circular(6 / canvasScale)),
        Paint()..color = const Color(0xFF0284C7).withValues(alpha: 0.95),
      );
      tp.paint(canvas, badgeCenter - Offset(tp.width / 2, tp.height / 2));
    }
  }

  static void paintRoomBoxPreview(
    Canvas canvas,
    Rect rect,
    double thicknessCm,
    double canvasScale,
    CadTextPainterCache textCache,
  ) {
    final double inWM = rect.width.abs() / 100.0;
    final double inHM = rect.height.abs() / 100.0;
    final double inAreaSqM = inWM * inHM;

    final t = thicknessCm;
    final h = t / 2.0;
    final outerRect =
        Rect.fromLTRB(rect.left - h, rect.top - h, rect.right + h, rect.bottom + h);

    canvas.drawRect(
      rect,
      Paint()..color = const Color(0xFF0D99FF).withValues(alpha: 0.12),
    );
    canvas.drawRect(
      outerRect,
      Paint()
        ..color = const Color(0xFF0D99FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = t,
    );
    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0xFF10B981)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 / canvasScale,
    );

    final qScale = CadTextPainterCache.quantizeScale(canvasScale, min: 0.6, max: 1.8);
    final tp = textCache.getOrLayout(
      text:
          'ВНУТРЕННИЙ РАЗМЕР В СВЕТУ:\n${inWM.toStringAsFixed(2)} × ${inHM.toStringAsFixed(2)} м\nПлощадь пола: ${inAreaSqM.toStringAsFixed(2)} м²',
      fontSize: 12.0 / qScale,
      colorArgb: 0xFF0F172A,
      fontWeight: FontWeight.bold,
      textAlign: TextAlign.center,
    );

    final bg = Rect.fromCenter(
      center: rect.center,
      width: tp.width + 16 / canvasScale,
      height: tp.height + 12 / canvasScale,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bg, Radius.circular(8 / canvasScale)),
      Paint()..color = Colors.white.withValues(alpha: 0.95),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bg, Radius.circular(8 / canvasScale)),
      Paint()
        ..color = const Color(0xFF10B981)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 / canvasScale,
    );
    tp.paint(
      canvas,
      Offset(rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2),
    );
  }

  static void _paintDimText(
    Canvas canvas,
    Offset p1,
    Offset p2,
    double valueM,
    double canvasScale,
    UnitFormat unitFormat,
    CadTextPainterCache textCache, {
    Color? badgeColor,
  }) {
    if (valueM < 0.05) return;
    final mid = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
    final String dimLabel = (unitFormat == UnitFormat.millimeters)
        ? '${(valueM * 1000.0).round()} мм'
        : '${valueM.toStringAsFixed(2)} м';

    final qScale = CadTextPainterCache.quantizeScale(canvasScale);
    final tp = textCache.getOrLayout(
      text: dimLabel,
      fontSize: 9.5 / qScale,
      colorArgb: 0xFF334155,
      fontWeight: FontWeight.w700,
    );

    final bg = Rect.fromCenter(
      center: mid,
      width: tp.width + 6 / canvasScale,
      height: tp.height + 4 / canvasScale,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bg, Radius.circular(4 / canvasScale)),
      Paint()
        ..color = (badgeColor ?? const Color(0xFFF1F5F9)).withValues(alpha: 0.94),
    );
    tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
  }

  static void paintDashedLine(
    Canvas canvas,
    Offset p1,
    Offset p2,
    Paint paint,
    double canvasScale,
  ) {
    final totalDist = (p2 - p1).distance;
    if (totalDist < 1.0) return;
    final dir = (p2 - p1) / totalDist;
    final dashLen = 10.0 / canvasScale;
    final gapLen = 6.0 / canvasScale;
    double curr = 0.0;
    while (curr < totalDist) {
      final end = math.min(curr + dashLen, totalDist);
      canvas.drawLine(p1 + dir * curr, p1 + dir * end, paint);
      curr += dashLen + gapLen;
    }
  }
}
