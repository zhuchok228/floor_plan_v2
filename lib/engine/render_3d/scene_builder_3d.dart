import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/geometry/electrical_snap.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/topology_ops.dart';
import '../../core/geometry/vec2.dart';
import '../../core/geometry/wall_deductions.dart';
import '../../domain/models/constructive_element.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/project_document.dart';
import '../../domain/models/tile_layout_config.dart';
import '../../domain/models/wall.dart';
import '../../domain/models/wall_opening.dart';
import '../../features/electrical_pro/electrical_pro_calculator.dart';
import '../../features/tile_studio/tile_calculator.dart';
import '../../features/tile_studio/tile_models.dart';
import '../cad_2d/cad_2d_painter.dart' show CadTextPainterCache;
import 'camera_3d.dart';
import 'mesh_3d.dart';

class Face3D {
  final List<Offset> screenPoints;
  final double depth;
  final Color color;
  final Color? borderColor;
  final ui.Shader? textureShader;
  final String? label;
  final Wall? sourceWall;
  final int wallSideSign;
  final TileLayoutConfig? wallTileConfig;
  final double wallClearLengthM;
  final bool isSelectionHighlight;

  const Face3D({
    required this.screenPoints,
    required this.depth,
    required this.color,
    this.borderColor,
    this.textureShader,
    this.label,
    this.sourceWall,
    this.wallSideSign = 0,
    this.wallTileConfig,
    this.wallClearLengthM = 0.0,
    this.isSelectionHighlight = false,
  });
}

class MeshDrawItem3D {
  final ui.Vertices vertices;
  final double depth;

  const MeshDrawItem3D({
    required this.vertices,
    required this.depth,
  });
}

sealed class RenderItem3D {
  double get depth;
}

class FaceRenderItem3D implements RenderItem3D {
  final Face3D face;
  const FaceRenderItem3D(this.face);

  @override
  double get depth => face.depth;
}

class MeshRenderItem3D implements RenderItem3D {
  final MeshDrawItem3D mesh;
  const MeshRenderItem3D(this.mesh);

  @override
  double get depth => mesh.depth;
}

class WallSpanSegment {
  final double sDist;
  final double eDist;
  final double zBottom;
  final double zTop;

  const WallSpanSegment({
    required this.sDist,
    required this.eDist,
    required this.zBottom,
    required this.zTop,
  });
}

class Scene3DCache {
  int cachedRevision = -1;
  RenovationPhaseFilter cachedPhaseFilter = RenovationPhaseFilter.all;
  int tileCalculateCount = 0;

  Map<String, (double startDed, double endDed)> wallDeductionsById = {};
  Map<String, double> wallClearLengthMById = {};
  Map<String, TileLayoutConfig?> wallTileConfigById = {};
  Map<String, TileCalculationReport> floorTileReports = {};
  Map<String, ElectricalWallBindingResult?> electricalBindings = {};
  final CadTextPainterCache textCache = CadTextPainterCache(maxEntries: 256);

  void ensureUpdated(
    ProjectDocument doc,
    int revision, {
    RenovationPhaseFilter phaseFilter = RenovationPhaseFilter.all,
  }) {
    if (cachedRevision == revision && cachedPhaseFilter == phaseFilter) return;
    cachedRevision = revision;
    cachedPhaseFilter = phaseFilter;

    final visibleWalls = doc.walls
        .where((w) => isStatusVisibleInPhase(w.status, phaseFilter))
        .toList();
    final wallGeos = visibleWalls.map((w) => w.toGeo()).toList();
    wallDeductionsById = {};
    wallClearLengthMById = {};
    wallTileConfigById = {};
    for (int i = 0; i < visibleWalls.length; i++) {
      final w = visibleWalls[i];
      final wGeo = wallGeos[i];
      wallDeductionsById[w.id] =
          WallDeductions.calcWallDeductions(wGeo, wallGeos);
      final clearLen = WallDeductions.calcWallInternalLength(wGeo, wallGeos);
      wallClearLengthMById[w.id] =
          clearLen > 0.05 ? clearLen : w.lengthInMeters;

      TileLayoutConfig? tileCfg = w.tileConfig;
      if (tileCfg == null) {
        for (final z in doc.zones) {
          if (z.wallTileConfig != null &&
              (z.boundaryWallIds.contains(w.id) ||
                  z.polygon.any((pt) => (pt - w.start).length < 15.0))) {
            tileCfg = z.wallTileConfig;
            break;
          }
        }
      }
      wallTileConfigById[w.id] = tileCfg;
    }

    floorTileReports = {};
    for (final z in doc.zones) {
      if (z.tileConfig != null && z.effectiveFloorPolygon.length >= 3) {
        tileCalculateCount++;
        floorTileReports[z.id] = TileLayoutCalculator.calculate(
          z.effectiveFloorPolygon,
          z.tileConfig!,
          holes: z.holes,
          outerCornersCount: z.tileConfig!.extraOuterCornersCount,
        );
      }
    }

    electricalBindings = {};
    for (final item in doc.electricalItems) {
      if (item.type != ElectricalType.light) {
        electricalBindings[item.id] = ElectricalSnap.getElectricalWallBinding(
          item.toGeo(),
          wallGeos,
          1.0,
        );
      }
    }
  }

  void dispose() {
    textCache.dispose();
  }
}

class Scene3DResult {
  final List<RenderItem3D> items;
  final List<Face3D> faces;
  final List<MeshDrawItem3D> meshes;

  const Scene3DResult({
    required this.items,
    required this.faces,
    required this.meshes,
  });
}

abstract final class Scene3DBuilder {
  static double computeWallEffectiveHeightM(
    Wall wall,
    Camera3D camera,
    WallViewMode3D mode,
    double docWallHeightM,
  ) {
    if (camera.mode == CameraMode3D.walkthrough) {
      return docWallHeightM;
    }
    if (mode == WallViewMode3D.lowWalls) {
      return math.min(docWallHeightM, 0.28);
    }
    if (mode == WallViewMode3D.cutawaySims && camera.pitch < 1.40) {
      final mid = (wall.start + wall.end) * 0.5;
      final camRy = camera.rotatedXY(mid).y;
      if (camRy > 25.0) {
        return math.min(docWallHeightM, 0.25);
      }
    }
    return docWallHeightM;
  }

  /// Sweep-line decomposition of a wall along its axial span and vertical Z
  /// into non-overlapping solid wall segments around all openings.
  static List<WallSpanSegment> buildMergedWallSpans(
    Wall wall,
    List<WallOpening> wallOpenings,
    double wallHeightPx,
  ) {
    final wallLen = (wall.end - wall.start).length;
    if (wallLen < 1.0 || wallHeightPx <= 0.5) return const [];
    if (wallOpenings.isEmpty) {
      return [
        WallSpanSegment(
          sDist: 0.0,
          eDist: wallLen,
          zBottom: 0.0,
          zTop: wallHeightPx,
        ),
      ];
    }

    final rects = <({double s, double e, double z0, double z1})>[];
    final xBreaks = <double>{0.0, wallLen};

    for (final op in wallOpenings) {
      final t = op.tAlongWall ??
          SegmentOps.projectTOnSegment(op.position, wall.start, wall.end);
      final center = (t * wallLen).clamp(0.0, wallLen);
      final halfW = (op.widthMeters * 100.0) / 2.0;
      final sDist = (center - halfW).clamp(0.0, wallLen);
      final eDist = (center + halfW).clamp(0.0, wallLen);
      final z0 = (op.sillHeightMeters * 100.0).clamp(0.0, wallHeightPx);
      final z1 = ((op.sillHeightMeters + op.heightMeters) * 100.0)
          .clamp(z0, wallHeightPx);
      if (eDist > sDist + 1.0 && z1 > z0 + 1.0) {
        rects.add((s: sDist, e: eDist, z0: z0, z1: z1));
        xBreaks.add(sDist);
        xBreaks.add(eDist);
      }
    }

    if (rects.isEmpty) {
      return [
        WallSpanSegment(
          sDist: 0.0,
          eDist: wallLen,
          zBottom: 0.0,
          zTop: wallHeightPx,
        ),
      ];
    }

    final xs = xBreaks.toList()..sort();
    final spans = <WallSpanSegment>[];

    for (int i = 0; i < xs.length - 1; i++) {
      final x0 = xs[i];
      final x1 = xs[i + 1];
      if (x1 - x0 <= 1.0) continue;
      final midX = (x0 + x1) * 0.5;

      final yOpenings = <(double, double)>[];
      for (final r in rects) {
        if (r.s <= midX && r.e >= midX) {
          yOpenings.add((r.z0, r.z1));
        }
      }

      if (yOpenings.isEmpty) {
        spans.add(
          WallSpanSegment(
            sDist: x0,
            eDist: x1,
            zBottom: 0.0,
            zTop: wallHeightPx,
          ),
        );
        continue;
      }

      yOpenings.sort((a, b) => a.$1.compareTo(b.$1));
      final merged = <(double, double)>[];
      var cur0 = yOpenings.first.$1;
      var cur1 = yOpenings.first.$2;
      for (int k = 1; k < yOpenings.length; k++) {
        if (yOpenings[k].$1 <= cur1 + 0.5) {
          cur1 = math.max(cur1, yOpenings[k].$2);
        } else {
          merged.add((cur0, cur1));
          cur0 = yOpenings[k].$1;
          cur1 = yOpenings[k].$2;
        }
      }
      merged.add((cur0, cur1));

      double zCursor = 0.0;
      for (final hole in merged) {
        if (hole.$1 > zCursor + 1.0) {
          spans.add(
            WallSpanSegment(
              sDist: x0,
              eDist: x1,
              zBottom: zCursor,
              zTop: hole.$1,
            ),
          );
        }
        zCursor = math.max(zCursor, hole.$2);
      }
      if (wallHeightPx > zCursor + 1.0) {
        spans.add(
          WallSpanSegment(
            sDist: x0,
            eDist: x1,
            zBottom: zCursor,
            zTop: wallHeightPx,
          ),
        );
      }
    }

    return spans;
  }

  static ui.Shader createContinuousWallTextureShader({
    required ui.Image image,
    required Offset wallBottomStart,
    required Offset wallBottomEnd,
    required Offset wallTopStart,
    required double fullLengthMeters,
    required double fullHeightMeters,
  }) {
    const double tileSizeMeters = 1.6;
    final double uSpanPx =
        math.max(1.0, (fullLengthMeters / tileSizeMeters) * image.width);
    final double vSpanPx =
        math.max(1.0, (fullHeightMeters / tileSizeMeters) * image.height);

    final Offset dU = (wallBottomEnd - wallBottomStart) / uSpanPx;
    final Offset dV = (wallBottomStart - wallTopStart) / vSpanPx;

    final Float64List m = Float64List(16);
    m[0] = dU.dx;
    m[1] = dU.dy;
    m[4] = dV.dx;
    m[5] = dV.dy;
    m[10] = 1.0;
    m[12] = wallTopStart.dx;
    m[13] = wallTopStart.dy;
    m[15] = 1.0;

    return ui.ImageShader(
      image,
      ui.TileMode.repeated,
      ui.TileMode.repeated,
      m,
    );
  }

  static ui.Shader? createPlanarQuadShader({
    required ui.Image? image,
    required Offset originScreen,
    required Offset uAxisScreen,
    required Offset vAxisScreen,
  }) {
    if (image == null) return null;
    final Offset dU = (uAxisScreen - originScreen) / image.width.toDouble();
    final Offset dV = (vAxisScreen - originScreen) / image.height.toDouble();

    final Float64List m = Float64List(16);
    m[0] = dU.dx;
    m[1] = dU.dy;
    m[4] = dV.dx;
    m[5] = dV.dy;
    m[10] = 1.0;
    m[12] = originScreen.dx;
    m[13] = originScreen.dy;
    m[15] = 1.0;

    return ui.ImageShader(
      image,
      ui.TileMode.repeated,
      ui.TileMode.repeated,
      m,
    );
  }

  static Scene3DResult buildScene({
    required ProjectDocument doc,
    required Camera3D camera,
    required Scene3DCache cache,
    required WallViewMode3D wallViewMode,
    required double effectiveDocWallHeightM,
    required Wall? selectedWall,
    required int? selectedWallSide,
    required String? selectedObjectId,
    required String? selectedOpeningId,
    required String? selectedElectricalId,
    required ui.Image? Function(String?) resolveImage,
    required Parsed3DMesh? Function(String?) resolveMesh,
    RenovationPhaseFilter? phaseFilter,
    double? northAngleDeg,
    double? sunTimeHours,
    Set<String>? activeLightGroupIds,
    bool? lightGroupFilterActive,
  }) {
    final faces = <Face3D>[];
    final meshes = <MeshDrawItem3D>[];
    final renderItems = <RenderItem3D>[];

    final double effNorthDeg = northAngleDeg ?? doc.northAngleDeg;
    final double effSunHour = (sunTimeHours ?? doc.sunTimeHours).clamp(7.0, 22.0);
    final bool isEvening = effSunHour >= 18.5 || effSunHour <= 7.5;
    final bool effLightFilter =
        lightGroupFilterActive ?? doc.lightGroupFilterActive;
    final Set<String> effActiveLights =
        activeLightGroupIds ?? doc.activeLightGroupIds;

    // Sun direction vector in world space (Z-up)
    final double dayNorm = ((effSunHour - 6.0) / 14.0).clamp(0.0, 1.0);
    final double sunElevRad =
        (math.sin(dayNorm * math.pi) * 62.0).clamp(6.0, 70.0) * math.pi / 180.0;
    final double sunAzimRad =
        ((dayNorm - 0.5) * math.pi + effNorthDeg * math.pi / 180.0);
    final Vec3 sunDir = Vec3(
      math.cos(sunElevRad) * math.sin(sunAzimRad),
      -math.cos(sunElevRad) * math.cos(sunAzimRad),
      math.sin(sunElevRad),
    ).normalized;

    Color shadeFaceColor(Color c, Vec3 normal) {
      final dot = normal.normalized.dot(sunDir).clamp(-1.0, 1.0);
      if (isEvening) {
        final factor = 0.65 + 0.15 * dot;
        return Color.lerp(
              c,
              const Color(0xFF0F172A),
              (1.0 - factor).clamp(0.15, 0.55),
            ) ??
            c;
      }
      final hsl = HSLColor.fromColor(c);
      final deltaL = dot * 0.08;
      return hsl
          .withLightness((hsl.lightness + deltaL).clamp(0.08, 0.96))
          .toColor();
    }

    final activePhase = phaseFilter ?? doc.renovationPhaseFilter;
    final walls = doc.walls
        .where((w) => isStatusVisibleInPhase(w.status, activePhase))
        .toList();
    final zones = doc.zones;
    final openings = <WallOpening>[];
    final openingsByWallId = <String, List<WallOpening>>{};
    for (final o in doc.openings) {
      if (!isStatusVisibleInPhase(o.status, activePhase)) continue;
      final hw = doc.resolveOpeningHostWall(o);
      if (hw != null && !isStatusVisibleInPhase(hw.status, activePhase)) {
        continue;
      }
      openings.add(o);
      if (hw != null) {
        openingsByWallId.putIfAbsent(hw.id, () => <WallOpening>[]).add(o);
      }
    }
    final objects = doc.objects;

    final wallHeightsM = <String, double>{
      for (final w in walls)
        w.id: computeWallEffectiveHeightM(
          w,
          camera,
          wallViewMode,
          effectiveDocWallHeightM,
        ),
    };

    void pushFace(Face3D f) {
      faces.add(f);
      renderItems.add(FaceRenderItem3D(f));
    }

    void addPrismBox(
      Offset p1,
      Offset p2,
      double thickness,
      double zBottom,
      double zTop,
      Color baseColor, {
      String? topLabel,
      Color? stroke,
      ui.Image? topImage,
      bool cullBackFaces = true,
    }) {
      if (zTop <= zBottom + 0.5) return;
      final vec = p2 - p1;
      final len = vec.distance;
      if (len < 1.0) return;
      final dir = vec / len;
      final normal = Offset(-dir.dy, dir.dx) * (thickness / 2.0);
      final nSideA = Vec3(-dir.dy, dir.dx, 0.0);
      final nSideB = Vec3(dir.dy, -dir.dx, 0.0);
      final nEnd2 = Vec3(dir.dx, dir.dy, 0.0);
      final nEnd1 = Vec3(-dir.dx, -dir.dy, 0.0);
      const nTop = Vec3(0.0, 0.0, 1.0);

      final c1 = p1 + normal;
      final c2 = p2 + normal;
      final c3 = p2 - normal;
      final c4 = p1 - normal;

      final b1 = Vec3(c1.dx, c1.dy, zBottom);
      final b2 = Vec3(c2.dx, c2.dy, zBottom);
      final b3 = Vec3(c3.dx, c3.dy, zBottom);
      final b4 = Vec3(c4.dx, c4.dy, zBottom);

      final t1 = Vec3(c1.dx, c1.dy, zTop);
      final t2 = Vec3(c2.dx, c2.dy, zTop);
      final t3 = Vec3(c3.dx, c3.dy, zTop);
      final t4 = Vec3(c4.dx, c4.dy, zTop);

      final hsl = HSLColor.fromColor(baseColor);
      final sideLight =
          hsl.withLightness((hsl.lightness * 0.92).clamp(0.1, 0.95)).toColor();
      final sideDark =
          hsl.withLightness((hsl.lightness * 0.74).clamp(0.08, 0.90)).toColor();
      final topCap =
          hsl.withLightness((hsl.lightness * 1.08).clamp(0.15, 0.98)).toColor();
      final border = stroke ?? Colors.black.withValues(alpha: 0.30);

      void pushQuad(
        Vec3 v1,
        Vec3 v2,
        Vec3 v3,
        Vec3 v4,
        Vec3 outwardNormal,
        Color col, {
        String? lbl,
        ui.Shader? shader,
      }) {
        final center = (v1 + v2 + v3 + v4) * 0.25;
        if (cullBackFaces &&
            !camera.isOutwardNormalFrontFacing(
              outwardNormal,
              faceCenter: center,
            )) {
          return;
        }
        final pts = camera.projectClippedPolygon([v1, v2, v3, v4]);
        if (pts == null || pts.length < 3) return;
        final avgDepth =
            pts.fold<double>(0.0, (s, p) => s + p.$2) / pts.length;
        pushFace(
          Face3D(
            screenPoints: [for (final p in pts) p.$1],
            depth: avgDepth,
            color: shadeFaceColor(col, outwardNormal),
            borderColor: border,
            textureShader: shader,
            label: lbl,
          ),
        );
      }

      pushQuad(b1, b2, t2, t1, nSideA, sideLight);
      pushQuad(b2, b3, t3, t2, nEnd2, sideDark);
      pushQuad(b3, b4, t4, t3, nSideB, sideLight);
      pushQuad(b4, b1, t1, t4, nEnd1, sideDark);

      ui.Shader? topShader;
      if (topImage != null) {
        final prT1 = camera.project(t1).$1;
        final prT2 = camera.project(t2).$1;
        final prT4 = camera.project(t4).$1;
        topShader = createPlanarQuadShader(
          image: topImage,
          originScreen: prT1,
          uAxisScreen: prT2,
          vAxisScreen: prT4,
        );
      }
      pushQuad(t1, t2, t3, t4, nTop, topCap, lbl: topLabel, shader: topShader);
    }

    // 1. Walls & Merged Openings
    for (final wall in walls) {
      final isArc = wall.bulgeFactor.abs() >= 1e-4;
      if (isArc) {
        final arcPts = TopologyOps.tessellateArcPoints(
          wall.start,
          wall.end,
          wall.bulgeFactor,
          minSegments: 8,
          maxSegments: 16,
        );
        final double halfA = wall.thicknessCm / 2.0 + wall.layersThicknessSideACm;
        final double halfB = wall.thicknessCm / 2.0 + wall.layersThicknessSideBCm;
        final double effH = wallHeightsM[wall.id] ?? effectiveDocWallHeightM;
        final double hPx = effH * 100.0;
        final Color baseFillA = switch (wall.status) {
          RenovationStatus.existing => const Color(0xFFE2E8F0),
          RenovationStatus.demolish => const Color(0xFFFECACA),
          RenovationStatus.newBuild => const Color(0xFFDCFCE7),
        };
        final Color baseFillB = switch (wall.status) {
          RenovationStatus.existing => const Color(0xFFCBD5E1),
          RenovationStatus.demolish => const Color(0xFFFCA5A5),
          RenovationStatus.newBuild => const Color(0xFFBBF7D0),
        };
        for (int k = 0; k < arcPts.length - 1; k++) {
          final p1 = Offset(arcPts[k].x, arcPts[k].y);
          final p2 = Offset(arcPts[k + 1].x, arcPts[k + 1].y);
          final segVec = p2 - p1;
          final segLen = segVec.distance;
          if (segLen < 1.0) continue;
          final dir = segVec / segLen;
          final unitNorm = Offset(-dir.dy, dir.dx);
          final nSideA = Vec3(unitNorm.dx, unitNorm.dy, 0.0);
          final nSideB = Vec3(-unitNorm.dx, -unitNorm.dy, 0.0);
          final c1 = p1 + unitNorm * halfA;
          final c2 = p2 + unitNorm * halfA;
          final c3 = p2 - unitNorm * halfB;
          final c4 = p1 - unitNorm * halfB;
          final b1 = Vec3(c1.dx, c1.dy, 0.0);
          final b2 = Vec3(c2.dx, c2.dy, 0.0);
          final b3 = Vec3(c3.dx, c3.dy, 0.0);
          final b4 = Vec3(c4.dx, c4.dy, 0.0);
          final t1 = Vec3(c1.dx, c1.dy, hPx);
          final t2 = Vec3(c2.dx, c2.dy, hPx);
          final t3 = Vec3(c3.dx, c3.dy, hPx);
          final t4 = Vec3(c4.dx, c4.dy, hPx);
          if (camera.isOutwardNormalFrontFacing(
            nSideA,
            faceCenter: (b1 + b2 + t2 + t1) * 0.25,
          )) {
            final pts = camera.projectClippedPolygon([b1, b2, t2, t1]);
            if (pts != null && pts.length >= 3) {
              final avgD =
                  pts.fold<double>(0.0, (s, p) => s + p.$2) / pts.length;
              pushFace(
                Face3D(
                  screenPoints: [for (final p in pts) p.$1],
                  depth: avgD,
                  color: baseFillA,
                  borderColor: Colors.black26,
                  sourceWall: wall,
                  wallSideSign: 1,
                ),
              );
            }
          }
          if (camera.isOutwardNormalFrontFacing(
            nSideB,
            faceCenter: (b3 + b4 + t4 + t3) * 0.25,
          )) {
            final pts = camera.projectClippedPolygon([b3, b4, t4, t3]);
            if (pts != null && pts.length >= 3) {
              final avgD =
                  pts.fold<double>(0.0, (s, p) => s + p.$2) / pts.length;
              pushFace(
                Face3D(
                  screenPoints: [for (final p in pts) p.$1],
                  depth: avgD,
                  color: baseFillB,
                  borderColor: Colors.black26,
                  sourceWall: wall,
                  wallSideSign: -1,
                ),
              );
            }
          }
          if (camera.isOutwardNormalFrontFacing(
            const Vec3(0, 0, 1),
            faceCenter: (t1 + t2 + t3 + t4) * 0.25,
          )) {
            final pts = camera.projectClippedPolygon([t1, t2, t3, t4]);
            if (pts != null && pts.length >= 3) {
              final avgD =
                  pts.fold<double>(0.0, (s, p) => s + p.$2) / pts.length;
              pushFace(
                Face3D(
                  screenPoints: [for (final p in pts) p.$1],
                  depth: avgD,
                  color: const Color(0xFFF8FAFC),
                  borderColor: Colors.black26,
                ),
              );
            }
          }
        }
        continue;
      }
      final wStart = Offset(wall.start.x, wall.start.y);
      final wEnd = Offset(wall.end.x, wall.end.y);
      final wallVec = wEnd - wStart;
      final wallLen = wallVec.distance;
      if (wallLen < 2.0) continue;
      final dir = wallVec / wallLen;
      final unitNorm = Offset(-dir.dy, dir.dx);
      final nSideA = Vec3(unitNorm.dx, unitNorm.dy, 0.0);
      final nSideB = Vec3(-unitNorm.dx, -unitNorm.dy, 0.0);
      final nStart = Vec3(-dir.dx, -dir.dy, 0.0);
      final nEnd = Vec3(dir.dx, dir.dy, 0.0);
      const nTop = Vec3(0.0, 0.0, 1.0);

      // Unified thickness including finishing layers on each side
      final double halfA = wall.thicknessCm / 2.0 + wall.layersThicknessSideACm;
      final double halfB = wall.thicknessCm / 2.0 + wall.layersThicknessSideBCm;

      final double effH = wallHeightsM[wall.id] ?? effectiveDocWallHeightM;
      final double hPx = effH * 100.0;

      // Full-wall continuous UV anchors for side A and side B
      final ui.Image? imgSideA = resolveImage(wall.textureSideA);
      final ui.Image? imgSideB = resolveImage(wall.textureSideB);
      final double fullWallLenM = wallLen / 100.0;
      final double fullWallHeightM = math.max(0.05, effH);

      final ui.Shader? fullShaderA = imgSideA != null
          ? createContinuousWallTextureShader(
              image: imgSideA,
              wallBottomStart: camera
                  .project(Vec3(wStart.dx + unitNorm.dx * halfA, wStart.dy + unitNorm.dy * halfA, 0.0))
                  .$1,
              wallBottomEnd: camera
                  .project(Vec3(wEnd.dx + unitNorm.dx * halfA, wEnd.dy + unitNorm.dy * halfA, 0.0))
                  .$1,
              wallTopStart: camera
                  .project(Vec3(wStart.dx + unitNorm.dx * halfA, wStart.dy + unitNorm.dy * halfA, hPx))
                  .$1,
              fullLengthMeters: fullWallLenM,
              fullHeightMeters: fullWallHeightM,
            )
          : null;

      final ui.Shader? fullShaderB = imgSideB != null
          ? createContinuousWallTextureShader(
              image: imgSideB,
              wallBottomStart: camera
                  .project(Vec3(wEnd.dx - unitNorm.dx * halfB, wEnd.dy - unitNorm.dy * halfB, 0.0))
                  .$1,
              wallBottomEnd: camera
                  .project(Vec3(wStart.dx - unitNorm.dx * halfB, wStart.dy - unitNorm.dy * halfB, 0.0))
                  .$1,
              wallTopStart: camera
                  .project(Vec3(wEnd.dx - unitNorm.dx * halfB, wEnd.dy - unitNorm.dy * halfB, hPx))
                  .$1,
              fullLengthMeters: fullWallLenM,
              fullHeightMeters: fullWallHeightM,
            )
          : null;

      final bool isSelA = (wall.id == selectedWall?.id &&
          (selectedWallSide == null || selectedWallSide >= 0));
      final bool isSelB = (wall.id == selectedWall?.id &&
          (selectedWallSide != null && selectedWallSide < 0));

      final (startDed, endDed) =
          cache.wallDeductionsById[wall.id] ?? (0.0, 0.0);
      final double sClear = startDed;
      final double eClear = math.max(sClear, wallLen - endDed);
      final wallTileCfg = cache.wallTileConfigById[wall.id];
      final wallClearM = cache.wallClearLengthMById[wall.id] ?? wall.lengthInMeters;

      final Color baseFillA = switch (wall.status) {
        RenovationStatus.existing => const Color(0xFFE2E8F0),
        RenovationStatus.demolish => const Color(0xFFFECACA),
        RenovationStatus.newBuild => const Color(0xFFDCFCE7),
      };
      final Color baseFillB = switch (wall.status) {
        RenovationStatus.existing => const Color(0xFFCBD5E1),
        RenovationStatus.demolish => const Color(0xFFFCA5A5),
        RenovationStatus.newBuild => const Color(0xFFBBF7D0),
      };

      final bool connectsAtP2 = walls.any(
        (w) =>
            !identical(w, wall) &&
            ((Offset(w.start.x, w.start.y) - wEnd).distance < 12.0 ||
                (Offset(w.end.x, w.end.y) - wEnd).distance < 12.0),
      );
      final bool connectsAtP1 = walls.any(
        (w) =>
            !identical(w, wall) &&
            ((Offset(w.start.x, w.start.y) - wStart).distance < 12.0 ||
                (Offset(w.end.x, w.end.y) - wStart).distance < 12.0),
      );

      // Find openings belonging to this wall (canonical resolveOpeningHostWall)
      final wallOpenings = openingsByWallId[wall.id] ?? const <WallOpening>[];

      final spans = buildMergedWallSpans(wall, wallOpenings, hPx);
      for (final seg in spans) {
        if (seg.zTop <= seg.zBottom + 0.5) continue;
        final p1 = wStart + dir * seg.sDist;
        final p2 = wStart + dir * seg.eDist;

        final c1 = p1 + unitNorm * halfA;
        final c2 = p2 + unitNorm * halfA;
        final c3 = p2 - unitNorm * halfB;
        final c4 = p1 - unitNorm * halfB;

        final b1 = Vec3(c1.dx, c1.dy, seg.zBottom);
        final b2 = Vec3(c2.dx, c2.dy, seg.zBottom);
        final b3 = Vec3(c3.dx, c3.dy, seg.zBottom);
        final b4 = Vec3(c4.dx, c4.dy, seg.zBottom);

        final t1 = Vec3(c1.dx, c1.dy, seg.zTop);
        final t2 = Vec3(c2.dx, c2.dy, seg.zTop);
        final t3 = Vec3(c3.dx, c3.dy, seg.zTop);
        final t4 = Vec3(c4.dx, c4.dy, seg.zTop);

        final double sHigh = math.max(seg.sDist, sClear);
        final double eHigh = math.min(seg.eDist, eClear);
        final bool hasClearHighlight = eHigh > sHigh + 0.5;

        // Side A (always keeps sourceWall: wall so re-tapping works!)
        final wallFaceCenterA = (b1 + b2 + t2 + t1) * 0.25;
        if (camera.isOutwardNormalFrontFacing(
          nSideA,
          faceCenter: wallFaceCenterA,
        )) {
          final ptsA = camera.projectClippedPolygon([b1, b2, t2, t1]);
          if (ptsA != null && ptsA.length >= 3) {
            final avgDepth =
                ptsA.fold<double>(0.0, (s, p) => s + p.$2) / ptsA.length;

            pushFace(
              Face3D(
                screenPoints: [for (final p in ptsA) p.$1],
                depth: avgDepth,
                color: shadeFaceColor(baseFillA, nSideA),
                borderColor: Colors.black26,
                textureShader: fullShaderA,
                sourceWall: wall,
                wallSideSign: 1,
                wallTileConfig: wallTileCfg,
                wallClearLengthM: wallClearM,
              ),
            );

            if (isSelA && hasClearHighlight) {
              final pA = wStart + dir * sHigh;
              final pB = wStart + dir * eHigh;
              final cA1 = pA + unitNorm * halfA;
              final cA2 = pB + unitNorm * halfA;
              final hPts = camera.projectClippedPolygon([
                Vec3(cA1.dx, cA1.dy, seg.zBottom),
                Vec3(cA2.dx, cA2.dy, seg.zBottom),
                Vec3(cA2.dx, cA2.dy, seg.zTop),
                Vec3(cA1.dx, cA1.dy, seg.zTop),
              ]);
              if (hPts != null && hPts.length >= 3) {
                final highDepth = avgDepth + 0.05;
                pushFace(
                  Face3D(
                    screenPoints: [for (final p in hPts) p.$1],
                    depth: highDepth,
                    color: const Color(0xFFFDE047).withValues(alpha: 0.72),
                    borderColor: const Color(0xFFD97706),
                    sourceWall: wall,
                    wallSideSign: 1,
                    isSelectionHighlight: true,
                  ),
                );
              }
            }
          }
        }

        // Side B
        final wallFaceCenterB = (b3 + b4 + t4 + t3) * 0.25;
        if (camera.isOutwardNormalFrontFacing(
          nSideB,
          faceCenter: wallFaceCenterB,
        )) {
          final ptsB = camera.projectClippedPolygon([b3, b4, t4, t3]);
          if (ptsB != null && ptsB.length >= 3) {
            final avgDepth =
                ptsB.fold<double>(0.0, (s, p) => s + p.$2) / ptsB.length;

            pushFace(
              Face3D(
                screenPoints: [for (final p in ptsB) p.$1],
                depth: avgDepth,
                color: shadeFaceColor(baseFillB, nSideB),
                borderColor: Colors.black26,
                textureShader: fullShaderB,
                sourceWall: wall,
                wallSideSign: -1,
                wallTileConfig: wallTileCfg,
                wallClearLengthM: wallClearM,
              ),
            );

            if (isSelB && hasClearHighlight) {
              final pA = wStart + dir * sHigh;
              final pB = wStart + dir * eHigh;
              final cB1 = pB - unitNorm * halfB;
              final cB2 = pA - unitNorm * halfB;
              final hPts = camera.projectClippedPolygon([
                Vec3(cB1.dx, cB1.dy, seg.zBottom),
                Vec3(cB2.dx, cB2.dy, seg.zBottom),
                Vec3(cB2.dx, cB2.dy, seg.zTop),
                Vec3(cB1.dx, cB1.dy, seg.zTop),
              ]);
              if (hPts != null && hPts.length >= 3) {
                final highDepth = avgDepth + 0.05;
                pushFace(
                  Face3D(
                    screenPoints: [for (final p in hPts) p.$1],
                    depth: highDepth,
                    color: const Color(0xFFFDE047).withValues(alpha: 0.72),
                    borderColor: const Color(0xFFD97706),
                    sourceWall: wall,
                    wallSideSign: -1,
                    isSelectionHighlight: true,
                  ),
                );
              }
            }
          }
        }

        void pushCap(
          Vec3 v1,
          Vec3 v2,
          Vec3 v3,
          Vec3 v4,
          Vec3 outwardNormal,
          Color col,
        ) {
          if (!camera.isOutwardNormalFrontFacing(
            outwardNormal,
            faceCenter: (v1 + v2 + v3 + v4) * 0.25,
          )) {
            return;
          }
          final pts = camera.projectClippedPolygon([v1, v2, v3, v4]);
          if (pts == null || pts.length < 3) return;
          final avgD = pts.fold<double>(0.0, (s, p) => s + p.$2) / pts.length;
          pushFace(
            Face3D(
              screenPoints: [for (final p in pts) p.$1],
              depth: avgD,
              color: col,
              borderColor: Colors.black26,
            ),
          );
        }

        final isAtWallEnd = (seg.eDist - wallLen).abs() < 1.5;
        final isAtWallStart = seg.sDist < 1.5;
        if (!isAtWallEnd || !connectsAtP2) {
          pushCap(b2, b3, t3, t2, nEnd, const Color(0xFFCBD5E1));
        }
        if (!isAtWallStart || !connectsAtP1) {
          pushCap(b4, b1, t1, t4, nStart, const Color(0xFFCBD5E1));
        }
        pushCap(t1, t2, t3, t4, nTop, const Color(0xFFF8FAFC));
      }

      // 1b. Openings geometry (doors & windows)
      for (final op in wallOpenings) {
        final t = op.tAlongWall ??
            SegmentOps.projectTOnSegment(op.position, wall.start, wall.end);
        final center = (t * wallLen).clamp(0.0, wallLen);
        final halfW = (op.widthMeters * 100.0) / 2.0;
        final sDist = (center - halfW).clamp(0.0, wallLen);
        final eDist = (center + halfW).clamp(0.0, wallLen);
        if (eDist <= sDist + 1.0) continue;

        final sillPx = (op.sillHeightMeters * 100.0).clamp(0.0, hPx);
        final openingTopPx =
            ((op.sillHeightMeters + op.heightMeters) * 100.0).clamp(sillPx, hPx);
        if (openingTopPx <= sillPx + 2.0) continue;

        final opStartPt = wStart + dir * sDist;
        final opEndPt = wStart + dir * eDist;
        final isSelOp = op.id == selectedOpeningId;

        if (op.type == OpeningType.door) {
          final doorCol = isSelOp
              ? const Color(0xFFFBBF24)
              : const Color(0xFFB45309);
          final opImg = resolveImage(op.textureId);
          // Jamb posts
          addPrismBox(
            opStartPt,
            opStartPt + dir * 4.0,
            halfA + halfB,
            sillPx,
            openingTopPx,
            doorCol,
          );
          addPrismBox(
            opEndPt - dir * 4.0,
            opEndPt,
            halfA + halfB,
            sillPx,
            openingTopPx,
            doorCol,
          );
          // Slightly ajar 3D door leaf
          final dirX = op.flipHorizontal ? -1.0 : 1.0;
          final dirY = op.flipVertical ? -1.0 : 1.0;
          final hinge = dirX > 0 ? opStartPt : opEndPt;
          final leafDir = Offset(
            dir.dx * dirX * 0.88 - unitNorm.dx * dirY * 0.47,
            dir.dy * dirX * 0.88 - unitNorm.dy * dirY * 0.47,
          );
          final leafEnd = hinge + leafDir * (eDist - sDist - 4.0);
          addPrismBox(
            hinge,
            leafEnd,
            4.0,
            sillPx,
            openingTopPx,
            doorCol.withValues(alpha: 0.92),
            topImage: opImg,
          );
        } else {
          final double wallThick = wall.totalEffectiveThicknessCm;
          final double halfThick = wallThick / 2.0;
          final midProbe =
              (opStartPt + opEndPt) / 2.0 + unitNorm * (halfThick + 20.0);
          bool sideAIsInterior = false;
          for (final z in zones) {
            if (z.containsPoint(Vec2(midProbe.dx, midProbe.dy))) {
              sideAIsInterior = true;
              break;
            }
          }
          final Offset intNorm = sideAIsInterior ? unitNorm : -unitNorm;
          final Offset extNorm = -intNorm;

          final double frameOffset = (halfThick - 6.0).clamp(2.0, halfThick);
          final Offset frameShift = extNorm * frameOffset;
          final p1Frame = opStartPt + frameShift;
          final p2Frame = opEndPt + frameShift;

          addPrismBox(
            p1Frame,
            p2Frame,
            6.5,
            sillPx,
            openingTopPx,
            isSelOp ? const Color(0xFFFDE047) : const Color(0xFFF8FAFC),
            stroke: isSelOp
                ? const Color(0xFFD97706)
                : const Color(0xFFCBD5E1),
          );

          final bool isTwoSashes = op.widthMeters >= 0.95 ||
              op.subtypeName.toLowerCase().contains('двух');
          if (isTwoSashes) {
            final midFrame = (p1Frame + p2Frame) / 2.0;
            addPrismBox(
              midFrame - dir * 2.8,
              midFrame + dir * 2.8,
              6.8,
              sillPx,
              openingTopPx,
              const Color(0xFFF1F5F9),
              stroke: const Color(0xFF94A3B8),
            );
          }

          // Translucent glass pane (exempt from culling)
          addPrismBox(
            p1Frame,
            p2Frame,
            2.5,
            sillPx + 3.0,
            openingTopPx - 3.0,
            const Color(0xFF38BDF8).withValues(alpha: 0.42),
            stroke: const Color(0xFF0284C7),
            cullBackFaces: false,
          );

          final double sillDepth = halfThick + frameOffset + 4.0;
          final Offset sillShift =
              intNorm * ((halfThick + 4.0 - frameOffset) / 2.0);
          addPrismBox(
            opStartPt + sillShift - dir * 4.5,
            opEndPt + sillShift + dir * 4.5,
            sillDepth,
            sillPx,
            sillPx + 3.2,
            const Color(0xFFF8FAFC),
            stroke: const Color(0xFFE2E8F0),
          );

          final double extSillDepth =
              (halfThick - frameOffset + 3.0).clamp(5.0, 30.0);
          final Offset extSillShift =
              extNorm * (halfThick + 1.0 - extSillDepth / 2.0);
          addPrismBox(
            opStartPt + extSillShift,
            opEndPt + extSillShift,
            extSillDepth,
            sillPx - 1.2,
            sillPx,
            const Color(0xFFE2E8F0),
            stroke: const Color(0xFFCBD5E1),
          );
        }
      }
    }

    // 2. Monolithic Corner Junction Patches with consistent cutawaySims heights
    if (walls.length >= 2) {
      final List<Offset> nodes = [];
      for (final w in walls) {
        for (final pt in [
          Offset(w.start.x, w.start.y),
          Offset(w.end.x, w.end.y),
        ]) {
          if (!nodes.any((n) => (n - pt).distance < 2.5)) {
            nodes.add(pt);
          }
        }
      }

      for (final node in nodes) {
        final List<(Wall, Offset)> connected = [];
        for (final w in walls) {
          final wS = Offset(w.start.x, w.start.y);
          final wE = Offset(w.end.x, w.end.y);
          if ((wS - node).distance < 4.0) {
            final len = (wE - wS).distance;
            if (len > 1.0) connected.add((w, (wE - wS) / len));
          } else if ((wE - node).distance < 4.0) {
            final len = (wS - wE).distance;
            if (len > 1.0) connected.add((w, (wS - wE) / len));
          }
        }
        if (connected.length < 2) continue;

        connected.sort(
          (a, b) => math.atan2(a.$2.dy, a.$2.dx).compareTo(
                math.atan2(b.$2.dy, b.$2.dx),
              ),
        );

        final int k = connected.length;
        for (int i = 0; i < k; i++) {
          final w1 = connected[i].$1;
          final dir1 = connected[i].$2;
          final w2 = connected[(i + 1) % k].$1;
          final dir2 = connected[(i + 1) % k].$2;

          final double det = dir1.dx * dir2.dy - dir1.dy * dir2.dx;
          if (det.abs() < 0.05) continue;

          final t1 = w1.totalEffectiveThicknessCm;
          final t2 = w2.totalEffectiveThicknessCm;
          final n1 = Offset(-dir1.dy, dir1.dx);
          final n2 = Offset(dir2.dy, -dir2.dx);

          final e1 = node + n1 * (t1 / 2.0);
          final e2 = node + n2 * (t2 / 2.0);
          final diff = e2 - e1;
          final t = (diff.dx * dir2.dy - diff.dy * dir2.dx) / det;
          Offset miterPt = e1 + dir1 * t;

          final maxCornerDist = math.max(t1, t2) * 2.2;
          if ((miterPt - node).distance > maxCornerDist || t < -maxCornerDist) {
            miterPt = (e1 + e2) / 2.0;
          }

          // Consistent corner height derived directly from connected walls!
          final h1 = wallHeightsM[w1.id] ?? effectiveDocWallHeightM;
          final h2 = wallHeightsM[w2.id] ?? effectiveDocWallHeightM;
          final double effH = math.min(h1, h2);
          final double hPx = effH * 100.0;
          if (hPx <= 0.5) continue;

          final dEdge1 = miterPt - e1;
          final nEdge1 = dEdge1.distance > 0.5
              ? Vec3(dEdge1.dy / dEdge1.distance, -dEdge1.dx / dEdge1.distance, 0.0)
              : Vec3(n1.dx, n1.dy, 0.0);
          final e1b = Vec3(e1.dx, e1.dy, 0.0);
          final mb = Vec3(miterPt.dx, miterPt.dy, 0.0);
          final mt = Vec3(miterPt.dx, miterPt.dy, hPx);
          final e1t = Vec3(e1.dx, e1.dy, hPx);
          if (camera.isOutwardNormalFrontFacing(
            nEdge1,
            faceCenter: (e1b + mb + mt + e1t) * 0.25,
          )) {
            final pts = camera.projectClippedPolygon([e1b, mb, mt, e1t]);
            if (pts != null && pts.length >= 3) {
              pushFace(
                Face3D(
                  screenPoints: [for (final p in pts) p.$1],
                  depth: pts.fold<double>(0.0, (s, p) => s + p.$2) / pts.length,
                  color: const Color(0xFFE2E8F0),
                  borderColor: Colors.black26,
                ),
              );
            }
          }

          final dEdge2 = e2 - miterPt;
          final nEdge2 = dEdge2.distance > 0.5
              ? Vec3(dEdge2.dy / dEdge2.distance, -dEdge2.dx / dEdge2.distance, 0.0)
              : Vec3(n2.dx, n2.dy, 0.0);
          final e2b = Vec3(e2.dx, e2.dy, 0.0);
          final e2t = Vec3(e2.dx, e2.dy, hPx);
          if (camera.isOutwardNormalFrontFacing(
            nEdge2,
            faceCenter: (mb + e2b + e2t + mt) * 0.25,
          )) {
            final pts = camera.projectClippedPolygon([mb, e2b, e2t, mt]);
            if (pts != null && pts.length >= 3) {
              pushFace(
                Face3D(
                  screenPoints: [for (final p in pts) p.$1],
                  depth: pts.fold<double>(0.0, (s, p) => s + p.$2) / pts.length,
                  color: const Color(0xFFCBD5E1),
                  borderColor: Colors.black26,
                ),
              );
            }
          }

          const nTop = Vec3(0.0, 0.0, 1.0);
          final nt = Vec3(node.dx, node.dy, hPx);
          if (camera.isOutwardNormalFrontFacing(
            nTop,
            faceCenter: (nt + e1t + mt + e2t) * 0.25,
          )) {
            final tri1 = camera.projectClippedPolygon([nt, e1t, mt]);
            if (tri1 != null && tri1.length >= 3) {
              pushFace(
                Face3D(
                  screenPoints: [for (final p in tri1) p.$1],
                  depth:
                      tri1.fold<double>(0.0, (s, p) => s + p.$2) / tri1.length,
                  color: const Color(0xFFF8FAFC),
                  borderColor: Colors.black26,
                ),
              );
            }
            final tri2 = camera.projectClippedPolygon([nt, mt, e2t]);
            if (tri2 != null && tri2.length >= 3) {
              pushFace(
                Face3D(
                  screenPoints: [for (final p in tri2) p.$1],
                  depth:
                      tri2.fold<double>(0.0, (s, p) => s + p.$2) / tri2.length,
                  color: const Color(0xFFF8FAFC),
                  borderColor: Colors.black26,
                ),
              );
            }
          }
        }
      }
    }

    // 3. Furniture / Interior Objects (with textures & batched ui.Vertices for .obj meshes)
    if (doc.layerSettings.showFurnitureLayer) {
      for (final obj in objects) {
        final rad = obj.rotationDeg * math.pi / 180.0;
        final cosR = math.cos(rad);
        final sinR = math.sin(rad);
        final dir = Offset(cosR, sinR);
        final perp = Offset(-sinR, cosR);

        final wPx = obj.widthMeters * 100.0;
        final dPx = obj.depthMeters * 100.0;
        final objHeightPx = obj.heightMeters * 100.0;
        final bool isSelObj = obj.id == selectedObjectId;

        final Color baseCol = isSelObj
            ? const Color(0xFFFBBF24)
            : (obj.model3dPath != null
                ? const Color(0xFF10B981)
                : const Color(0xFF60A5FA));

        final Parsed3DMesh? mesh = resolveMesh(obj.model3dPath);
        if (mesh != null && mesh.faces.isNotEmpty) {
          final meshItem = _buildBatchedMeshItem(
            mesh: mesh,
            posX: obj.position.x,
            posY: obj.position.y,
            wPx: wPx,
            dPx: dPx,
            hPx: objHeightPx,
            cosR: cosR,
            sinR: sinR,
            baseColor: baseCol,
            camera: camera,
          );
          if (meshItem != null) {
            meshes.add(meshItem);
            renderItems.add(MeshRenderItem3D(meshItem));
            continue;
          }
        }

        final objPos = Offset(obj.position.x, obj.position.y);
        final ui.Image? objImg =
            resolveImage(obj.textureId) ?? resolveImage(obj.previewImagePath);

        if (obj.model3dPath != null) {
          addPrismBox(
            objPos - dir * (wPx / 2),
            objPos + dir * (wPx / 2),
            dPx,
            0.0,
            objHeightPx,
            baseCol,
            topLabel: obj.name,
            topImage: objImg,
          );
          continue;
        }

        final lowerName = '${obj.name} ${obj.category}'.toLowerCase();
        if (lowerName.contains('stellazh') ||
            lowerName.contains('стеллаж') ||
            lowerName.contains('шкаф') ||
            lowerName.contains('storage') ||
            lowerName.contains('полк')) {
          const int shelves = 5;
          for (int s = 0; s < shelves; s++) {
            final z0 = (objHeightPx / (shelves - 1)) * s;
            final zBottom = (z0 - 3.5).clamp(0.0, objHeightPx);
            final zTop = (z0 + 3.5).clamp(2.0, objHeightPx);
            addPrismBox(
              objPos - dir * (wPx / 2),
              objPos + dir * (wPx / 2),
              dPx,
              zBottom,
              zTop,
              isSelObj ? baseCol : const Color(0xFFD97706),
              topLabel: s == shelves - 1 ? obj.name : null,
              topImage: objImg,
            );
          }
          for (final sx in [-1.0, 1.0]) {
            for (final sy in [-1.0, 1.0]) {
              final postCenter = objPos +
                  dir * (sx * (wPx / 2 - 4)) +
                  perp * (sy * (dPx / 2 - 4));
              addPrismBox(
                postCenter - dir * 3,
                postCenter + dir * 3,
                6.0,
                0.0,
                objHeightPx,
                const Color(0xFF334155),
              );
            }
          }
        } else if (lowerName.contains('диван') ||
            lowerName.contains('sofa') ||
            lowerName.contains('кресло') ||
            lowerName.contains('мягкая')) {
          addPrismBox(
            objPos - dir * (wPx / 2),
            objPos + dir * (wPx / 2),
            dPx,
            0.0,
            objHeightPx * 0.45,
            baseCol,
            topImage: objImg,
          );
          final backOffset = -perp * (dPx * 0.35);
          addPrismBox(
            objPos + backOffset - dir * (wPx / 2),
            objPos + backOffset + dir * (wPx / 2),
            dPx * 0.28,
            objHeightPx * 0.45,
            objHeightPx,
            baseCol,
            topLabel: obj.name,
            topImage: objImg,
          );
          for (final side in [-1.0, 1.0]) {
            final armCenter = objPos + dir * (side * (wPx / 2 - 10));
            addPrismBox(
              armCenter - dir * 10,
              armCenter + dir * 10,
              dPx,
              objHeightPx * 0.45,
              objHeightPx * 0.72,
              baseCol,
              topImage: objImg,
            );
          }
        } else if (lowerName.contains('стол') || lowerName.contains('table')) {
          addPrismBox(
            objPos - dir * (wPx / 2),
            objPos + dir * (wPx / 2),
            dPx,
            objHeightPx * 0.88,
            objHeightPx,
            isSelObj ? baseCol : const Color(0xFFB45309),
            topLabel: obj.name,
            topImage: objImg,
          );
          for (final sx in [-1.0, 1.0]) {
            for (final sy in [-1.0, 1.0]) {
              final leg = objPos +
                  dir * (sx * (wPx / 2 - 6)) +
                  perp * (sy * (dPx / 2 - 6));
              addPrismBox(
                leg - dir * 3,
                leg + dir * 3,
                6.0,
                0.0,
                objHeightPx * 0.88,
                const Color(0xFF1E293B),
              );
            }
          }
        } else if (lowerName.contains('кроват') ||
            lowerName.contains('bed') ||
            lowerName.contains('спальн')) {
          addPrismBox(
            objPos - dir * (wPx / 2),
            objPos + dir * (wPx / 2),
            dPx,
            0.0,
            objHeightPx * 0.48,
            isSelObj ? baseCol : const Color(0xFFF8FAFC),
            topLabel: obj.name,
            topImage: objImg,
          );
          final headOffset = -perp * (dPx * 0.42);
          addPrismBox(
            objPos + headOffset - dir * (wPx / 2),
            objPos + headOffset + dir * (wPx / 2),
            dPx * 0.15,
            0.0,
            objHeightPx,
            baseCol,
            topImage: objImg,
          );
        } else {
          addPrismBox(
            objPos - dir * (wPx / 2),
            objPos + dir * (wPx / 2),
            dPx,
            0.0,
            objHeightPx,
            baseCol,
            topLabel: obj.name,
            topImage: objImg,
          );
        }
      }
    }

    // 4. 3D Electrical Items (sockets, switches, lights + evening illumination)
    if (doc.layerSettings.showElectricalLayer) {
      final docWallHPx = math.max(25.0, effectiveDocWallHeightM * 100.0);
      for (final item in doc.electricalItems) {
        final isSelEl = item.id == selectedElectricalId;
        final zBottom = (item.heightFromFloorMm / 10.0).clamp(4.0, docWallHPx - 6.0);
        final bool isLit = switch (item.type) {
          ElectricalType.light =>
            !effLightFilter || effActiveLights.contains(item.id),
          ElectricalType.switchItem => () {
            if (!effLightFilter) return true;
            final linked = ElectricalProCalculator.resolveLinkedLightsForSwitch(
              doc,
              item,
            );
            if (linked.isNotEmpty) {
              return linked.any((lt) => effActiveLights.contains(lt.id));
            }
            final grpKey = ElectricalProCalculator.inferCircuitGroupCode(item);
            return doc.electricalItems.any(
              (e) =>
                  e.type == ElectricalType.light &&
                  ElectricalProCalculator.inferCircuitGroupCode(e) == grpKey &&
                  effActiveLights.contains(e.id),
            );
          }(),
          ElectricalType.socket => true,
        };
        if (item.type == ElectricalType.light) {
          final pos = Offset(item.position.x, item.position.y);
          final zLight = math.max(
            20.0,
            (item.heightFromFloorMm / 10.0).clamp(15.0, docWallHPx - 2.0),
          );
          final lightCol = isSelEl
              ? const Color(0xFFFDE047)
              : (isLit
                  ? (isEvening
                      ? const Color(0xFFFEF08A)
                      : const Color(0xFFFEF08A))
                  : const Color(0xFF64748B));
          addPrismBox(
            pos - const Offset(10, 0),
            pos + const Offset(10, 0),
            20.0,
            zLight - 4.0,
            zLight,
            lightCol,
            stroke: isLit ? const Color(0xFFD97706) : const Color(0xFF334155),
          );
          if (isEvening && isLit) {
            // Warm glowing floor pool under active light
            const double haloR = 75.0;
            final haloPts = <Vec3>[
              for (int k = 0; k < 8; k++)
                Vec3(
                  pos.dx + haloR * math.cos(k * math.pi / 4.0),
                  pos.dy + haloR * math.sin(k * math.pi / 4.0),
                  0.6,
                ),
            ];
            final projHalo = camera.projectClippedPolygon(haloPts);
            if (projHalo != null && projHalo.length >= 3) {
              pushFace(
                Face3D(
                  screenPoints: [for (final p in projHalo) p.$1],
                  depth: -9000.0,
                  color: const Color(0xFFFEF08A).withValues(alpha: 0.28),
                ),
              );
            }
          }
        } else {
          final binding = cache.electricalBindings[item.id];
          final pos = Offset(item.position.x, item.position.y);
          Offset dirVec = const Offset(1, 0);
          Offset mountPos = pos;
          if (binding != null) {
            final w = binding.wall;
            final wVec = Offset(w.end.x - w.start.x, w.end.y - w.start.y);
            final len = wVec.distance;
            if (len > 1.0) {
              dirVec = wVec / len;
              final norm = Offset(-dirVec.dy, dirVec.dx);
              final halfThick = binding.side >= 0
                  ? w.halfSideACm
                  : w.halfSideBCm;
              mountPos = Offset(binding.proj.x, binding.proj.y) +
                  norm * (binding.side * (halfThick + 1.5));
            }
          } else {
            final rad = item.rotationDeg * math.pi / 180.0;
            dirVec = Offset(math.cos(rad), math.sin(rad));
          }
          final color = isSelEl
              ? const Color(0xFFFDE047)
              : (item.type == ElectricalType.socket
                  ? const Color(0xFF38BDF8)
                  : (isLit ? const Color(0xFF34D399) : const Color(0xFF64748B)));
          addPrismBox(
            mountPos - dirVec * 4.5,
            mountPos + dirVec * 4.5,
            3.0,
            zBottom,
            math.min(docWallHPx, zBottom + 9.0),
            color,
            stroke: const Color(0xFF0F172A),
          );
        }
      }
    }

    // 4b. Sunlight Floor Shadows & Window Light Shafts (when daytime)
    if (!isEvening && sunDir.z > 0.08) {
      final double shadowLenFactor = (1.0 / math.max(0.25, sunDir.z)).clamp(0.4, 2.2);
      final Offset sunDrop = Offset(-sunDir.x, -sunDir.y) * shadowLenFactor;
      for (final wall in walls) {
        if (wall.status == RenovationStatus.demolish) continue;
        final effH = wallHeightsM[wall.id] ?? effectiveDocWallHeightM;
        final hPx = effH * 100.0;
        if (hPx < 10.0) continue;
        final sA = Offset(wall.start.x, wall.start.y);
        final sB = Offset(wall.end.x, wall.end.y);
        final castA = sA + sunDrop * (hPx * 0.45);
        final castB = sB + sunDrop * (hPx * 0.45);
        final shadowPts = camera.projectClippedPolygon([
          Vec3(sA.dx, sA.dy, 0.2),
          Vec3(sB.dx, sB.dy, 0.2),
          Vec3(castB.dx, castB.dy, 0.2),
          Vec3(castA.dx, castA.dy, 0.2),
        ]);
        if (shadowPts != null && shadowPts.length >= 3) {
          pushFace(
            Face3D(
              screenPoints: [for (final p in shadowPts) p.$1],
              depth: -10000.0,
              color: const Color(0xFF0F172A).withValues(alpha: 0.14),
            ),
          );
        }
      }
      for (final op in openings) {
        if (op.type != OpeningType.window ||
            op.status == RenovationStatus.demolish) {
          continue;
        }
        final hw = doc.resolveOpeningHostWall(op);
        if (hw != null && !isStatusVisibleInPhase(hw.status, activePhase)) {
          continue;
        }
        final halfW = op.widthMeters * 50.0;
        final cosR = math.cos(op.rotation);
        final sinR = math.sin(op.rotation);
        final p1 = Offset(op.position.x - halfW * cosR, op.position.y - halfW * sinR);
        final p2 = Offset(op.position.x + halfW * cosR, op.position.y + halfW * sinR);
        final shaft = sunDrop * (op.heightMeters * 95.0);
        final shaftPts = camera.projectClippedPolygon([
          Vec3(p1.dx, p1.dy, 0.4),
          Vec3(p2.dx, p2.dy, 0.4),
          Vec3(p2.dx + shaft.dx, p2.dy + shaft.dy, 0.4),
          Vec3(p1.dx + shaft.dx, p1.dy + shaft.dy, 0.4),
        ]);
        if (shaftPts != null && shaftPts.length >= 3) {
          pushFace(
            Face3D(
              screenPoints: [for (final p in shaftPts) p.$1],
              depth: -9500.0,
              color: const Color(0xFFFEF08A).withValues(alpha: 0.20),
            ),
          );
        }
      }
    }

    // 4c. 3D Engineering Items (Radiators, Split Units, Heated Floor, Plumbing)
    for (final hf in doc.heatedFloorZones) {
      if (!doc.layerSettings.showHeatedFloorLayer || hf.polygon.length < 3) {
        continue;
      }
      final pts = camera.projectClippedPolygon([
        for (final p in hf.polygon) Vec3(p.x, p.y, 0.8),
      ]);
      if (pts != null && pts.length >= 3) {
        pushFace(
          Face3D(
            screenPoints: [for (final p in pts) p.$1],
            depth: -8500.0,
            color: const Color(0xFFF97316).withValues(alpha: 0.18),
            borderColor: const Color(0xFFEA580C),
          ),
        );
      }
    }
    for (final eng in doc.engineeringItems) {
      if (!isStatusVisibleInPhase(eng.status, activePhase)) continue;
      if (eng.system == EngineeringSystem.plumbing &&
          !doc.layerSettings.showPlumbingLayer) {
        continue;
      }
      if (eng.system == EngineeringSystem.hvac &&
          !doc.layerSettings.showHvacLayer) {
        continue;
      }
      if (eng.kind == EngineeringKind.radiator) {
        final rad = eng.rotationDeg * math.pi / 180.0;
        final d = Offset(math.cos(rad), math.sin(rad));
        final p = Offset(eng.position.x, eng.position.y);
        addPrismBox(
          p - d * 35.0,
          p + d * 35.0,
          10.0,
          12.0,
          62.0,
          const Color(0xFFF97316),
          stroke: const Color(0xFF9A3412),
        );
      } else if (eng.kind == EngineeringKind.splitIndoor) {
        final rad = eng.rotationDeg * math.pi / 180.0;
        final d = Offset(math.cos(rad), math.sin(rad));
        final p = Offset(eng.position.x, eng.position.y);
        addPrismBox(
          p - d * 42.0,
          p + d * 42.0,
          20.0,
          210.0,
          238.0,
          const Color(0xFFF8FAFC),
          stroke: const Color(0xFF7C3AED),
        );
      } else if (eng.endPosition == null) {
        final p = Offset(eng.position.x, eng.position.y);
        final col = eng.system == EngineeringSystem.plumbing
            ? const Color(0xFF0EA5E9)
            : const Color(0xFF8B5CF6);
        addPrismBox(
          p - const Offset(7, 0),
          p + const Offset(7, 0),
          14.0,
          0.0,
          120.0,
          col,
        );
      }
    }

    // 5. Constructive elements (columns, shafts, ceiling beams, wall niches)
    final docHPx = math.max(25.0, effectiveDocWallHeightM * 100.0);
    for (final c in doc.constructiveElements) {
      if (!isStatusVisibleInPhase(c.status, activePhase)) continue;
      if (c.kind == ConstructiveKind.ceilingBeam &&
          wallViewMode != WallViewMode3D.fullWalls) {
        continue;
      }
      final z0 = c.elevationCm.clamp(0.0, docHPx);
      final z1 = c.heightCm <= 0.0
          ? docHPx
          : (c.elevationCm + c.heightCm).clamp(z0 + 2.0, docHPx);

      if (c.kind == ConstructiveKind.columnCircle) {
        final poly = c.toFootprintPolygon(circleSegments: 12);
        final topPoly3 = <Vec3>[
          for (final a in poly) Vec3(a.x, a.y, z1),
        ];
        for (int k = 0; k < poly.length; k++) {
          final a = poly[k];
          final b = poly[(k + 1) % poly.length];
          final edge = b - a;
          final n2 = Vec2(edge.y, -edge.x).normalized;
          final n3 = Vec3(n2.x, n2.y, 0.0);
          final vb1 = Vec3(a.x, a.y, z0);
          final vb2 = Vec3(b.x, b.y, z0);
          final vt2 = Vec3(b.x, b.y, z1);
          final vt1 = Vec3(a.x, a.y, z1);
          if (camera.isOutwardNormalFrontFacing(
            n3,
            faceCenter: (vb1 + vb2 + vt2 + vt1) * 0.25,
          )) {
            final sidePts = camera.projectClippedPolygon([vb1, vb2, vt2, vt1]);
            if (sidePts != null && sidePts.length >= 3) {
              pushFace(
                Face3D(
                  screenPoints: [for (final p in sidePts) p.$1],
                  depth: sidePts.fold<double>(0.0, (s, p) => s + p.$2) /
                      sidePts.length,
                  color: const Color(0xFF94A3B8),
                  borderColor: Colors.black26,
                ),
              );
            }
          }
        }
        if (topPoly3.length >= 3 &&
            camera.isOutwardNormalFrontFacing(
              const Vec3(0, 0, 1),
              faceCenter: Vec3(c.position.x, c.position.y, z1),
            )) {
          final topPts = camera.projectClippedPolygon(topPoly3);
          if (topPts != null && topPts.length >= 3) {
            pushFace(
              Face3D(
                screenPoints: [for (final p in topPts) p.$1],
                depth:
                    topPts.fold<double>(0.0, (s, p) => s + p.$2) / topPts.length,
                color: const Color(0xFFCBD5E1),
                borderColor: Colors.black26,
              ),
            );
          }
        }
      } else {
        final rad = c.rotationDeg * math.pi / 180.0;
        final dir = Offset(math.cos(rad), math.sin(rad));
        final pos = Offset(c.position.x, c.position.y);
        final col = switch (c.kind) {
          ConstructiveKind.shaft => const Color(0xFF64748B),
          ConstructiveKind.ceilingBeam => const Color(0xFFF59E0B),
          ConstructiveKind.wallNiche => const Color(0xFF0EA5E9),
          _ => const Color(0xFF94A3B8),
        };
        addPrismBox(
          pos - dir * (c.widthCm / 2.0),
          pos + dir * (c.widthCm / 2.0),
          c.depthCm,
          z0,
          z1,
          col,
          topLabel: c.name,
        );
      }
    }

    renderItems.sort((a, b) => a.depth.compareTo(b.depth));
    return Scene3DResult(items: renderItems, faces: faces, meshes: meshes);
  }

  static MeshDrawItem3D? _buildBatchedMeshItem({
    required Parsed3DMesh mesh,
    required double posX,
    required double posY,
    required double wPx,
    required double dPx,
    required double hPx,
    required double cosR,
    required double sinR,
    required Color baseColor,
    required Camera3D camera,
  }) {
    final hslBase = HSLColor.fromColor(baseColor);
    final double invW = wPx > 1.0 ? 1.0 / wPx : 1.0;
    final double invD = dPx > 1.0 ? 1.0 / dPx : 1.0;
    final double invH = hPx > 1.0 ? 1.0 / hPx : 1.0;

    final worldPts = List<Vec3>.filled(mesh.vertices.length, Vec3.zero);
    final transformedScreens = List<Offset>.filled(mesh.vertices.length, Offset.zero);
    final transformedDepths = Float64List(mesh.vertices.length);
    final isWalk = camera.mode == CameraMode3D.walkthrough && camera.eyePosCm != null;
    final forwardZs = isWalk ? Float64List(mesh.vertices.length) : null;

    for (int i = 0; i < mesh.vertices.length; i++) {
      final lv = mesh.vertices[i];
      final lx = lv.x * wPx;
      final ly = lv.y * dPx;
      final lz = lv.z * hPx;
      final wx = posX + lx * cosR - ly * sinR;
      final wy = posY + lx * sinR + ly * cosR;
      final wp = Vec3(wx, wy, lz);
      worldPts[i] = wp;
      if (isWalk) {
        final fz = (wp - camera.eyePosCm!).dot(camera.forward);
        forwardZs![i] = fz;
        if (fz >= Camera3D.nearPlaneCm) {
          final pr = camera.project(wp);
          transformedScreens[i] = pr.$1;
          transformedDepths[i] = pr.$2;
        }
      } else {
        final pr = camera.project(wp);
        transformedScreens[i] = pr.$1;
        transformedDepths[i] = pr.$2;
      }
    }

    // Collect front-facing triangles (fall back to double-sided if fewer than 8% pass)
    final triRecords = <({
      Offset p0,
      Offset p1,
      Offset p2,
      double depth,
      int argb,
    })>[];
    final allTriRecords = <({
      Offset p0,
      Offset p1,
      Offset p2,
      double depth,
      int argb,
    })>[];

    for (int fi = 0; fi < mesh.faces.length; fi++) {
      final tri = mesh.faces[fi];
      final w0 = worldPts[tri.$1];
      final w1 = worldPts[tri.$2];
      final w2 = worldPts[tri.$3];

      final ln = mesh.faceNormals[fi];
      final snx = ln.x * invW;
      final sny = ln.y * invD;
      final snz = ln.z * invH;
      double nx = snx * cosR - sny * sinR;
      double ny = snx * sinR + sny * cosR;
      double nz = snz;
      final nLen = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (nLen > 1e-5) {
        nx /= nLen;
        ny /= nLen;
        nz /= nLen;
      }

      final dotLight = (nx * 0.45 - ny * 0.35 + nz * 0.82).abs();
      final litLightness =
          (hslBase.lightness * (0.58 + 0.50 * dotLight)).clamp(0.18, 0.92);
      final argb = hslBase.withLightness(litLightness).toColor().toARGB32();
      final faceCenter = (w0 + w1 + w2) * (1.0 / 3.0);
      final bool frontFacing = camera.isOutwardNormalFrontFacing(
        Vec3(nx, ny, nz),
        faceCenter: faceCenter,
      );

      if (isWalk) {
        final fz0 = forwardZs![tri.$1];
        final fz1 = forwardZs[tri.$2];
        final fz2 = forwardZs[tri.$3];
        if (fz0 < Camera3D.nearPlaneCm &&
            fz1 < Camera3D.nearPlaneCm &&
            fz2 < Camera3D.nearPlaneCm) {
          continue;
        }
        if (fz0 < Camera3D.nearPlaneCm ||
            fz1 < Camera3D.nearPlaneCm ||
            fz2 < Camera3D.nearPlaneCm) {
          final clipped = camera.projectClippedPolygon([w0, w1, w2]);
          if (clipped == null || clipped.length < 3) continue;
          for (int k = 1; k + 1 < clipped.length; k++) {
            final depth =
                (clipped[0].$2 + clipped[k].$2 + clipped[k + 1].$2) / 3.0;
            final rec = (
              p0: clipped[0].$1,
              p1: clipped[k].$1,
              p2: clipped[k + 1].$1,
              depth: depth,
              argb: argb,
            );
            allTriRecords.add(rec);
            if (frontFacing) triRecords.add(rec);
          }
          continue;
        }
      }

      final depth = (transformedDepths[tri.$1] +
              transformedDepths[tri.$2] +
              transformedDepths[tri.$3]) /
          3.0;
      final rec = (
        p0: transformedScreens[tri.$1],
        p1: transformedScreens[tri.$2],
        p2: transformedScreens[tri.$3],
        depth: depth,
        argb: argb,
      );
      allTriRecords.add(rec);
      if (frontFacing) {
        triRecords.add(rec);
      }
    }

    final active = triRecords.length >= (allTriRecords.length * 0.08)
        ? triRecords
        : allTriRecords;
    if (active.isEmpty) return null;

    active.sort((a, b) => a.depth.compareTo(b.depth));

    final triCount = active.length;
    final positions = Float32List(triCount * 6);
    final colors = Int32List(triCount * 3);
    double sumDepth = 0.0;

    for (int ti = 0; ti < triCount; ti++) {
      final r = active[ti];
      sumDepth += r.depth;
      final basePos = ti * 6;
      positions[basePos] = r.p0.dx;
      positions[basePos + 1] = r.p0.dy;
      positions[basePos + 2] = r.p1.dx;
      positions[basePos + 3] = r.p1.dy;
      positions[basePos + 4] = r.p2.dx;
      positions[basePos + 5] = r.p2.dy;

      final baseCol = ti * 3;
      colors[baseCol] = r.argb;
      colors[baseCol + 1] = r.argb;
      colors[baseCol + 2] = r.argb;
    }

    final uiVerts = ui.Vertices.raw(
      ui.VertexMode.triangles,
      positions,
      colors: colors,
    );
    return MeshDrawItem3D(vertices: uiVerts, depth: sumDepth / triCount);
  }
}
