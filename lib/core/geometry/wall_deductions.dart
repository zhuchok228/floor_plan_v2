import 'dart:math' as math;
import 'geo_dtos.dart';
import 'segment_ops.dart';
import 'vec2.dart';

typedef SideDeductions = ({
  double startSideACm,
  double startSideBCm,
  double endSideACm,
  double endSideBCm,
});

abstract final class WallDeductions {
  static SideDeductions calcWallDeductionsBySide(
    WallGeo wall,
    List<WallGeo> allWalls,
  ) {
    final wallVec = wall.end - wall.start;
    final axialLen = wallVec.length;
    if (axialLen < 1.0) {
      return (
        startSideACm: 0.0,
        startSideBCm: 0.0,
        endSideACm: 0.0,
        endSideBCm: 0.0,
      );
    }
    final dir = wallVec / axialLen;
    final norm = dir.perp;
    final halfA = wall.halfSideACm;
    final halfB = wall.halfSideBCm;

    double startSideA = 0.0;
    double startSideB = 0.0;
    double endSideA = 0.0;
    double endSideB = 0.0;

    for (final other in allWalls) {
      if (other.id == wall.id && identical(other, wall)) continue;
      if (other.id.isNotEmpty && other.id == wall.id) continue;

      final otherVec = other.end - other.start;
      final otherLen = otherVec.length;
      if (otherLen < 1.0) continue;
      final otherDir = otherVec / otherLen;

      if (dir.dot(otherDir).abs() > 0.99) continue;

      final otherNorm = otherDir.perp;
      final otherHalfA = other.halfSideACm;
      final otherHalfB = other.halfSideBCm;
      final contactTol = math.max(5.0, other.totalEffectiveThicknessCm / 2.0 + 2.0);
      final maxDed = axialLen * 0.55;
      final otherMinU = -math.max(otherHalfA, otherHalfB) - 1.0;
      final otherMaxU = otherLen + math.max(otherHalfA, otherHalfB) + 1.0;

      // Start joint contact check
      final distStart = SegmentOps.distanceToSegment(
        wall.start,
        other.start,
        other.end,
      );
      if (distStart <= contactTol) {
        final sA = _maxFaceIntersectionAlongDir(
          faceOrigin: wall.start + norm * halfA,
          rayOriginForT: wall.start,
          rayDir: dir,
          maxT: maxDed,
          otherStart: other.start,
          otherDir: otherDir,
          otherNorm: otherNorm,
          otherHalfA: otherHalfA,
          otherHalfB: otherHalfB,
          otherMinU: otherMinU,
          otherMaxU: otherMaxU,
        );
        final sB = _maxFaceIntersectionAlongDir(
          faceOrigin: wall.start - norm * halfB,
          rayOriginForT: wall.start,
          rayDir: dir,
          maxT: maxDed,
          otherStart: other.start,
          otherDir: otherDir,
          otherNorm: otherNorm,
          otherHalfA: otherHalfA,
          otherHalfB: otherHalfB,
          otherMinU: otherMinU,
          otherMaxU: otherMaxU,
        );
        startSideA = math.max(startSideA, sA);
        startSideB = math.max(startSideB, sB);
      }

      // End joint contact check
      final distEnd = SegmentOps.distanceToSegment(
        wall.end,
        other.start,
        other.end,
      );
      if (distEnd <= contactTol) {
        final negDir = -dir;
        final eA = _maxFaceIntersectionAlongDir(
          faceOrigin: wall.end + norm * halfA,
          rayOriginForT: wall.end,
          rayDir: negDir,
          maxT: maxDed,
          otherStart: other.start,
          otherDir: otherDir,
          otherNorm: otherNorm,
          otherHalfA: otherHalfA,
          otherHalfB: otherHalfB,
          otherMinU: otherMinU,
          otherMaxU: otherMaxU,
        );
        final eB = _maxFaceIntersectionAlongDir(
          faceOrigin: wall.end - norm * halfB,
          rayOriginForT: wall.end,
          rayDir: negDir,
          maxT: maxDed,
          otherStart: other.start,
          otherDir: otherDir,
          otherNorm: otherNorm,
          otherHalfA: otherHalfA,
          otherHalfB: otherHalfB,
          otherMinU: otherMinU,
          otherMaxU: otherMaxU,
        );
        endSideA = math.max(endSideA, eA);
        endSideB = math.max(endSideB, eB);
      }
    }

    return (
      startSideACm: startSideA,
      startSideBCm: startSideB,
      endSideACm: endSideA,
      endSideBCm: endSideB,
    );
  }

  static double _maxFaceIntersectionAlongDir({
    required Vec2 faceOrigin,
    required Vec2 rayOriginForT,
    required Vec2 rayDir,
    required double maxT,
    required Vec2 otherStart,
    required Vec2 otherDir,
    required Vec2 otherNorm,
    required double otherHalfA,
    required double otherHalfB,
    required double otherMinU,
    required double otherMaxU,
  }) {
    final denom = rayDir.dot(otherNorm);
    if (denom.abs() <= 0.05) return 0.0;

    double bestT = 0.0;
    for (final offset in [otherHalfA, -otherHalfB]) {
      final planePt = otherStart + otherNorm * offset;
      final t = (planePt - faceOrigin).dot(otherNorm) / denom;
      if (t < 0.0 || t > maxT) continue;
      final interPt = faceOrigin + rayDir * t;
      final u = (interPt - otherStart).dot(otherDir);
      if (u >= otherMinU && u <= otherMaxU) {
        bestT = math.max(bestT, t);
      }
    }
    return bestT;
  }

  static (double, double) calcWallDeductions(
    WallGeo wall,
    List<WallGeo> allWalls,
  ) {
    final bySide = calcWallDeductionsBySide(wall, allWalls);
    return (
      math.max(bySide.startSideACm, bySide.startSideBCm),
      math.max(bySide.endSideACm, bySide.endSideBCm),
    );
  }

  static double calcWallInternalLength(
    WallGeo wall,
    List<WallGeo> allWalls,
  ) {
    final axialLen = wall.lengthCm;
    if (axialLen < 1.0) return 0.0;
    final (startDed, endDed) = calcWallDeductions(wall, allWalls);
    return math.max(0.0, (axialLen - startDed - endDed) / 100.0);
  }
}
