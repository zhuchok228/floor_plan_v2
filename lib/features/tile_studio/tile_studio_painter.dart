import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/geometry/vec2.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/tile_layout_config.dart';
import 'tile_models.dart';

class TileStudioInteractivePainter extends CustomPainter {
  final List<Vec2> polygon;
  final List<List<Vec2>> holes;
  final TileLayoutConfig config;
  final TileCalculationReport report;
  final bool isDark;
  final bool isWallMode;
  final List<WallSegmentElevation> wallSegments;
  final List<WallOpeningElevation> wallOpenings;
  final List<TileObstacle> obstacles;
  final double wallHeightCm;
  final ui.Image? tileTextureImage;
  final double viewportScale;
  final Offset viewportPan;
  final int configEpoch;

  TileStudioInteractivePainter({
    required this.polygon,
    this.holes = const [],
    required this.config,
    required this.report,
    required this.isDark,
    this.isWallMode = false,
    this.wallSegments = const [],
    this.wallOpenings = const [],
    this.obstacles = const [],
    this.wallHeightCm = 270.0,
    this.tileTextureImage,
    this.viewportScale = 1.0,
    this.viewportPan = Offset.zero,
    this.configEpoch = 0,
  });

  static ({double scale, double offsetX, double offsetY, Rect2 box})
      computeViewportTransform(
    List<Vec2> polygon,
    Size size, {
    double viewportScale = 1.0,
    Offset viewportPan = Offset.zero,
  }) {
    double minX = polygon.first.x;
    double maxX = polygon.first.x;
    double minY = polygon.first.y;
    double maxY = polygon.first.y;
    for (int i = 1; i < polygon.length; i++) {
      final p = polygon[i];
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }
    final roomW = math.max(1.0, maxX - minX);
    final roomH = math.max(1.0, maxY - minY);
    const pad = 70.0;
    final scaleX = math.max(0.01, (size.width - pad * 2) / roomW);
    final scaleY = math.max(0.01, (size.height - pad * 2) / roomH);
    final baseScale = math.min(scaleX, scaleY).clamp(0.01, 10.0);
    final totalScale = (baseScale * viewportScale).clamp(0.01, 30.0);

    final offsetX =
        (size.width - roomW * totalScale) / 2.0 - minX * totalScale + viewportPan.dx;
    final offsetY =
        (size.height - roomH * totalScale) / 2.0 - minY * totalScale + viewportPan.dy;
    return (
      scale: totalScale,
      offsetX: offsetX,
      offsetY: offsetY,
      box: Rect2(minX, minY, maxX, maxY),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (polygon.length < 3 || size.isEmpty) return;

    final vp = computeViewportTransform(
      polygon,
      size,
      viewportScale: viewportScale,
      viewportPan: viewportPan,
    );
    final scale = vp.scale;
    final offsetX = vp.offsetX;
    final offsetY = vp.offsetY;
    final minX = vp.box.left;
    final maxX = vp.box.right;
    final minY = vp.box.top;
    final maxY = vp.box.bottom;
    final roomW = vp.box.width;
    final roomH = vp.box.height;

    final bgPaint = Paint()
      ..color = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    canvas.drawRect(Offset.zero & size, bgPaint);

    if (config.showStudioGrid) {
      final gridPaint = Paint()
        ..color = isDark ? const Color(0x15FFFFFF) : const Color(0x15000000)
        ..strokeWidth = 1.0;
      for (double x = 0; x <= size.width; x += 30.0) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      }
      for (double y = 0; y <= size.height; y += 30.0) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
      }
    }

    canvas.save();
    canvas.translate(offsetX, offsetY);
    canvas.scale(scale);

    final worldViewRect = Rect2(
      -offsetX / scale,
      -offsetY / scale,
      (size.width - offsetX) / scale,
      (size.height - offsetY) / scale,
    );

    final roomPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addPolygon(polygon.map((p) => Offset(p.x, p.y)).toList(), true);
    for (final h in holes) {
      if (h.length >= 3) {
        roomPath.addPolygon(h.map((p) => Offset(p.x, p.y)).toList(), true);
      }
    }

    // Background grout / base surface inside clipped room
    final jointColor = Color(config.jointColorArgb);
    final basePaint = Paint()
      ..color = tileTextureImage != null
          ? jointColor
          : (isDark ? const Color(0xFF1E293B) : const Color(0xFFFFFFFF));
    canvas.drawPath(roomPath, basePaint);

    canvas.save();
    canvas.clipPath(roomPath);

    final tileWCm = config.tileWidthMm / 10.0;
    final tileHCm = config.tileHeightMm / 10.0;
    final minTileScreenPx = math.min(tileWCm, tileHCm) * scale;
    final jointPaint = Paint()
      ..color = jointColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8 / scale, config.jointWidthMm / 10.0);

    final fullAlpha = tileTextureImage != null ? 0.28 : (isDark ? 0.45 : 0.35);
    final critAlpha = tileTextureImage != null ? 0.42 : (isDark ? 0.65 : 0.55);

    final fullPaint = Paint()
      ..color = const Color(0xFF10B981).withValues(alpha: fullAlpha)
      ..style = PaintingStyle.fill;
    final largePaint = Paint()
      ..color = const Color(0xFFF59E0B).withValues(alpha: fullAlpha)
      ..style = PaintingStyle.fill;
    final smallPaint = Paint()
      ..color = const Color(0xFF3B82F6).withValues(alpha: fullAlpha)
      ..style = PaintingStyle.fill;
    final critPaint = Paint()
      ..color = const Color(0xFFEF4444).withValues(alpha: critAlpha)
      ..style = PaintingStyle.fill;
    final neutralPaint = Paint()
      ..color = isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9)
      ..style = PaintingStyle.fill;
    final alertBorder = Paint()
      ..color = const Color(0xFFDC2626)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2 / scale;

    if (minTileScreenPx < 4.0 && report.pieces.length > 800) {
      // Screen-space LOD: zoomed out mosaic renders as a clean grout-tinted fill
      canvas.drawPath(
        roomPath,
        Paint()
          ..color = tileTextureImage != null
              ? jointColor.withValues(alpha: 0.55)
              : (config.showCutColors
                  ? const Color(0xFF10B981).withValues(alpha: 0.35)
                  : neutralPaint.color),
      );
    } else {
      final texImg = tileTextureImage;
      final texPaint = Paint()..style = PaintingStyle.fill;
      final bool drawNumbers =
          config.showTileNumbers && tileWCm * scale >= 26.0 && tileHCm * scale >= 16.0;
      final textCache = <String, TextPainter>{};

      for (final piece in report.pieces) {
        if (!piece.bounds.overlaps(worldViewRect)) continue;

        final polys = piece.renderPolygons;
        for (final poly in polys) {
          if (poly.length < 3) continue;
          final path = Path()
            ..addPolygon(poly.map((v) => Offset(v.x, v.y)).toList(), true);

          if (texImg != null && piece.unclippedQuad.length >= 4) {
            final q0 = piece.unclippedQuad[0];
            final q1 = piece.unclippedQuad[1];
            final q3 = piece.unclippedQuad[3];
            final du = Offset((q1.x - q0.x) / texImg.width, (q1.y - q0.y) / texImg.width);
            final dv = Offset((q3.x - q0.x) / texImg.height, (q3.y - q0.y) / texImg.height);
            final m = Float64List(16)
              ..[0] = du.dx
              ..[1] = du.dy
              ..[4] = dv.dx
              ..[5] = dv.dy
              ..[10] = 1.0
              ..[12] = q0.x
              ..[13] = q0.y
              ..[15] = 1.0;
            final shader = ui.ImageShader(
              texImg,
              ui.TileMode.repeated,
              ui.TileMode.repeated,
              m,
            );
            texPaint.shader = shader;
            canvas.drawPath(path, texPaint);
            texPaint.shader = null;
            shader.dispose();
          }

          if (config.showCutColors) {
            final Paint overlay = switch (piece.cutType) {
              TileCutType.full => fullPaint,
              TileCutType.large => largePaint,
              TileCutType.small => smallPaint,
              TileCutType.critical => critPaint,
            };
            canvas.drawPath(path, overlay);
          } else if (texImg == null) {
            canvas.drawPath(path, neutralPaint);
          }

          if (minTileScreenPx >= 4.0) {
            canvas.drawPath(path, jointPaint);
          }
          if (piece.cutType == TileCutType.critical) {
            canvas.drawPath(path, alertBorder);
          }
        }

        if (drawNumbers) {
          final fontSize = (10.0 / scale).clamp(4.0, 14.0);
          String label = '${piece.id}';
          if (piece.cutType != TileCutType.full) {
            final wMm = (piece.clippedWidthCm * 10).round();
            final hMm = (piece.clippedHeightCm * 10).round();
            label = '${piece.id}\n$wMm×$hMm';
          }
          final tp = textCache.putIfAbsent(
            label,
            () => TextPainter(
              text: TextSpan(
                text: label,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  height: 1.1,
                ),
              ),
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
            )..layout(),
          );
          final c = piece.bounds.center;
          tp.paint(canvas, Offset(c.x - tp.width / 2, c.y - tp.height / 2));
        }
      }
      for (final tp in textCache.values) {
        tp.dispose();
      }
    }

    canvas.restore(); // Restore clip

    // Draw interior zone holes outline if any in floor mode
    if (!isWallMode && holes.isNotEmpty) {
      final holeStroke = Paint()
        ..color = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 / scale;
      for (final h in holes) {
        if (h.length < 3) continue;
        final hp = Path()
          ..addPolygon(h.map((v) => Offset(v.x, v.y)).toList(), true);
        canvas.drawPath(hp, holeStroke);
      }
    }

    // In Wall Mode: draw door/window cutouts & wall obstacles
    if (isWallMode) {
      for (final op in wallOpenings) {
        final opRect = Rect.fromLTRB(
          op.rect.left,
          op.rect.top,
          op.rect.right,
          op.rect.bottom,
        );
        final opBg = Paint()
          ..color = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
        canvas.drawRect(opRect, opBg);
        final opBorder = Paint()
          ..color = op.type == OpeningType.door
              ? const Color(0xFFD97706)
              : const Color(0xFF0284C7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 / scale;
        canvas.drawRect(opRect, opBorder);

        final opTp = TextPainter(
          text: TextSpan(
            text: op.label,
            style: TextStyle(
              fontSize: (11.0 / scale).clamp(6.0, 14.0),
              fontWeight: FontWeight.bold,
              color: op.type == OpeningType.door
                  ? const Color(0xFFD97706)
                  : const Color(0xFF0284C7),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        opTp.paint(
          canvas,
          opRect.center - Offset(opTp.width / 2, opTp.height / 2),
        );
        opTp.dispose();
      }

      for (final obs in obstacles) {
        final obsBottom = (wallHeightCm - obs.bottomCm).clamp(0.0, wallHeightCm);
        final obsTop = (obsBottom - obs.heightCm).clamp(0.0, wallHeightCm);
        final obsLeft = obs.xCm.clamp(0.0, roomW);
        final obsRight = (obs.xCm + obs.widthCm).clamp(0.0, roomW);
        if (obsRight <= obsLeft + 0.5 || obsBottom <= obsTop + 0.5) continue;

        final obsRect = Rect.fromLTRB(obsLeft, obsTop, obsRight, obsBottom);
        canvas.drawRect(
          obsRect,
          Paint()
            ..color = isDark
                ? const Color(0xFF1E293B).withValues(alpha: 0.92)
                : const Color(0xFFE2E8F0).withValues(alpha: 0.92),
        );
        // Diagonal hatch inside obstacle
        canvas.save();
        canvas.clipRect(obsRect);
        final hatchPaint = Paint()
          ..color = const Color(0xFF9333EA).withValues(alpha: 0.35)
          ..strokeWidth = 1.2 / scale;
        final step = 12.0;
        for (double d = -obsRect.height; d < obsRect.width + obsRect.height; d += step) {
          canvas.drawLine(
            Offset(obsRect.left + d, obsRect.top),
            Offset(obsRect.left + d - obsRect.height, obsRect.bottom),
            hatchPaint,
          );
        }
        canvas.restore();

        canvas.drawRect(
          obsRect,
          Paint()
            ..color = const Color(0xFF9333EA)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0 / scale,
        );

        final obsTp = TextPainter(
          text: TextSpan(
            text: '${obs.label}\n${(obs.widthCm / 100).toStringAsFixed(2)}×${(obs.heightCm / 100).toStringAsFixed(2)}м',
            style: TextStyle(
              fontSize: (10.0 / scale).clamp(5.0, 13.0),
              fontWeight: FontWeight.bold,
              color: isDark ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE),
            ),
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
        )..layout();
        obsTp.paint(
          canvas,
          obsRect.center - Offset(obsTp.width / 2, obsTp.height / 2),
        );
        obsTp.dispose();
      }
    }

    // Room wall perimeter
    final wallBorderPaint = Paint()
      ..color = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5 / scale
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(roomPath, wallBorderPaint);

    // Wall dividers & outer corner markers
    if (isWallMode && wallSegments.length > 1) {
      final divPaint = Paint()
        ..color = const Color(0xFF0D9488)
        ..strokeWidth = 2.0 / scale;

      for (int i = 0; i < wallSegments.length; i++) {
        final seg = wallSegments[i];
        if (i > 0) {
          canvas.drawLine(
            Offset(seg.startXCm, minY),
            Offset(seg.startXCm, maxY),
            divPaint,
          );
        }
        if (seg.hasOuterCornerAtEnd) {
          canvas.drawLine(
            Offset(seg.endXCm, minY),
            Offset(seg.endXCm, maxY),
            Paint()
              ..color = const Color(0xFFF59E0B)
              ..strokeWidth = 3.0 / scale,
          );
        }
        final segTp = TextPainter(
          text: TextSpan(
            text: seg.label,
            style: TextStyle(
              fontSize: (11.0 / scale).clamp(7.0, 14.0),
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0D9488),
              backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        segTp.paint(
          canvas,
          Offset(
            (seg.startXCm + seg.endXCm) / 2 - segTp.width / 2,
            minY + 6.0 / scale,
          ),
        );
        segTp.dispose();
      }
    }

    // Base point marker
    if (config.showBasePointMarker) {
      final anchorPt = _anchorOffset(vp.box, config);
      final anchorRadius = 8.0 / scale;
      canvas.drawCircle(
        anchorPt,
        anchorRadius,
        Paint()
          ..color = const Color(0xFF06B6D4)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        anchorPt,
        anchorRadius,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 / scale,
      );

      final chLen = 14.0 / scale;
      final chPaint = Paint()
        ..color = Colors.white
        ..strokeWidth = 1.8 / scale;
      canvas.drawLine(
        anchorPt - Offset(chLen, 0),
        anchorPt + Offset(chLen, 0),
        chPaint,
      );
      canvas.drawLine(
        anchorPt - Offset(0, chLen),
        anchorPt + Offset(0, chLen),
        chPaint,
      );

      final anchorTp = TextPainter(
        text: TextSpan(
          text: '🎯 (0,0)',
          style: TextStyle(
            fontSize: (11.0 / scale).clamp(6.0, 14.0),
            fontWeight: FontWeight.bold,
            color: const Color(0xFF06B6D4),
            backgroundColor: isDark ? Colors.black87 : Colors.white70,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      anchorTp.paint(
        canvas,
        anchorPt + Offset(anchorRadius + 2.0 / scale, -anchorTp.height / 2),
      );
      anchorTp.dispose();
    }

    final dimPaint = Paint()
      ..color = isDark ? Colors.cyanAccent : const Color(0xFF0284C7)
      ..strokeWidth = 1.5 / scale;
    final dimTextSize = (11.0 / scale).clamp(6.0, 14.0);

    final topDimY = minY - 24.0 / scale;
    canvas.drawLine(Offset(minX, topDimY), Offset(maxX, topDimY), dimPaint);
    canvas.drawLine(
      Offset(minX, topDimY - 6.0 / scale),
      Offset(minX, topDimY + 6.0 / scale),
      dimPaint,
    );
    canvas.drawLine(
      Offset(maxX, topDimY - 6.0 / scale),
      Offset(maxX, topDimY + 6.0 / scale),
      dimPaint,
    );
    final topTp = TextPainter(
      text: TextSpan(
        text: isWallMode
            ? 'Периметр стен: ${(roomW * 10).round()} мм (${(roomW / 100).toStringAsFixed(2)} м)'
            : '${(roomW * 10).round()} мм (${(roomW / 100).toStringAsFixed(2)} м)',
        style: TextStyle(
          fontSize: dimTextSize,
          fontWeight: FontWeight.bold,
          color: isDark ? Colors.cyanAccent : const Color(0xFF0284C7),
          backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    topTp.paint(
      canvas,
      Offset((minX + maxX) / 2 - topTp.width / 2, topDimY - topTp.height - 2.0 / scale),
    );
    topTp.dispose();

    final leftDimX = minX - 24.0 / scale;
    canvas.drawLine(Offset(leftDimX, minY), Offset(leftDimX, maxY), dimPaint);
    canvas.drawLine(
      Offset(leftDimX - 6.0 / scale, minY),
      Offset(leftDimX + 6.0 / scale, minY),
      dimPaint,
    );
    canvas.drawLine(
      Offset(leftDimX - 6.0 / scale, maxY),
      Offset(leftDimX + 6.0 / scale, maxY),
      dimPaint,
    );
    final leftTp = TextPainter(
      text: TextSpan(
        text: isWallMode
            ? 'Высота: ${(roomH * 10).round()} мм (${(roomH / 100).toStringAsFixed(2)} м)'
            : '${(roomH * 10).round()} мм (${(roomH / 100).toStringAsFixed(2)} м)',
        style: TextStyle(
          fontSize: dimTextSize,
          fontWeight: FontWeight.bold,
          color: isDark ? Colors.cyanAccent : const Color(0xFF0284C7),
          backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    leftTp.paint(
      canvas,
      Offset(leftDimX - leftTp.width - 4.0 / scale, (minY + maxY) / 2 - leftTp.height / 2),
    );
    leftTp.dispose();

    canvas.restore();
  }

  static Offset _anchorOffset(Rect2 box, TileLayoutConfig config) {
    switch (config.originAlignment) {
      case TileOriginAlignment.center:
        return Offset(
          box.center.x + config.offsetXCm,
          box.center.y + config.offsetYCm,
        );
      case TileOriginAlignment.topLeft:
      case TileOriginAlignment.custom:
        return Offset(
          box.left + config.offsetXCm,
          box.top + config.offsetYCm,
        );
      case TileOriginAlignment.topRight:
        return Offset(
          box.right + config.offsetXCm,
          box.top + config.offsetYCm,
        );
      case TileOriginAlignment.bottomLeft:
        return Offset(
          box.left + config.offsetXCm,
          box.bottom + config.offsetYCm,
        );
      case TileOriginAlignment.bottomRight:
        return Offset(
          box.right + config.offsetXCm,
          box.bottom + config.offsetYCm,
        );
    }
  }

  @override
  bool shouldRepaint(covariant TileStudioInteractivePainter oldDelegate) {
    return !identical(oldDelegate.report, report) ||
        oldDelegate.configEpoch != configEpoch ||
        oldDelegate.isDark != isDark ||
        oldDelegate.isWallMode != isWallMode ||
        oldDelegate.tileTextureImage != tileTextureImage ||
        oldDelegate.viewportScale != viewportScale ||
        oldDelegate.viewportPan != viewportPan ||
        oldDelegate.polygon.length != polygon.length ||
        oldDelegate.holes.length != holes.length ||
        oldDelegate.obstacles.length != obstacles.length;
  }
}
