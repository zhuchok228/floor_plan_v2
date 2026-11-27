import 'dart:math' as math;

import '../../core/geometry/polygon_ops.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/vec2.dart';
import '../../core/geometry/wall_deductions.dart';
import '../../domain/models/constructive_element.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/room_zone.dart';
import '../../domain/models/wall.dart';
import '../../domain/models/wall_opening.dart';
import 'tile_models.dart';

abstract final class TileElevationBuilder {
  static WallElevationGeometry buildForSingleWall({
    required Wall wall,
    required List<Wall> allWalls,
    required List<WallOpening> allOpenings,
    required double wallHeightMeters,
    List<TileObstacle> obstacles = const [],
  }) {
    final wallGeo = wall.toGeo();
    final allGeos = allWalls.map((w) => w.toGeo()).toList();
    final (startDed, endDed) = WallDeductions.calcWallDeductions(wallGeo, allGeos);
    final axialLenCm = wallGeo.lengthCm;
    final clearLenCm = math.max(0.0, axialLenCm - startDed - endDed);
    final effectiveLenCm = clearLenCm > 5.0 ? clearLenCm : axialLenCm;
    final shiftStartCm = clearLenCm > 5.0 ? startDed : 0.0;
    final wallHgtCm = math.max(10.0, wallHeightMeters * 100.0);

    final boundary = [
      const Vec2(0.0, 0.0),
      Vec2(effectiveLenCm, 0.0),
      Vec2(effectiveLenCm, wallHgtCm),
      Vec2(0.0, wallHgtCm),
    ];

    final segments = [
      WallSegmentElevation(
        index: 1,
        wallId: wall.id,
        label: 'Стена (${(effectiveLenCm / 100.0).toStringAsFixed(2)} м)',
        lengthMeters: effectiveLenCm / 100.0,
        startXCm: 0.0,
        endXCm: effectiveLenCm,
      ),
    ];

    final openingElevs = <WallOpeningElevation>[];
    final holes = <List<Vec2>>[];

    for (final op in allOpenings) {
      bool isHosted = op.hostWallId == wall.id;
      if (!isHosted && op.hostWallId == null) {
        Wall? best;
        double bestDist = double.infinity;
        for (final w in allWalls) {
          final d = SegmentOps.distanceToSegment(op.position, w.start, w.end);
          final limit = math.max(15.0, w.totalEffectiveThicknessCm);
          if (d <= limit && d < bestDist) {
            bestDist = d;
            best = w;
          }
        }
        isHosted = best?.id == wall.id;
      }
      if (!isHosted) continue;

      final t = op.tAlongWall ??
          SegmentOps.projectTOnSegment(op.position, wall.start, wall.end);
      final centerCm = t * axialLenCm - shiftStartCm;
      final opW = op.widthMeters * 100.0;
      final opH = op.heightMeters * 100.0;
      final sillCm = op.sillHeightMeters * 100.0;

      final opLeft = (centerCm - opW / 2.0).clamp(0.0, effectiveLenCm);
      final opRight = (centerCm + opW / 2.0).clamp(0.0, effectiveLenCm);
      final opBottom = (wallHgtCm - sillCm).clamp(0.0, wallHgtCm);
      final opTop = (opBottom - opH).clamp(0.0, wallHgtCm);

      if (opRight > opLeft + 0.5 && opBottom > opTop + 0.5) {
        final rect = Rect2(opLeft, opTop, opRight, opBottom);
        openingElevs.add(
          WallOpeningElevation(
            id: op.id,
            rect: rect,
            label:
                '${op.subtypeName} (${op.widthMeters.toStringAsFixed(2)}×${op.heightMeters.toStringAsFixed(2)} м)',
            type: op.type,
          ),
        );
        holes.add([
          Vec2(opLeft, opTop),
          Vec2(opRight, opTop),
          Vec2(opRight, opBottom),
          Vec2(opLeft, opBottom),
        ]);
      }
    }

    int outerCornersCount = 0;
    double outerCornersHeightM = 0.0;
    final clampedObstacles = <TileObstacle>[];

    for (final obs in obstacles) {
      final obsLeft = obs.xCm.clamp(0.0, effectiveLenCm);
      final obsRight = (obs.xCm + obs.widthCm).clamp(0.0, effectiveLenCm);
      final obsBottom = (wallHgtCm - obs.bottomCm).clamp(0.0, wallHgtCm);
      final obsTop = (obsBottom - obs.heightCm).clamp(0.0, wallHgtCm);
      if (obsRight > obsLeft + 0.5 && obsBottom > obsTop + 0.5) {
        clampedObstacles.add(obs);
        holes.add([
          Vec2(obsLeft, obsTop),
          Vec2(obsRight, obsTop),
          Vec2(obsRight, obsBottom),
          Vec2(obsLeft, obsBottom),
        ]);
        if (obs.hasTiledOuterCorners) {
          outerCornersCount += 2;
          outerCornersHeightM += 2.0 * (obsBottom - obsTop) / 100.0;
        }
      }
    }

    return WallElevationGeometry(
      boundaryPolygon: boundary,
      holes: holes,
      segments: segments,
      openings: openingElevs,
      obstacles: clampedObstacles,
      totalLengthCm: effectiveLenCm,
      wallHeightCm: wallHgtCm,
      outerCornersCount: outerCornersCount,
      outerCornersHeightM: outerCornersHeightM,
    );
  }

  static WallElevationGeometry buildForRoomPerimeter({
    required RoomZone zone,
    required List<Wall> allWalls,
    required List<WallOpening> allOpenings,
    required double wallHeightMeters,
    List<TileObstacle> obstacles = const [],
    List<ConstructiveElement> constructives = const [],
  }) {
    final poly = zone.effectiveFloorPolygon;
    final wallHgtCm = math.max(10.0, wallHeightMeters * 100.0);

    if (poly.length < 3) {
      return WallElevationGeometry(
        boundaryPolygon: const [],
        holes: const [],
        segments: const [],
        openings: const [],
        obstacles: obstacles,
        totalLengthCm: 0.0,
        wallHeightCm: wallHgtCm,
      );
    }

    final orientSign = PolygonOps.signedArea2(poly) >= 0 ? 1.0 : -1.0;
    final segments = <WallSegmentElevation>[];
    final openingElevs = <WallOpeningElevation>[];
    final holes = <List<Vec2>>[];
    final addedOpeningIds = <String>{};

    double curXCm = 0.0;
    int outerCornersCount = 0;
    double outerCornersHeightM = 0.0;

    for (int i = 0; i < poly.length; i++) {
      final p1 = poly[i];
      final p2 = poly[(i + 1) % poly.length];
      final segVec = p2 - p1;
      final segLenCm = segVec.length;
      if (segLenCm < 5.0) continue;

      final pNext = poly[(i + 2) % poly.length];
      final ePrev = segVec.normalized;
      final eNext = (pNext - p2).normalized;
      final turnCross = ePrev.cross(eNext) * orientSign;
      final bool isOuterCorner = turnCross < -0.25;
      if (isOuterCorner) {
        outerCornersCount++;
        outerCornersHeightM += wallHeightMeters;
      }

      final matchedWall = _findWallMatchingEdge(p1, p2, allWalls);

      final startX = curXCm;
      final endX = curXCm + segLenCm;
      final segLenM = segLenCm / 100.0;
      segments.add(
        WallSegmentElevation(
          index: segments.length + 1,
          wallId: matchedWall?.id,
          label: 'Стена ${segments.length + 1} (${segLenM.toStringAsFixed(2)} м)',
          lengthMeters: segLenM,
          startXCm: startX,
          endXCm: endX,
          hasOuterCornerAtEnd: isOuterCorner,
        ),
      );

      final segDir = segVec / segLenCm;
      for (final op in allOpenings) {
        final opRel = op.position - p1;
        final projDist = opRel.dot(segDir);
        final perpDist = opRel.cross(segDir).abs();
        final maxPerp = matchedWall != null
            ? math.max(25.0, matchedWall.totalEffectiveThicknessCm + 10.0)
            : 30.0;
        final bool matchesThisSegment = perpDist <= maxPerp &&
            projDist >= -5.0 &&
            projDist <= segLenCm + 5.0;

        if (!matchesThisSegment) continue;
        // Avoid duplicating an opening already placed on the previous corner
        final key = '${op.id}_$i';
        if (!addedOpeningIds.add(key)) continue;

        final opWidthCm = op.widthMeters * 100.0;
        final opHeightCm = op.heightMeters * 100.0;
        final sillCm = op.sillHeightMeters * 100.0;
        final opLeft =
            (startX + projDist - (opWidthCm / 2.0)).clamp(startX, endX);
        final opRight =
            (startX + projDist + (opWidthCm / 2.0)).clamp(startX, endX);
        final opBottom = (wallHgtCm - sillCm).clamp(0.0, wallHgtCm);
        final opTop = (opBottom - opHeightCm).clamp(0.0, wallHgtCm);

        if (opRight > opLeft + 0.5 && opBottom > opTop + 0.5) {
          openingElevs.add(
            WallOpeningElevation(
              id: op.id,
              rect: Rect2(opLeft, opTop, opRight, opBottom),
              label:
                  '${op.subtypeName} (${op.widthMeters.toStringAsFixed(2)}×${op.heightMeters.toStringAsFixed(2)} м)',
              type: op.type,
            ),
          );
          holes.add([
            Vec2(opLeft, opTop),
            Vec2(opRight, opTop),
            Vec2(opRight, opBottom),
            Vec2(opLeft, opBottom),
          ]);
        }
      }

      curXCm = endX;
    }

    // Add outer tiled faces for constructive columns / shafts inside this zone.
    for (final c in constructives) {
      if (c.status == RenovationStatus.demolish) continue;
      if (c.subtractsFloorArea &&
          PolygonOps.pointInRing(c.position, poly, includeBoundary: true)) {
        if (c.kind == ConstructiveKind.columnCircle) {
          final circCm = math.pi * c.widthCm;
          final sX = curXCm;
          final eX = curXCm + circCm;
          segments.add(
            WallSegmentElevation(
              index: segments.length + 1,
              wallId: c.id,
              label: '${c.name} (${(circCm / 100.0).toStringAsFixed(2)} м)',
              lengthMeters: circCm / 100.0,
              startXCm: sX,
              endXCm: eX,
            ),
          );
          curXCm = eX;
        } else {
          final sides = [c.widthCm, c.depthCm, c.widthCm, c.depthCm];
          for (int k = 0; k < 4; k++) {
            final sideCm = sides[k];
            final sX = curXCm;
            final eX = curXCm + sideCm;
            segments.add(
              WallSegmentElevation(
                index: segments.length + 1,
                wallId: c.id,
                label:
                    '${c.name} гр.${k + 1} (${(sideCm / 100.0).toStringAsFixed(2)} м)',
                lengthMeters: sideCm / 100.0,
                startXCm: sX,
                endXCm: eX,
                hasOuterCornerAtEnd: true,
              ),
            );
            curXCm = eX;
          }
          outerCornersCount += 4;
          outerCornersHeightM += 4.0 * wallHeightMeters;
        }
      } else if (c.kind == ConstructiveKind.wallNiche && c.hostWallId != null) {
        final hostedSeg = segments.where((s) => s.wallId == c.hostWallId).firstOrNull;
        if (hostedSeg != null) {
          final nicheLeft =
              (hostedSeg.startXCm + (hostedSeg.endXCm - hostedSeg.startXCm - c.widthCm) / 2.0)
                  .clamp(hostedSeg.startXCm, hostedSeg.endXCm);
          final nicheRight = (nicheLeft + c.widthCm).clamp(hostedSeg.startXCm, hostedSeg.endXCm);
          final nicheBottom = (wallHgtCm - c.elevationCm).clamp(0.0, wallHgtCm);
          final nicheTop = (nicheBottom - c.heightCm).clamp(0.0, wallHgtCm);
          if (nicheRight > nicheLeft + 0.5 && nicheBottom > nicheTop + 0.5) {
            holes.add([
              Vec2(nicheLeft, nicheTop),
              Vec2(nicheRight, nicheTop),
              Vec2(nicheRight, nicheBottom),
              Vec2(nicheLeft, nicheBottom),
            ]);
            outerCornersCount += 2;
            outerCornersHeightM += 2.0 * (nicheBottom - nicheTop) / 100.0;
          }
        }
      }
    }

    final clampedObstacles = <TileObstacle>[];
    for (final obs in obstacles) {
      final obsLeft = obs.xCm.clamp(0.0, curXCm);
      final obsRight = (obs.xCm + obs.widthCm).clamp(0.0, curXCm);
      final obsBottom = (wallHgtCm - obs.bottomCm).clamp(0.0, wallHgtCm);
      final obsTop = (obsBottom - obs.heightCm).clamp(0.0, wallHgtCm);
      if (obsRight > obsLeft + 0.5 && obsBottom > obsTop + 0.5) {
        clampedObstacles.add(obs);
        holes.add([
          Vec2(obsLeft, obsTop),
          Vec2(obsRight, obsTop),
          Vec2(obsRight, obsBottom),
          Vec2(obsLeft, obsBottom),
        ]);
        if (obs.hasTiledOuterCorners) {
          outerCornersCount += 2;
          outerCornersHeightM += 2.0 * (obsBottom - obsTop) / 100.0;
        }
      }
    }

    final boundary = curXCm > 1.0
        ? [
            const Vec2(0.0, 0.0),
            Vec2(curXCm, 0.0),
            Vec2(curXCm, wallHgtCm),
            Vec2(0.0, wallHgtCm),
          ]
        : const <Vec2>[];

    return WallElevationGeometry(
      boundaryPolygon: boundary,
      holes: holes,
      segments: segments,
      openings: openingElevs,
      obstacles: clampedObstacles,
      totalLengthCm: curXCm,
      wallHeightCm: wallHgtCm,
      outerCornersCount: outerCornersCount,
      outerCornersHeightM: outerCornersHeightM,
    );
  }

  static double computeFloorSkirtingPerimeterM({
    required RoomZone zone,
    required List<Wall> allWalls,
    required List<WallOpening> allOpenings,
  }) {
    final poly = zone.effectiveFloorPolygon;
    if (poly.length < 3) return 0.0;
    final grossPerimeterM = zone.fullPerimeterIncludingHolesM;
    double doorDeductionM = 0.0;
    final countedDoors = <String>{};

    for (int i = 0; i < poly.length; i++) {
      final p1 = poly[i];
      final p2 = poly[(i + 1) % poly.length];
      final matchedWall = _findWallMatchingEdge(p1, p2, allWalls);
      final maxPerp = matchedWall != null
          ? math.max(25.0, matchedWall.totalEffectiveThicknessCm + 10.0)
          : 30.0;

      for (final op in allOpenings) {
        if (op.type != OpeningType.door) continue;
        if (countedDoors.contains(op.id)) continue;
        final d = SegmentOps.distanceToSegment(op.position, p1, p2);
        if (d <= maxPerp) {
          countedDoors.add(op.id);
          doorDeductionM += op.widthMeters;
        }
      }
    }

    return math.max(0.0, grossPerimeterM - doorDeductionM);
  }

  static Wall? _findWallMatchingEdge(
    Vec2 p1,
    Vec2 p2,
    List<Wall> allWalls,
  ) {
    final mid = Vec2.lerp(p1, p2, 0.5);
    final edgeDir = (p2 - p1).normalized;
    Wall? best;
    double bestDist = double.infinity;
    for (final w in allWalls) {
      final wDir = (w.end - w.start).normalized;
      if (edgeDir.dot(wDir).abs() < 0.90) continue;
      final d = SegmentOps.distanceToSegment(mid, w.start, w.end);
      final limit = math.max(25.0, w.totalEffectiveThicknessCm + 10.0);
      if (d <= limit && d < bestDist) {
        bestDist = d;
        best = w;
      }
    }
    return best;
  }
}
