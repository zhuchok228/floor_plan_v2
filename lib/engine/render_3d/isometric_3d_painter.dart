import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/document_store.dart';
import '../../app/selection_store.dart';
import '../../app/ui_chrome_store.dart';
import '../../app/viewport_store.dart';
import 'camera_3d.dart';
import 'mesh_3d.dart';
import 'scene_builder_3d.dart';

class Isometric3DPlanPainter extends CustomPainter {
  final DocumentStore docStore;
  final ViewportStore viewportStore;
  final SelectionStore selectionStore;
  final UiChromeStore uiStore;
  final Animation<double> wallRiseAnimation;
  final Scene3DCache sceneCache;
  final ui.Image? Function(String?) resolveImage;
  final Parsed3DMesh? Function(String?) resolveMesh;

  Isometric3DPlanPainter({
    required this.docStore,
    required this.viewportStore,
    required this.selectionStore,
    required this.uiStore,
    required this.wallRiseAnimation,
    required this.sceneCache,
    required this.resolveImage,
    required this.resolveMesh,
    required Listenable repaintListenable,
  }) : super(repaint: repaintListenable);

  @override
  void paint(Canvas canvas, Size size) {
    final doc = docStore.document;
    sceneCache.ensureUpdated(
      doc,
      docStore.revision,
      phaseFilter: uiStore.renovationPhaseFilter,
    );

    final bounds = Camera3D.computeSceneBounds(doc);
    final pivot = Offset(
      (bounds.minX + bounds.maxX) * 0.5,
      (bounds.minY + bounds.maxY) * 0.5,
    );
    final isWalk = viewportStore.cameraMode3D == CameraMode3D.walkthrough;
    final camera = Camera3D.fromViewport(
      size: size,
      yaw: isWalk ? viewportStore.walkthroughYaw : viewportStore.cameraYaw,
      pitch:
          isWalk ? viewportStore.walkthroughPitch : viewportStore.cameraPitch,
      zoom: viewportStore.cameraZoom3D,
      pan: viewportStore.cameraPan3D,
      pivot: pivot,
      mode: viewportStore.cameraMode3D,
      eyePosCm: isWalk ? viewportStore.walkthroughEyeCm : null,
      fovDeg: 60.0,
    );

    final isEvening = doc.sunTimeHours >= 18.5 || doc.sunTimeHours <= 7.5;
    if (isEvening || isWalk) {
      final skyColor =
          isEvening ? const Color(0xFF090D16) : const Color(0xFF1E293B);
      final groundColor =
          isEvening ? const Color(0xFF0F172A) : const Color(0xFF0F172A);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, size.height),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, size.height),
            [skyColor, groundColor],
          ),
      );
    }

    final selectedWall = selectionStore.resolvePrimaryWall(doc);
    final selectedWallSide = selectionStore.selectedWallSide;
    final selectedObject = selectionStore.resolvePrimaryObject(doc);
    final selectedOpening = selectionStore.resolvePrimaryOpening(doc);
    final selectedElectrical = selectionStore.resolvePrimaryElectrical(doc);
    final wallViewMode = uiStore.wallViewMode3D;
    final effectiveWallHeightM = doc.wallHeightMeters * wallRiseAnimation.value;
    final showZonesLayer = doc.layerSettings.showZonesLayer;

    // 1. Background 3D Floor Grid (Orbit mode only to avoid near-plane line artifacts)
    if (!isWalk) {
      final gridPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.08)
        ..strokeWidth = 1.0;
      final gxStart = ((bounds.minX - 300) ~/ 100) * 100.0;
      final gyStart = ((bounds.minY - 300) ~/ 100) * 100.0;
      for (double gx = gxStart; gx <= bounds.maxX + 300; gx += 100.0) {
        final p1 = camera.project(Vec3(gx, bounds.minY - 300, 0)).$1;
        final p2 = camera.project(Vec3(gx, bounds.maxY + 300, 0)).$1;
        canvas.drawLine(p1, p2, gridPaint);
      }
      for (double gy = gyStart; gy <= bounds.maxY + 300; gy += 100.0) {
        final p1 = camera.project(Vec3(bounds.minX - 300, gy, 0)).$1;
        final p2 = camera.project(Vec3(bounds.maxX + 300, gy, 0)).$1;
        canvas.drawLine(p1, p2, gridPaint);
      }
    }

    // 2. Room Zone Floors (with holes & cached tile reports — ZERO TileLayoutCalculator calls here!)
    for (final zone in doc.zones) {
      final poly = zone.effectiveFloorPolygon;
      if (poly.length < 3) continue;
      final projPoly = camera.projectClippedPolygon([
        for (final v in poly) Vec3(v.x, v.y, 0),
      ]);
      if (projPoly == null || projPoly.length < 3) continue;
      final path = Path()..fillType = PathFillType.evenOdd;
      for (int i = 0; i < projPoly.length; i++) {
        final pt = projPoly[i].$1;
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();

      for (final hole in zone.holes) {
        if (hole.length < 3) continue;
        final projHole = camera.projectClippedPolygon([
          for (final v in hole) Vec3(v.x, v.y, 0),
        ]);
        if (projHole == null || projHole.length < 3) continue;
        for (int i = 0; i < projHole.length; i++) {
          final pt = projHole[i].$1;
          if (i == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        path.close();
      }

      final floorPaint = Paint()..filterQuality = FilterQuality.medium;
      final zoneImg = resolveImage(zone.textureId);
      if (zoneImg != null) {
        final p0 = camera.project(Vec3(pivot.dx, pivot.dy, 0)).$1;
        final pX = camera.project(Vec3(pivot.dx + 250.0, pivot.dy, 0)).$1;
        final pY = camera.project(Vec3(pivot.dx, pivot.dy + 250.0, 0)).$1;
        final dU = (pX - p0) / zoneImg.width.toDouble();
        final dV = (pY - p0) / zoneImg.height.toDouble();
        final Float64List m = Float64List(16);
        m[0] = dU.dx;
        m[1] = dU.dy;
        m[4] = dV.dx;
        m[5] = dV.dy;
        m[10] = 1.0;
        m[12] = p0.dx;
        m[13] = p0.dy;
        m[15] = 1.0;
        floorPaint.shader = ui.ImageShader(
          zoneImg,
          ui.TileMode.repeated,
          ui.TileMode.repeated,
          m,
        );
      } else {
        floorPaint.color = Color(zone.colorArgb).withValues(alpha: 0.78);
      }
      canvas.drawPath(path, floorPaint);

      final cachedFloorReport = sceneCache.floorTileReports[zone.id];
      if (zone.tileConfig != null &&
          cachedFloorReport != null &&
          cachedFloorReport.pieces.isNotEmpty &&
          cachedFloorReport.pieces.length <= 2500) {
        canvas.save();
        canvas.clipPath(path);
        final jointStroke = Paint()
          ..color = Color(zone.tileConfig!.jointColorArgb).withValues(alpha: 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0;
        for (final piece in cachedFloorReport.pieces) {
          if (piece.polygon.length < 3) continue;
          final projJoint = camera.projectClippedPolygon([
            for (final v in piece.polygon) Vec3(v.x, v.y, 0),
          ]);
          if (projJoint == null || projJoint.length < 3) continue;
          final polyPath = Path();
          for (int pi = 0; pi < projJoint.length; pi++) {
            final pt = projJoint[pi].$1;
            if (pi == 0) {
              polyPath.moveTo(pt.dx, pt.dy);
            } else {
              polyPath.lineTo(pt.dx, pt.dy);
            }
          }
          polyPath.close();
          canvas.drawPath(polyPath, jointStroke);
        }
        canvas.restore();
      }

      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white30
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    // 3. Build & sort 3D scene items (walls, corners, openings, furniture, meshes, electrical)
    final scene = Scene3DBuilder.buildScene(
      doc: doc,
      camera: camera,
      cache: sceneCache,
      wallViewMode: wallViewMode,
      effectiveDocWallHeightM: effectiveWallHeightM,
      selectedWall: selectedWall,
      selectedWallSide: selectedWallSide,
      selectedObjectId: selectedObject?.id,
      selectedOpeningId: selectedOpening?.id,
      selectedElectricalId: selectedElectrical?.id,
      resolveImage: resolveImage,
      resolveMesh: resolveMesh,
      phaseFilter: uiStore.renovationPhaseFilter,
    );

    final meshPaint = Paint()..filterQuality = FilterQuality.medium;

    for (final item in scene.items) {
      if (item is MeshRenderItem3D) {
        canvas.drawVertices(
          item.mesh.vertices,
          ui.BlendMode.srcOver,
          meshPaint,
        );
        continue;
      }
      final face = (item as FaceRenderItem3D).face;
      if (face.screenPoints.length < 3) continue;
      final path = Path()
        ..moveTo(face.screenPoints[0].dx, face.screenPoints[0].dy);
      for (int si = 1; si < face.screenPoints.length; si++) {
        path.lineTo(face.screenPoints[si].dx, face.screenPoints[si].dy);
      }
      path.close();

      if (face.textureShader != null && !face.isSelectionHighlight) {
        canvas.drawPath(
          path,
          Paint()
            ..shader = face.textureShader
            ..filterQuality = FilterQuality.medium,
        );
      } else {
        canvas.drawPath(path, Paint()..color = face.color);
      }

      // Wall tile joints in 3D
      if (face.wallTileConfig != null &&
          !face.isSelectionHighlight &&
          face.screenPoints.length == 4 &&
          face.wallClearLengthM > 0.05 &&
          effectiveWallHeightM > 0.05) {
        final cfg = face.wallTileConfig!;
        final pBL = face.screenPoints[0];
        final pBR = face.screenPoints[1];
        final pTR = face.screenPoints[2];
        final pTL = face.screenPoints[3];
        final tileWM = cfg.tileWidthMm / 1000.0;
        final tileHM = cfg.tileHeightMm / 1000.0;
        final cols = math.min(60, (face.wallClearLengthM / tileWM).ceil());
        final rows = math.min(30, (effectiveWallHeightM / tileHM).ceil());
        final jointStroke = Paint()
          ..color = Color(cfg.jointColorArgb).withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0;

        for (int c = 1; c < cols; c++) {
          final u = (c * tileWM) / face.wallClearLengthM;
          if (u >= 1.0) break;
          canvas.drawLine(
            Offset.lerp(pBL, pBR, u)!,
            Offset.lerp(pTL, pTR, u)!,
            jointStroke,
          );
        }
        for (int r = 1; r < rows; r++) {
          final v = (r * tileHM) / effectiveWallHeightM;
          if (v >= 1.0) break;
          canvas.drawLine(
            Offset.lerp(pBL, pTL, v)!,
            Offset.lerp(pBR, pTR, v)!,
            jointStroke,
          );
        }
      }

      if (face.borderColor != null) {
        final isHighlightedSide = face.isSelectionHighlight ||
            (face.sourceWall != null &&
                face.sourceWall?.id == selectedWall?.id &&
                face.wallSideSign == selectedWallSide);
        canvas.drawPath(
          path,
          Paint()
            ..color = face.borderColor!
            ..style = PaintingStyle.stroke
            ..strokeWidth = isHighlightedSide ? 2.4 : 1.0,
        );
      }

      if (face.label != null && face.screenPoints.length >= 3) {
        final center = Offset(
          (face.screenPoints[0].dx + face.screenPoints[2].dx) * 0.5,
          (face.screenPoints[0].dy + face.screenPoints[2].dy) * 0.5,
        );
        final tp = sceneCache.textCache.getOrLayout(
          text: face.label!,
          fontSize: 10.5,
          colorArgb: 0xFF0F172A,
          fontWeight: FontWeight.bold,
        );
        final bg = Rect.fromCenter(
          center: center,
          width: tp.width + 8,
          height: tp.height + 4,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(bg, const Radius.circular(4)),
          Paint()..color = Colors.white.withValues(alpha: 0.85),
        );
        tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
      }
    }

    // 4. Cached Zone Labels
    if (showZonesLayer) {
      for (final zone in doc.zones) {
        final c2d = zone.visualCenter;
        final labelPt3D = Vec3(c2d.x, c2d.y, 12.0);
        if (isWalk &&
            camera.eyePosCm != null &&
            (labelPt3D - camera.eyePosCm!).dot(camera.forward) < 15.0) {
          continue;
        }
        final pt = camera.project(labelPt3D).$1;
        final tp = sceneCache.textCache.getOrLayout(
          text: '${zone.name}\n${zone.areaSqM.toStringAsFixed(2)} м²',
          fontSize: 11.5,
          colorArgb: 0xFFFFFFFF,
          fontWeight: FontWeight.bold,
          textAlign: TextAlign.center,
        );
        final bg = Rect.fromCenter(
          center: pt,
          width: tp.width + 12,
          height: tp.height + 6,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(bg, const Radius.circular(6)),
          Paint()..color = const Color(0xFF0F172A).withValues(alpha: 0.78),
        );
        tp.paint(canvas, Offset(pt.dx - tp.width / 2, pt.dy - tp.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(covariant Isometric3DPlanPainter oldDelegate) =>
      oldDelegate.docStore != docStore ||
      oldDelegate.viewportStore != viewportStore ||
      oldDelegate.selectionStore != selectionStore ||
      oldDelegate.uiStore != uiStore ||
      oldDelegate.wallRiseAnimation != wallRiseAnimation;
}
