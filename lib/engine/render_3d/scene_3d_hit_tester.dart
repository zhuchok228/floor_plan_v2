import 'dart:math' as math;
import 'dart:ui' show Offset;

import '../../core/geometry/electrical_snap.dart';
import '../../core/geometry/polygon_ops.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/vec2.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/project_document.dart';
import '../../domain/models/wall_opening.dart';
import 'camera_3d.dart';
import 'mesh_3d.dart';
import 'scene_builder_3d.dart';

enum HitEntity3DType { electrical, opening, interiorObject, wall, zone }

class HitResult3D {
  final HitEntity3DType type;
  final String id;
  final int? wallSideSign;
  final double depth;

  const HitResult3D({
    required this.type,
    required this.id,
    this.wallSideSign,
    required this.depth,
  });
}

class _HitCandidate3D {
  final HitResult3D result;
  final List<Offset> screenPoly;
  final List<double> cornerDepths;
  final List<List<Offset>> screenHoles;
  final Offset? circleCenter;
  final double circleRadius;
  final double depthBias;

  const _HitCandidate3D({
    required this.result,
    this.screenPoly = const [],
    this.cornerDepths = const [],
    this.screenHoles = const [],
    this.circleCenter,
    this.circleRadius = 0.0,
    this.depthBias = 0.0,
  });

  double depthAt(Offset tapPos) {
    if (screenPoly.length >= 3 && cornerDepths.length >= 3) {
      final p0 = screenPoly[0];
      final p1 = screenPoly[1];
      final p2 = screenPoly[2];
      final denom =
          (p1.dx - p0.dx) * (p2.dy - p0.dy) - (p1.dy - p0.dy) * (p2.dx - p0.dx);
      if (denom.abs() > 1e-3) {
        final l1 = ((tapPos.dx - p0.dx) * (p2.dy - p0.dy) -
                (tapPos.dy - p0.dy) * (p2.dx - p0.dx)) /
            denom;
        final l2 = ((p1.dx - p0.dx) * (tapPos.dy - p0.dy) -
                (p1.dy - p0.dy) * (tapPos.dx - p0.dx)) /
            denom;
        final l0 = 1.0 - l1 - l2;
        return l0 * cornerDepths[0] +
            l1 * cornerDepths[1] +
            l2 * cornerDepths[2] +
            depthBias;
      }
    }
    return result.depth;
  }

  bool contains(Offset pt) {
    if (circleCenter != null) {
      return (pt - circleCenter!).distance <= circleRadius;
    }
    if (screenPoly.length < 3) return false;
    final vecPoly = [for (final p in screenPoly) Vec2(p.dx, p.dy)];
    final vecHoles = [
      for (final h in screenHoles)
        if (h.length >= 3) [for (final p in h) Vec2(p.dx, p.dy)],
    ];
    return PolygonOps.pointInPolygon(
      Vec2(pt.dx, pt.dy),
      vecPoly,
      holes: vecHoles,
    );
  }
}

/// Pure 3D hit-tester completely decoupled from `CustomPainter.paint()`.
abstract final class Scene3DHitTester {
  static HitResult3D? hitTest(
    Offset tapPos, {
    required ProjectDocument doc,
    required Camera3D camera,
    required WallViewMode3D wallViewMode,
    required double effectiveDocWallHeightM,
    RenovationPhaseFilter? phaseFilter,
  }) {
    final activePhase = phaseFilter ?? doc.renovationPhaseFilter;
    final visibleWalls = doc.walls
        .where((w) => isStatusVisibleInPhase(w.status, activePhase))
        .toList();
    final candidates = <_HitCandidate3D>[];
    final wallGeos = visibleWalls.map((w) => w.toGeo()).toList();
    final docWallHPx = math.max(25.0, effectiveDocWallHeightM * 100.0);

    final isWalk =
        camera.mode == CameraMode3D.walkthrough && camera.eyePosCm != null;
    bool isPointInFront(Vec3 pt) =>
        !isWalk || (pt - camera.eyePosCm!).dot(camera.forward) >= Camera3D.nearPlaneCm;

    void addClippedQuadCandidate({
      required HitResult3D Function(double depth) makeResult,
      required List<Vec3> worldPts,
      Offset? circleCenter,
      double circleRadius = 0.0,
      double depthBias = 0.0,
    }) {
      final proj = camera.projectClippedPolygon(worldPts);
      if (proj == null || proj.length < 3) return;
      final avg = proj.fold<double>(0.0, (s, p) => s + p.$2) / proj.length + depthBias;
      candidates.add(
        _HitCandidate3D(
          result: makeResult(avg),
          screenPoly: [for (final p in proj) p.$1],
          cornerDepths: [for (final p in proj) p.$2],
          circleCenter: circleCenter,
          circleRadius: circleRadius,
          depthBias: depthBias,
        ),
      );
    }

    void addBoxCandidates({
      required HitResult3D Function(double depth) makeResult,
      required Offset p1,
      required Offset p2,
      required double depthCm,
      required double z0,
      required double z1,
      double depthBias = 0.25,
    }) {
      final seg = p2 - p1;
      final segLen = seg.distance;
      if (segLen < 0.1) return;
      final u = seg / segLen;
      final n = Offset(-u.dy, u.dx);
      final halfD = depthCm / 2.0;

      final c1 = p1 + n * halfD;
      final c2 = p2 + n * halfD;
      final c3 = p2 - n * halfD;
      final c4 = p1 - n * halfD;

      final b1 = Vec3(c1.dx, c1.dy, z0);
      final b2 = Vec3(c2.dx, c2.dy, z0);
      final b3 = Vec3(c3.dx, c3.dy, z0);
      final b4 = Vec3(c4.dx, c4.dy, z0);
      final t1 = Vec3(c1.dx, c1.dy, z1);
      final t2 = Vec3(c2.dx, c2.dy, z1);
      final t3 = Vec3(c3.dx, c3.dy, z1);
      final t4 = Vec3(c4.dx, c4.dy, z1);

      final boxFaces = [
        [b1, b2, t2, t1],
        [b2, b3, t3, t2],
        [b3, b4, t4, t3],
        [b4, b1, t1, t4],
        [t1, t2, t3, t4],
      ];
      for (final f in boxFaces) {
        addClippedQuadCandidate(
          makeResult: makeResult,
          worldPts: f,
          depthBias: depthBias,
        );
      }
    }

    // 1. Electrical items (matching Scene3DBuilder's exact 3D mountPos & Z geometry)
    if (doc.layerSettings.showElectricalLayer) {
      for (final item in doc.electricalItems) {
        if (item.type == ElectricalType.light) {
          final pos = Offset(item.position.x, item.position.y);
          final zLight = math.max(
            20.0,
            (item.heightFromFloorMm / 10.0).clamp(15.0, docWallHPx - 2.0),
          );
          final zCenter = zLight - 2.0;
          addBoxCandidates(
            makeResult: (d) => HitResult3D(
              type: HitEntity3DType.electrical,
              id: item.id,
              depth: d,
            ),
            p1: pos - const Offset(10, 0),
            p2: pos + const Offset(10, 0),
            depthCm: 20.0,
            z0: zLight - 4.0,
            z1: zLight,
          );
          final centerWorld = Vec3(pos.dx, pos.dy, zCenter);
          if (isPointInFront(centerWorld)) {
            final prCenter = camera.project(centerWorld);
            addClippedQuadCandidate(
              makeResult: (d) => HitResult3D(
                type: HitEntity3DType.electrical,
                id: item.id,
                depth: prCenter.$2 + 0.25,
              ),
              worldPts: [
                Vec3(pos.dx - 10, pos.dy - 10, zLight),
                Vec3(pos.dx + 10, pos.dy - 10, zLight),
                Vec3(pos.dx + 10, pos.dy + 10, zLight),
                Vec3(pos.dx - 10, pos.dy + 10, zLight),
              ],
              circleCenter: prCenter.$1,
              circleRadius: 14.0,
              depthBias: 0.25,
            );
          }
        } else {
          final zBottom =
              (item.heightFromFloorMm / 10.0).clamp(4.0, docWallHPx - 6.0);
          final zTop = math.min(docWallHPx, zBottom + 9.0);
          final zCenter = (zBottom + zTop) * 0.5;
          final binding = ElectricalSnap.getElectricalWallBinding(
            item.toGeo(),
            wallGeos,
            1.0,
          );

          final pos = Offset(item.position.x, item.position.y);
          Offset dirVec = Offset(
            math.cos(item.rotationDeg * math.pi / 180.0),
            math.sin(item.rotationDeg * math.pi / 180.0),
          );
          Offset mountPos = pos;
          Offset frontPos = pos;

          if (binding != null) {
            final w = binding.wall;
            final wVec = Offset(w.end.x - w.start.x, w.end.y - w.start.y);
            final len = wVec.distance;
            if (len > 1.0) {
              dirVec = wVec / len;
              final norm = Offset(-dirVec.dy, dirVec.dx);
              final halfThick =
                  binding.side >= 0 ? w.halfSideACm : w.halfSideBCm;
              final projPt = Offset(binding.proj.x, binding.proj.y);
              mountPos = projPt + norm * (binding.side * (halfThick + 1.5));
              frontPos = projPt + norm * (binding.side * (halfThick + 3.0));
            }
          }

          addBoxCandidates(
            makeResult: (d) => HitResult3D(
              type: HitEntity3DType.electrical,
              id: item.id,
              depth: d,
            ),
            p1: mountPos - dirVec * 4.5,
            p2: mountPos + dirVec * 4.5,
            depthCm: 3.0,
            z0: zBottom,
            z1: zTop,
          );

          final centerWorld = Vec3(mountPos.dx, mountPos.dy, zCenter);
          if (isPointInFront(centerWorld)) {
            final prCenter = camera.project(centerWorld);
            final prFront = camera.project(
              Vec3(frontPos.dx, frontPos.dy, zCenter),
            );
            final fp1 = frontPos - dirVec * 4.5;
            final fp2 = frontPos + dirVec * 4.5;
            addClippedQuadCandidate(
              makeResult: (_) => HitResult3D(
                type: HitEntity3DType.electrical,
                id: item.id,
                depth: prFront.$2 + 0.25,
              ),
              worldPts: [
                Vec3(fp1.dx, fp1.dy, zBottom),
                Vec3(fp2.dx, fp2.dy, zBottom),
                Vec3(fp2.dx, fp2.dy, zTop),
                Vec3(fp1.dx, fp1.dy, zTop),
              ],
              circleCenter: prCenter.$1,
              circleRadius: 14.0,
              depthBias: 0.25,
            );
          }
        }
      }
    }

    final openingsByWallId = <String, List<WallOpening>>{};
    for (final op in doc.openings) {
      if (!isStatusVisibleInPhase(op.status, activePhase)) continue;
      final hw = doc.resolveOpeningHostWall(op);
      if (hw == null || !isStatusVisibleInPhase(hw.status, activePhase)) {
        continue;
      }
      openingsByWallId.putIfAbsent(hw.id, () => <WallOpening>[]).add(op);
    }

    // 2. Walls (merged spans around openings) & Openings
    for (int wi = 0; wi < visibleWalls.length; wi++) {
      final wall = visibleWalls[wi];
      final wStart = Offset(wall.start.x, wall.start.y);
      final wEnd = Offset(wall.end.x, wall.end.y);
      final wallVec = wEnd - wStart;
      final wallLen = wallVec.distance;
      if (wallLen < 2.0) continue;
      final dir = wallVec / wallLen;
      final unitNorm = Offset(-dir.dy, dir.dx);
      final nSideA = Vec3(unitNorm.dx, unitNorm.dy, 0.0);
      final nSideB = Vec3(-unitNorm.dx, -unitNorm.dy, 0.0);

      final double halfA = wall.thicknessCm / 2.0 + wall.layersThicknessSideACm;
      final double halfB = wall.thicknessCm / 2.0 + wall.layersThicknessSideBCm;

      final effH = Scene3DBuilder.computeWallEffectiveHeightM(
        wall,
        camera,
        wallViewMode,
        effectiveDocWallHeightM,
      );
      final hPx = effH * 100.0;

      final wallOpenings = openingsByWallId[wall.id] ?? const <WallOpening>[];

      // Openings hit quads
      for (final op in wallOpenings) {
        final t = op.tAlongWall ??
            SegmentOps.projectTOnSegment(op.position, wall.start, wall.end);
        final center = (t * wallLen).clamp(0.0, wallLen);
        final halfW = (op.widthMeters * 100.0) / 2.0;
        final sDist = (center - halfW).clamp(0.0, wallLen);
        final eDist = (center + halfW).clamp(0.0, wallLen);
        if (eDist <= sDist + 1.0) continue;

        final sillPx = (op.sillHeightMeters * 100.0).clamp(0.0, hPx);
        final topPx =
            ((op.sillHeightMeters + op.heightMeters) * 100.0).clamp(sillPx, hPx);
        if (topPx <= sillPx + 2.0) continue;

        final p1 = wStart + dir * sDist;
        final p2 = wStart + dir * eDist;
        final double dotA = camera.viewDir.dot(nSideA);
        final double dotB = camera.viewDir.dot(nSideB);
        final double faceOffset = dotA >= dotB
            ? (dotA > 1e-4 ? halfA : 0.0)
            : (dotB > 1e-4 ? -halfB : 0.0);

        void addOpeningQuad(double offsetNorm) {
          final shift = unitNorm * offsetNorm;
          final q1 = p1 + shift;
          final q2 = p2 + shift;
          addClippedQuadCandidate(
            makeResult: (d) => HitResult3D(
              type: HitEntity3DType.opening,
              id: op.id,
              depth: d,
            ),
            worldPts: [
              Vec3(q1.dx, q1.dy, sillPx),
              Vec3(q2.dx, q2.dy, sillPx),
              Vec3(q2.dx, q2.dy, topPx),
              Vec3(q1.dx, q1.dy, topPx),
            ],
            depthBias: 0.20,
          );
        }

        if (faceOffset != 0.0) {
          addOpeningQuad(faceOffset);
        }
        addOpeningQuad(0.0);
      }

      // Wall spans hit quads (always emitted regardless of current selection)
      final spans = Scene3DBuilder.buildMergedWallSpans(wall, wallOpenings, hPx);
      for (final seg in spans) {
        if (seg.zTop <= seg.zBottom + 0.5) continue;
        final p1 = wStart + dir * seg.sDist;
        final p2 = wStart + dir * seg.eDist;

        final c1 = p1 + unitNorm * halfA;
        final c2 = p2 + unitNorm * halfA;
        final wA = [
          Vec3(c1.dx, c1.dy, seg.zBottom),
          Vec3(c2.dx, c2.dy, seg.zBottom),
          Vec3(c2.dx, c2.dy, seg.zTop),
          Vec3(c1.dx, c1.dy, seg.zTop),
        ];
        if (camera.isOutwardNormalFrontFacing(
          nSideA,
          faceCenter: (wA[0] + wA[1] + wA[2] + wA[3]) * 0.25,
        )) {
          addClippedQuadCandidate(
            makeResult: (d) => HitResult3D(
              type: HitEntity3DType.wall,
              id: wall.id,
              wallSideSign: 1,
              depth: d,
            ),
            worldPts: wA,
          );
        }
        final c3 = p2 - unitNorm * halfB;
        final c4 = p1 - unitNorm * halfB;
        final wB = [
          Vec3(c3.dx, c3.dy, seg.zBottom),
          Vec3(c4.dx, c4.dy, seg.zBottom),
          Vec3(c4.dx, c4.dy, seg.zTop),
          Vec3(c3.dx, c3.dy, seg.zTop),
        ];
        if (camera.isOutwardNormalFrontFacing(
          nSideB,
          faceCenter: (wB[0] + wB[1] + wB[2] + wB[3]) * 0.25,
        )) {
          addClippedQuadCandidate(
            makeResult: (d) => HitResult3D(
              type: HitEntity3DType.wall,
              id: wall.id,
              wallSideSign: -1,
              depth: d,
            ),
            worldPts: wB,
          );
        }
      }
    }

    // 3. Furniture / Interior Objects (oriented 3D bounding box)
    if (doc.layerSettings.showFurnitureLayer) {
      for (final obj in doc.objects) {
        final rad = obj.rotationDeg * math.pi / 180.0;
        final cosR = math.cos(rad);
        final sinR = math.sin(rad);
        final dir = Offset(cosR, sinR);
        final perp = Offset(-sinR, cosR);
        final hw = obj.widthMeters * 50.0;
        final hd = obj.depthMeters * 50.0;
        final hPx = obj.heightMeters * 100.0;
        final pos = Offset(obj.position.x, obj.position.y);

        final c1 = pos - dir * hw + perp * hd;
        final c2 = pos + dir * hw + perp * hd;
        final c3 = pos + dir * hw - perp * hd;
        final c4 = pos - dir * hw - perp * hd;

        final b1 = Vec3(c1.dx, c1.dy, 0);
        final b2 = Vec3(c2.dx, c2.dy, 0);
        final b3 = Vec3(c3.dx, c3.dy, 0);
        final b4 = Vec3(c4.dx, c4.dy, 0);
        final t1 = Vec3(c1.dx, c1.dy, hPx);
        final t2 = Vec3(c2.dx, c2.dy, hPx);
        final t3 = Vec3(c3.dx, c3.dy, hPx);
        final t4 = Vec3(c4.dx, c4.dy, hPx);

        final boxFaces = [
          [b1, b2, t2, t1],
          [b2, b3, t3, t2],
          [b3, b4, t4, t3],
          [b4, b1, t1, t4],
          [t1, t2, t3, t4],
        ];
        for (final f in boxFaces) {
          addClippedQuadCandidate(
            makeResult: (d) => HitResult3D(
              type: HitEntity3DType.interiorObject,
              id: obj.id,
              depth: d,
            ),
            worldPts: f,
          );
        }
      }
    }

    // 4. Room Zones (floor plane z = 0, lowest priority unless unobstructed)
    if (doc.layerSettings.showZonesLayer) {
      for (final z in doc.zones) {
        final poly = z.effectiveFloorPolygon;
        if (poly.length < 3) continue;
        final clippedPoly = camera.projectClippedPolygon([
          for (final p in poly) Vec3(p.x, p.y, 0.0),
        ]);
        if (clippedPoly == null || clippedPoly.length < 3) continue;
        double minDepth = double.infinity;
        for (final pr in clippedPoly) {
          if (pr.$2 < minDepth) minDepth = pr.$2;
        }
        final projectedHoles = <List<Offset>>[];
        for (final h in z.holes) {
          if (h.length < 3) continue;
          final clippedHole = camera.projectClippedPolygon([
            for (final p in h) Vec3(p.x, p.y, 0.0),
          ]);
          if (clippedHole != null && clippedHole.length >= 3) {
            projectedHoles.add([for (final pr in clippedHole) pr.$1]);
          }
        }
        candidates.add(
          _HitCandidate3D(
            result: HitResult3D(
              type: HitEntity3DType.zone,
              id: z.id,
              depth: minDepth - 10000.0,
            ),
            screenPoly: [for (final pr in clippedPoly) pr.$1],
            screenHoles: projectedHoles,
          ),
        );
      }
    }

    // Silence unused lint if wallGeos is only needed for future extensions
    if (wallGeos.isEmpty && candidates.isEmpty) return null;

    // Pick matching candidates sorted by exact planar depth at tapPos
    final hits = <({HitResult3D result, double depth})>[];
    for (final c in candidates) {
      if (c.contains(tapPos)) {
        hits.add((result: c.result, depth: c.depthAt(tapPos)));
      }
    }
    if (hits.isEmpty) return null;
    hits.sort((a, b) => b.depth.compareTo(a.depth));
    return hits.first.result;
  }
}
