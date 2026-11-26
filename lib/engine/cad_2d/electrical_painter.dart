import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/geometry/electrical_snap.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/vec2.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/electrical_item.dart';
import '../../domain/models/wall.dart';
import 'cad_2d_painter.dart' show CadDerivedGeometryCache, CadTextPainterCache;

abstract final class ElectricalPainter {
  static void paintItem(
    Canvas canvas,
    ElectricalItem item, {
    required bool isSelected,
    required bool isDarkTheme,
    required double canvasScale,
    required UnitFormat unitFormat,
    required bool showDimensionsLayer,
    required bool showSocketDimensions,
    required bool showLightDimensions,
    required bool showElectricalLabels,
    required CadDerivedGeometryCache derivedCache,
    required CadTextPainterCache textCache,
  }) {
    final qScale = CadTextPainterCache.quantizeScale(canvasScale);
    final double r = 8.5 / canvasScale.clamp(0.6, 2.0);
    final pos = Offset(item.position.x, item.position.y);

    if (item.type == ElectricalType.light) {
      if (showDimensionsLayer && showLightDimensions) {
        final nearestWalls = derivedCache.lightNearestWalls[item.id] ?? const [];
        for (final wInfo in nearestWalls) {
          final pWall = wInfo.proj;
          final distM = wInfo.distCm / 100.0;
          final distText = (unitFormat == UnitFormat.millimeters)
              ? '${(distM * 1000.0).round()} мм'
              : '${distM.toStringAsFixed(2)} м';

          final dimPaint = Paint()
            ..color = (isDarkTheme ? Colors.white54 : const Color(0xFF64748B))
                .withValues(alpha: isSelected ? 0.95 : 0.65)
            ..strokeWidth = 1.0 / canvasScale
            ..style = PaintingStyle.stroke;

          canvas.drawLine(pos, pWall, dimPaint);

          final tickVec = pos - pWall;
          if (tickVec.distance > 0.1) {
            final norm = Offset(-tickVec.dy, tickVec.dx) /
                tickVec.distance *
                (4.0 / canvasScale);
            canvas.drawLine(pWall - norm, pWall + norm, dimPaint);
          }

          final midPt = Offset(
            (pos.dx + pWall.dx) / 2,
            (pos.dy + pWall.dy) / 2,
          );
          final tp = textCache.getOrLayout(
            text: distText,
            fontSize: 9.0 / qScale,
            colorArgb: isDarkTheme ? 0xFFFFFFFF : 0xFF0F172A,
            fontWeight: FontWeight.bold,
          );

          final bg = Rect.fromCenter(
            center: midPt,
            width: tp.width + 6 / canvasScale,
            height: tp.height + 2 / canvasScale,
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
              ..color = isDarkTheme ? Colors.white24 : const Color(0xFFCBD5E1)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.8 / canvasScale,
          );
          tp.paint(
            canvas,
            Offset(midPt.dx - tp.width / 2, midPt.dy - tp.height / 2),
          );
        }
      }
    } else if (showDimensionsLayer && showSocketDimensions) {
      final base = derivedCache.electricalWallBindingsBase[item.id];
      if (base != null) {
        final proj = Offset(base.proj.x, base.proj.y);
        if ((pos - proj).distance < 120.0) {
          final u = Offset(
                base.wall.end.x - base.wall.start.x,
                base.wall.end.y - base.wall.start.y,
              ) /
              base.wallLenCm;
          final roomDir = Offset(base.roomDir.x, base.roomDir.y);
          final halfThick = base.side >= 0
              ? base.wall.halfSideACm
              : base.wall.halfSideBCm;
          final cornerCenter = base.fromStart
              ? Offset(base.wall.start.x, base.wall.start.y)
              : Offset(base.wall.end.x, base.wall.end.y);

          final distM = base.distCm / 100.0;
          final distText = (unitFormat == UnitFormat.millimeters)
              ? '${(distM * 1000.0).round()} мм'
              : '${distM.toStringAsFixed(2)} м';

          final cornerFace = cornerCenter + roomDir * halfThick;
          final socketFace = proj + roomDir * halfThick;
          final dimOffset = roomDir * (r + 18.0 / canvasScale);
          final dimP1 = cornerFace + dimOffset;
          final dimP2 = socketFace + dimOffset;

          final guidePaint = Paint()
            ..color =
                (isDarkTheme ? Colors.white70 : const Color(0xFF475569))
                    .withValues(alpha: isSelected ? 0.95 : 0.75)
            ..strokeWidth = 1.0 / canvasScale
            ..style = PaintingStyle.stroke;

          canvas.drawLine(
            cornerFace,
            dimP1 + roomDir * (3.5 / canvasScale),
            guidePaint,
          );
          canvas.drawLine(
            socketFace,
            dimP2 + roomDir * (3.5 / canvasScale),
            guidePaint,
          );
          canvas.drawLine(dimP1, dimP2, guidePaint);

          final slashVec = u + roomDir;
          final slash = (slashVec.distance > 0.001
                  ? slashVec / slashVec.distance
                  : slashVec) *
              (4.0 / canvasScale);
          canvas.drawLine(dimP1 - slash, dimP1 + slash, guidePaint);
          canvas.drawLine(dimP2 - slash, dimP2 + slash, guidePaint);

          final midPt = Offset(
            (dimP1.dx + dimP2.dx) / 2,
            (dimP1.dy + dimP2.dy) / 2,
          );
          final tpDist = textCache.getOrLayout(
            text: distText,
            fontSize: 9.0 / qScale,
            colorArgb: isDarkTheme ? 0xFFFFFFFF : 0xFF0F172A,
            fontWeight: FontWeight.bold,
          );

          final bgDist = Rect.fromCenter(
            center: midPt,
            width: tpDist.width + 8 / canvasScale,
            height: tpDist.height + 4 / canvasScale,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(bgDist, Radius.circular(3 / canvasScale)),
            Paint()
              ..color = (isDarkTheme ? const Color(0xFF0F172A) : Colors.white)
                  .withValues(alpha: 0.96),
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(bgDist, Radius.circular(3 / canvasScale)),
            Paint()
              ..color = isSelected
                  ? const Color(0xFF0D99FF)
                  : (isDarkTheme ? Colors.white30 : const Color(0xFF94A3B8))
              ..style = PaintingStyle.stroke
              ..strokeWidth = (isSelected ? 1.4 : 0.8) / canvasScale,
          );
          tpDist.paint(
            canvas,
            Offset(midPt.dx - tpDist.width / 2, midPt.dy - tpDist.height / 2),
          );
        }
      }
    }

    final Color symbolColor =
        isDarkTheme ? Colors.white : const Color(0xFF18181B);
    final Color symbolFill =
        isDarkTheme ? const Color(0xFF1E293B) : Colors.white;

    if (isSelected) {
      canvas.drawCircle(
        pos,
        r + 4.5 / canvasScale,
        Paint()
          ..color = const Color(0xFF0D99FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 / canvasScale,
      );
    }

    canvas.drawCircle(pos, r, Paint()..color = symbolFill);
    canvas.drawCircle(
      pos,
      r,
      Paint()
        ..color = symbolColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 / canvasScale,
    );

    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    canvas.rotate(item.rotationDeg * math.pi / 180.0);

    if (item.type == ElectricalType.socket) {
      final rect = Rect.fromCircle(center: Offset.zero, radius: r * 0.72);
      canvas.drawArc(
        rect,
        0,
        math.pi,
        false,
        Paint()
          ..color = symbolColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / canvasScale,
      );
      if (item.subType == 'socket_double') {
        final p = Paint()
          ..color = symbolColor
          ..strokeWidth = 1.3 / canvasScale;
        canvas.drawLine(Offset(-r * 0.35, 0), Offset(-r * 0.35, -r * 0.6), p);
        canvas.drawLine(Offset(0, 0), Offset(0, -r * 0.6), p);
        canvas.drawLine(Offset(r * 0.35, 0), Offset(r * 0.35, -r * 0.6), p);
      } else {
        final p = Paint()
          ..color = symbolColor
          ..strokeWidth = 1.3 / canvasScale;
        canvas.drawLine(Offset(-r * 0.28, 0), Offset(-r * 0.28, -r * 0.55), p);
        canvas.drawLine(Offset(r * 0.28, 0), Offset(r * 0.28, -r * 0.55), p);
      }
    } else if (item.type == ElectricalType.switchItem) {
      canvas.drawCircle(Offset.zero, r * 0.32, Paint()..color = symbolColor);
      final p = Paint()
        ..color = symbolColor
        ..strokeWidth = 1.5 / canvasScale;
      canvas.drawLine(Offset.zero, Offset(r * 0.75, -r * 0.75), p);
      canvas.drawLine(
        Offset(r * 0.75, -r * 0.75),
        Offset(r * 0.4, -r * 0.75),
        p,
      );
      if (item.subType == 'switch_2k') {
        canvas.drawLine(
          Offset(r * 0.55, -r * 0.55),
          Offset(r * 0.2, -r * 0.55),
          p,
        );
      }
    } else {
      if (item.subType == 'spot') {
        canvas.drawCircle(Offset.zero, r * 0.45, Paint()..color = symbolColor);
      } else {
        final p = Paint()
          ..color = symbolColor
          ..strokeWidth = 1.5 / canvasScale;
        canvas.drawLine(Offset(-r * 0.55, -r * 0.55), Offset(r * 0.55, r * 0.55), p);
        canvas.drawLine(Offset(-r * 0.55, r * 0.55), Offset(r * 0.55, -r * 0.55), p);
      }
    }
    canvas.restore();

    if (item.type != ElectricalType.light) {
      final hText = (unitFormat == UnitFormat.millimeters)
          ? 'h=${item.heightFromFloorMm.round()} мм'
          : 'h=${(item.heightFromFloorMm / 1000.0).toStringAsFixed(2)} м';

      final tpH = textCache.getOrLayout(
        text: hText,
        fontSize: 8.5 / qScale,
        colorArgb: isDarkTheme ? 0xB3FFFFFF : 0xFF334155,
        fontWeight: FontWeight.bold,
      );

      final hOffset =
          Offset(pos.dx + r + 4 / canvasScale, pos.dy - tpH.height / 2);
      final bgH = Rect.fromLTWH(
        hOffset.dx - 2 / canvasScale,
        hOffset.dy - 1 / canvasScale,
        tpH.width + 4 / canvasScale,
        tpH.height + 2 / canvasScale,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bgH, Radius.circular(3 / canvasScale)),
        Paint()
          ..color = (isDarkTheme ? const Color(0xFF1E293B) : Colors.white)
              .withValues(alpha: 0.9),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bgH, Radius.circular(3 / canvasScale)),
        Paint()
          ..color = isDarkTheme ? Colors.white24 : const Color(0xFFCBD5E1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8 / canvasScale,
      );
      tpH.paint(canvas, hOffset);
    }

    if (showElectricalLabels && item.showLabel && item.groupLabel.isNotEmpty) {
      final tpLabel = textCache.getOrLayout(
        text: item.groupLabel,
        fontSize: 9.0 / qScale,
        colorArgb: isDarkTheme ? 0xFFFFFFFF : 0xFF0F172A,
        fontWeight: FontWeight.bold,
      );

      Offset labelCenter = Offset(pos.dx, pos.dy - r - 8 / canvasScale);
      final base = derivedCache.electricalWallBindingsBase[item.id];
      if (item.type != ElectricalType.light && base != null) {
        final roomDir = Offset(base.roomDir.x, base.roomDir.y);
        labelCenter = pos + roomDir * (r + 14.0 / canvasScale);
      }

      final bgLabel = Rect.fromCenter(
        center: labelCenter,
        width: tpLabel.width + 8 / canvasScale,
        height: tpLabel.height + 3 / canvasScale,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bgLabel, Radius.circular(3 / canvasScale)),
        Paint()
          ..color = (isDarkTheme
                  ? const Color(0xFF0F172A)
                  : const Color(0xFFF1F5F9))
              .withValues(alpha: 0.95),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bgLabel, Radius.circular(3 / canvasScale)),
        Paint()
          ..color = isDarkTheme ? Colors.white38 : const Color(0xFF94A3B8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9 / canvasScale,
      );
      tpLabel.paint(
        canvas,
        Offset(
          labelCenter.dx - tpLabel.width / 2,
          labelCenter.dy - tpLabel.height / 2,
        ),
      );
    }
  }

  static void paintPlacementPreview(
    Canvas canvas,
    ({
      ElectricalType type,
      String subType,
      String name,
      double defaultHeightMm,
    }) preset,
    Offset cursorWorld, {
    required List<Wall> walls,
    required double canvasScale,
    required bool isDarkTheme,
    required UnitFormat unitFormat,
    required CadTextPainterCache textCache,
  }) {
    final wallGeos = walls.map((w) => w.toGeo()).toList();
    final snapRes = ElectricalSnap.snapElectricalToWall(
      Vec2(cursorWorld.dx, cursorWorld.dy),
      preset.type == ElectricalType.light,
      wallGeos,
    );
    final pos = Offset(snapRes.pos.x, snapRes.pos.y);
    final r = 8.5 / canvasScale.clamp(0.6, 2.0);
    final qScale = CadTextPainterCache.quantizeScale(canvasScale);

    canvas.drawCircle(
      pos,
      r + 6 / canvasScale,
      Paint()
        ..color = const Color(0xFF0D99FF).withValues(alpha: 0.25)
        ..style = PaintingStyle.fill,
    );

    final Color symbolColor =
        (isDarkTheme ? Colors.white : Colors.black87).withValues(alpha: 0.75);
    final Color symbolFill =
        (isDarkTheme ? const Color(0xFF1E293B) : Colors.white)
            .withValues(alpha: 0.85);

    canvas.drawCircle(pos, r, Paint()..color = symbolFill);
    canvas.drawCircle(
      pos,
      r,
      Paint()
        ..color = symbolColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 / canvasScale,
    );

    if (preset.type == ElectricalType.light) {
      final nearestWalls =
          ElectricalSnap.findNearestWallsForLightOnWalls(snapRes.pos, wallGeos);
      for (final wInfo in nearestWalls) {
        final pWall = Offset(wInfo.proj.x, wInfo.proj.y);
        final distM = wInfo.distCm / 100.0;
        final distText = (unitFormat == UnitFormat.millimeters)
            ? '${(distM * 1000.0).round()} мм'
            : '${distM.toStringAsFixed(2)} м';

        final dimPaint = Paint()
          ..color = const Color(0xFF0D99FF).withValues(alpha: 0.8)
          ..strokeWidth = 1.2 / canvasScale
          ..style = PaintingStyle.stroke;

        canvas.drawLine(pos, pWall, dimPaint);

        final midPt = Offset((pos.dx + pWall.dx) / 2, (pos.dy + pWall.dy) / 2);
        final tp = textCache.getOrLayout(
          text: distText,
          fontSize: 9.0 / qScale,
          colorArgb: 0xFFFFFFFF,
          fontWeight: FontWeight.bold,
        );

        final bg = Rect.fromCenter(
          center: midPt,
          width: tp.width + 6 / canvasScale,
          height: tp.height + 2 / canvasScale,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(bg, Radius.circular(3 / canvasScale)),
          Paint()..color = const Color(0xFF0D99FF).withValues(alpha: 0.9),
        );
        tp.paint(canvas, Offset(midPt.dx - tp.width / 2, midPt.dy - tp.height / 2));
      }
    } else if (snapRes.wall != null) {
      final w = snapRes.wall!;
      final wStart = Offset(w.start.x, w.start.y);
      final wEnd = Offset(w.end.x, w.end.y);
      final wallVec = wEnd - wStart;
      final wallLen = wallVec.distance;
      if (wallLen > 0.1) {
        final u = wallVec / wallLen;
        final norm = Offset(-u.dy, u.dx);
        final projVec =
            SegmentOps.projectPointOnSegment(snapRes.pos, w.start, w.end);
        final proj = Offset(projVec.x, projVec.y);
        final toPos = pos - proj;
        final side =
            (toPos.dx * norm.dx + toPos.dy * norm.dy) >= 0 ? 1.0 : -1.0;
        final roomDir = norm * side;
        final halfThick = w.thicknessCm / 2.0;

        final dStart = (proj - wStart).distance;
        final dEnd = (proj - wEnd).distance;
        final cornerCenter = dStart <= dEnd ? wStart : wEnd;
        final distM = math.min(dStart, dEnd) / 100.0;
        final distText = (unitFormat == UnitFormat.millimeters)
            ? '${(distM * 1000.0).round()} мм'
            : '${distM.toStringAsFixed(2)} м';

        final cornerFace = cornerCenter + roomDir * halfThick;
        final socketFace = proj + roomDir * halfThick;
        final dimOffset = roomDir * (r + 18.0 / canvasScale);
        final dimP1 = cornerFace + dimOffset;
        final dimP2 = socketFace + dimOffset;

        final dimPaint = Paint()
          ..color = const Color(0xFF0D99FF).withValues(alpha: 0.85)
          ..strokeWidth = 1.2 / canvasScale
          ..style = PaintingStyle.stroke;

        canvas.drawLine(
          cornerFace,
          dimP1 + roomDir * (3.5 / canvasScale),
          dimPaint,
        );
        canvas.drawLine(
          socketFace,
          dimP2 + roomDir * (3.5 / canvasScale),
          dimPaint,
        );
        canvas.drawLine(dimP1, dimP2, dimPaint);

        final slashVec = u + roomDir;
        final slash = (slashVec.distance > 0.001
                ? slashVec / slashVec.distance
                : slashVec) *
            (4.0 / canvasScale);
        canvas.drawLine(dimP1 - slash, dimP1 + slash, dimPaint);
        canvas.drawLine(dimP2 - slash, dimP2 + slash, dimPaint);

        final midPt = Offset(
          (dimP1.dx + dimP2.dx) / 2,
          (dimP1.dy + dimP2.dy) / 2,
        );
        final tp = textCache.getOrLayout(
          text: distText,
          fontSize: 9.0 / qScale,
          colorArgb: 0xFFFFFFFF,
          fontWeight: FontWeight.bold,
        );

        final bg = Rect.fromCenter(
          center: midPt,
          width: tp.width + 6 / canvasScale,
          height: tp.height + 2 / canvasScale,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(bg, Radius.circular(3 / canvasScale)),
          Paint()..color = const Color(0xFF0D99FF).withValues(alpha: 0.9),
        );
        tp.paint(
          canvas,
          Offset(midPt.dx - tp.width / 2, midPt.dy - tp.height / 2),
        );
      }
    }
  }
}
