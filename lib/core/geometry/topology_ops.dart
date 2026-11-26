import 'dart:math' as math;
import 'electrical_snap.dart';
import 'geo_dtos.dart';
import 'segment_ops.dart';
import 'vec2.dart';

class ArcCircleInfo {
  final Vec2 center;
  final double radius;
  final double startAngle;
  final double sweepAngle;
  final double arcLengthCm;

  const ArcCircleInfo({
    required this.center,
    required this.radius,
    required this.startAngle,
    required this.sweepAngle,
    required this.arcLengthCm,
  });
}

class WallSplitOpeningMigration {
  final String openingId;
  final bool toSecond;
  final double newT;
  final Vec2 newPos;
  final double newRot;

  const WallSplitOpeningMigration({
    required this.openingId,
    required this.toSecond,
    required this.newT,
    required this.newPos,
    required this.newRot,
  });
}

class WallSplitElectricalMigration {
  final String electricalId;
  final bool toSecond;
  final double newT;
  final Vec2 newPos;
  final double newRotDeg;

  const WallSplitElectricalMigration({
    required this.electricalId,
    required this.toSecond,
    required this.newT,
    required this.newPos,
    required this.newRotDeg,
  });
}

class WallSplitPlan {
  final double splitT;
  final Vec2 splitPoint;
  final double bulgeFirst;
  final double bulgeSecond;
  final List<WallSplitOpeningMigration> openingMigrations;
  final List<WallSplitElectricalMigration> electricalMigrations;

  const WallSplitPlan({
    required this.splitT,
    required this.splitPoint,
    required this.bulgeFirst,
    required this.bulgeSecond,
    required this.openingMigrations,
    required this.electricalMigrations,
  });
}

class WallExtendTrimResult {
  final bool isTrim;
  final Vec2 newStart;
  final Vec2 newEnd;

  const WallExtendTrimResult({
    required this.isTrim,
    required this.newStart,
    required this.newEnd,
  });
}

abstract final class TopologyOps {
  static ArcCircleInfo? computeArcCircle(
    Vec2 start,
    Vec2 end,
    double bulgeFactor,
  ) {
    final chordVec = end - start;
    final chord = chordVec.length;
    if (chord < 1.0 || bulgeFactor.abs() < 1e-4) return null;

    final clampedBulge = bulgeFactor.clamp(-1.0, 1.0);
    final halfChord = chord / 2.0;
    final sagitta = clampedBulge * halfChord;
    final absSagitta = sagitta.abs();
    if (absSagitta < 1e-4) return null;

    final radius = (halfChord * halfChord + absSagitta * absSagitta) /
        (2.0 * absSagitta);
    final mid = Vec2((start.x + end.x) / 2.0, (start.y + end.y) / 2.0);
    final dir = chordVec / chord;
    final perp = dir.perp;

    // Arc midpoint is mid + perp * sagitta.
    // Center O sits on the opposite side of the arc midpoint at distance R from arc midpoint.
    final signedDistMidToCenter =
        (halfChord * halfChord - sagitta * sagitta) / (2.0 * sagitta);
    final center = mid - perp * signedDistMidToCenter;

    final startAngle = math.atan2(start.y - center.y, start.x - center.x);
    final theta = 4.0 * math.atan(clampedBulge.abs());
    // When bulge > 0, perp = (-dy, dx) is CCW from chord, so going from start to end
    // through mid + perp * sagitta turns CLOCKWISE? Let's verify in screen/world coords (y down):
    // dir = (1, 0), perp = (0, 1). start=(0,0), end=(100,0), sagitta > 0 => arc midpoint at (50, +s).
    // Center is at (50, -d), so startAngle is ~ +pi/2..pi, endAngle is ~ 0..pi/2 -> angle decreases (sweep negative)!
    // Wait: let's check vector cross product (start - center) x (midArc - center)!
    final midArc = mid + perp * sagitta;
    final vStart = start - center;
    final vMid = midArc - center;
    final cross = vStart.x * vMid.y - vStart.y * vMid.x;
    final sweepAngle = cross >= 0 ? theta : -theta;
    final arcLen = radius * theta;

    return ArcCircleInfo(
      center: center,
      radius: radius,
      startAngle: startAngle,
      sweepAngle: sweepAngle,
      arcLengthCm: arcLen,
    );
  }

  static double arcLengthCm(Vec2 start, Vec2 end, double bulgeFactor) {
    final info = computeArcCircle(start, end, bulgeFactor);
    if (info == null) return (end - start).length;
    return info.arcLengthCm;
  }

  static List<Vec2> tessellateArcPoints(
    Vec2 start,
    Vec2 end,
    double bulgeFactor, {
    int minSegments = 8,
    int maxSegments = 24,
  }) {
    final info = computeArcCircle(start, end, bulgeFactor);
    if (info == null) return [start, end];

    final segCount =
        (info.arcLengthCm / 15.0).ceil().clamp(minSegments, maxSegments);
    final pts = <Vec2>[start];
    for (int i = 1; i < segCount; i++) {
      final t = i / segCount;
      final angle = info.startAngle + info.sweepAngle * t;
      pts.add(
        Vec2(
          info.center.x + info.radius * math.cos(angle),
          info.center.y + info.radius * math.sin(angle),
        ),
      );
    }
    pts.add(end);
    return pts;
  }

  static ({Vec2 point, Vec2 tangent, Vec2 normal, double arcT}) pointOnArcAtT(
    Vec2 start,
    Vec2 end,
    double bulgeFactor,
    double t,
  ) {
    final clampedT = t.clamp(0.0, 1.0);
    final info = computeArcCircle(start, end, bulgeFactor);
    if (info == null) {
      final ab = end - start;
      final dir = ab.length > 1e-6 ? ab.normalized : const Vec2(1, 0);
      return (
        point: start + ab * clampedT,
        tangent: dir,
        normal: dir.perp,
        arcT: clampedT,
      );
    }
    final angle = info.startAngle + info.sweepAngle * clampedT;
    final pt = Vec2(
      info.center.x + info.radius * math.cos(angle),
      info.center.y + info.radius * math.sin(angle),
    );
    final sweepSign = info.sweepAngle >= 0 ? 1.0 : -1.0;
    final tangent = Vec2(
      -math.sin(angle) * sweepSign,
      math.cos(angle) * sweepSign,
    ).normalized;
    return (
      point: pt,
      tangent: tangent,
      normal: tangent.perp,
      arcT: clampedT,
    );
  }

  static double projectTOnArc(
    Vec2 pt,
    Vec2 start,
    Vec2 end,
    double bulgeFactor,
  ) {
    final info = computeArcCircle(start, end, bulgeFactor);
    if (info == null) {
      return SegmentOps.projectTOnSegment(pt, start, end);
    }
    final pts = tessellateArcPoints(start, end, bulgeFactor, maxSegments: 32);
    double totalLen = 0.0;
    final segLens = <double>[];
    for (int i = 0; i < pts.length - 1; i++) {
      final l = (pts[i + 1] - pts[i]).length;
      segLens.add(l);
      totalLen += l;
    }
    if (totalLen < 1e-6) return 0.5;

    double bestDist = double.infinity;
    double bestArcS = 0.0;
    double accS = 0.0;
    for (int i = 0; i < pts.length - 1; i++) {
      final localT = SegmentOps.projectTOnSegment(pt, pts[i], pts[i + 1]);
      final proj = pts[i] + (pts[i + 1] - pts[i]) * localT;
      final d = (pt - proj).length;
      if (d < bestDist) {
        bestDist = d;
        bestArcS = accS + segLens[i] * localT;
      }
      accS += segLens[i];
    }
    return (bestArcS / totalLen).clamp(0.0, 1.0);
  }

  static double distanceToWall(Vec2 pt, WallGeo wall) {
    if (wall.bulgeFactor.abs() < 1e-4) {
      return SegmentOps.distanceToSegment(pt, wall.start, wall.end);
    }
    final pts = tessellateArcPoints(wall.start, wall.end, wall.bulgeFactor);
    double best = double.infinity;
    for (int i = 0; i < pts.length - 1; i++) {
      final d = SegmentOps.distanceToSegment(pt, pts[i], pts[i + 1]);
      if (d < best) best = d;
    }
    return best;
  }

  static ({WallSplitPlan? plan, String? error}) tryPlanWallSplit({
    required WallGeo wall,
    required Vec2 tapWorld,
    required List<OpeningGeo> openings,
    required List<ElectricalGeo> electrical,
    double minPieceCm = 15.0,
  }) {
    final len = wall.bulgeFactor.abs() >= 1e-4
        ? arcLengthCm(wall.start, wall.end, wall.bulgeFactor)
        : wall.lengthCm;
    if (len < minPieceCm * 2.0) {
      return (plan: null, error: 'Стена слишком короткая для разделения');
    }

    final splitT = wall.bulgeFactor.abs() >= 1e-4
        ? projectTOnArc(tapWorld, wall.start, wall.end, wall.bulgeFactor)
        : SegmentOps.projectTOnSegment(tapWorld, wall.start, wall.end);

    if (splitT * len < minPieceCm || (1.0 - splitT) * len < minPieceCm) {
      return (plan: null, error: 'Точка разделения слишком близко к углу стены');
    }

    // Reject splitting right through a hosted door/window opening.
    final hostedOpenings =
        openings.where((op) => op.hostWallId == wall.id).toList();
    for (final op in hostedOpenings) {
      final opT = wall.bulgeFactor.abs() >= 1e-4
          ? projectTOnArc(op.position, wall.start, wall.end, wall.bulgeFactor)
          : SegmentOps.projectTOnSegment(op.position, wall.start, wall.end);
      final halfSpanT = (op.widthMeters * 50.0 + 4.0) / len;
      if ((opT - splitT).abs() < halfSpanT) {
        return (
          plan: null,
          error: 'Нельзя разрезать стену прямо через проём',
        );
      }
    }

    final splitInfo = wall.bulgeFactor.abs() >= 1e-4
        ? pointOnArcAtT(wall.start, wall.end, wall.bulgeFactor, splitT)
        : (
            point: wall.start + (wall.end - wall.start) * splitT,
            tangent: (wall.end - wall.start).normalized,
            normal: (wall.end - wall.start).normalized.perp,
            arcT: splitT,
          );
    final splitPoint = splitInfo.point;

    double bulgeFirst = 0.0;
    double bulgeSecond = 0.0;
    if (wall.bulgeFactor.abs() >= 1e-4) {
      final totalTheta = 4.0 * math.atan(wall.bulgeFactor.abs());
      final sign = wall.bulgeFactor >= 0 ? 1.0 : -1.0;
      bulgeFirst = sign * math.tan((splitT * totalTheta) / 4.0);
      bulgeSecond = sign * math.tan(((1.0 - splitT) * totalTheta) / 4.0);
    }

    final openingMigrations = <WallSplitOpeningMigration>[];
    for (final op in hostedOpenings) {
      final opT = wall.bulgeFactor.abs() >= 1e-4
          ? projectTOnArc(op.position, wall.start, wall.end, wall.bulgeFactor)
          : SegmentOps.projectTOnSegment(op.position, wall.start, wall.end);
      final toSecond = opT > splitT;
      final subStart = toSecond ? splitPoint : wall.start;
      final subEnd = toSecond ? wall.end : splitPoint;
      final subBulge = toSecond ? bulgeSecond : bulgeFirst;
      final rawNewT = toSecond
          ? (opT - splitT) / (1.0 - splitT)
          : opT / splitT;
      final clampedT = rawNewT.clamp(0.05, 0.95);
      final ptInfo = pointOnArcAtT(subStart, subEnd, subBulge, clampedT);
      openingMigrations.add(
        WallSplitOpeningMigration(
          openingId: op.id,
          toSecond: toSecond,
          newT: clampedT,
          newPos: ptInfo.point,
          newRot: math.atan2(ptInfo.tangent.y, ptInfo.tangent.x),
        ),
      );
    }

    final electricalMigrations = <WallSplitElectricalMigration>[];
    for (final el in electrical) {
      if (el.hostWallId != wall.id || el.isLight) continue;
      final elT = el.tAlongWall ??
          (wall.bulgeFactor.abs() >= 1e-4
              ? projectTOnArc(
                  el.position,
                  wall.start,
                  wall.end,
                  wall.bulgeFactor,
                )
              : SegmentOps.projectTOnSegment(
                  el.position,
                  wall.start,
                  wall.end,
                ));
      final toSecond = elT > splitT;
      final subStart = toSecond ? splitPoint : wall.start;
      final subEnd = toSecond ? wall.end : splitPoint;
      final subBulge = toSecond ? bulgeSecond : bulgeFirst;
      final rawNewT = toSecond
          ? (elT - splitT) / (1.0 - splitT)
          : elT / splitT;
      final clampedT = rawNewT.clamp(0.02, 0.98);
      final ptInfo = pointOnArcAtT(subStart, subEnd, subBulge, clampedT);
      final sign = el.sideSign >= 0 ? 1.0 : -1.0;
      final faceOffset = wall.thicknessCm / 2.0 +
          (sign > 0 ? wall.layersSideACm : wall.layersSideBCm) +
          ElectricalSnap.defaultFaceOffsetCm;
      final newPos = ptInfo.point + ptInfo.normal * (sign * faceOffset);
      final newRotDeg =
          (math.atan2(ptInfo.tangent.y, ptInfo.tangent.x) * 180.0 / math.pi) +
              (sign < 0 ? 180.0 : 0.0);
      electricalMigrations.add(
        WallSplitElectricalMigration(
          electricalId: el.id,
          toSecond: toSecond,
          newT: clampedT,
          newPos: newPos,
          newRotDeg: newRotDeg,
        ),
      );
    }

    return (
      plan: WallSplitPlan(
        splitT: splitT,
        splitPoint: splitPoint,
        bulgeFirst: bulgeFirst,
        bulgeSecond: bulgeSecond,
        openingMigrations: openingMigrations,
        electricalMigrations: electricalMigrations,
      ),
      error: null,
    );
  }

  static WallSplitPlan? planWallSplit({
    required WallGeo wall,
    required Vec2 tapWorld,
    required List<OpeningGeo> openings,
    required List<ElectricalGeo> electrical,
    double minPieceCm = 15.0,
  }) =>
      tryPlanWallSplit(
        wall: wall,
        tapWorld: tapWorld,
        openings: openings,
        electrical: electrical,
        minPieceCm: minPieceCm,
      ).plan;

  static ({Vec2 start, Vec2 end, double bulgeFactor})? computeParallelOffset({
    required WallGeo wall,
    required double signedOffsetCm,
  }) {
    final ab = wall.end - wall.start;
    if (ab.length < 1.0) return null;

    if (wall.bulgeFactor.abs() < 1e-4) {
      final norm = ab.normalized.perp;
      final delta = norm * signedOffsetCm;
      return (
        start: wall.start + delta,
        end: wall.end + delta,
        bulgeFactor: 0.0,
      );
    }

    final info = computeArcCircle(wall.start, wall.end, wall.bulgeFactor);
    if (info == null) {
      final norm = ab.normalized.perp;
      final delta = norm * signedOffsetCm;
      return (
        start: wall.start + delta,
        end: wall.end + delta,
        bulgeFactor: 0.0,
      );
    }

    final pStart = pointOnArcAtT(wall.start, wall.end, wall.bulgeFactor, 0.0);
    final pEnd = pointOnArcAtT(wall.start, wall.end, wall.bulgeFactor, 1.0);
    final newStart = wall.start + pStart.normal * signedOffsetCm;
    final newEnd = wall.end + pEnd.normal * signedOffsetCm;
    if ((newEnd - newStart).length < 5.0) return null;

    // Check if offset inverted across the circle center.
    final vOld = wall.start - info.center;
    final vNew = newStart - info.center;
    if (vOld.dot(vNew) <= 25.0) return null;

    return (
      start: newStart,
      end: newEnd,
      bulgeFactor: wall.bulgeFactor,
    );
  }

  static WallExtendTrimResult? computeExtendOrTrim({
    required WallGeo target,
    required Vec2 tapWorld,
    required List<WallGeo> allWalls,
    double maxExtendCm = 2000.0,
  }) {
    final ab = target.end - target.start;
    final len = ab.length;
    if (len < 1.0) return null;
    final dir = ab / len;
    final tapT = SegmentOps.projectTOnSegment(tapWorld, target.start, target.end);

    // 1. Check interior proper intersections for trimming overhanging tails.
    final interiorHits = <double>[];
    for (final other in allWalls) {
      if (other.id == target.id) continue;
      final hit = SegmentOps.segmentIntersection(
        target.start,
        target.end,
        other.start,
        other.end,
      );
      if (hit != null && hit.t > 0.02 && hit.t < 0.98) {
        interiorHits.add(hit.t);
      }
    }

    if (interiorHits.isNotEmpty) {
      interiorHits.sort();
      final tFirst = interiorHits.first;
      final tLast = interiorHits.last;
      if (tapT <= tFirst && tFirst * len >= 5.0) {
        return WallExtendTrimResult(
          isTrim: true,
          newStart: target.start + ab * tFirst,
          newEnd: target.end,
        );
      }
      if (tapT >= tLast && (1.0 - tLast) * len >= 5.0) {
        return WallExtendTrimResult(
          isTrim: true,
          newStart: target.start,
          newEnd: target.start + ab * tLast,
        );
      }
    }

    // 2. Extend outward from the endpoint closer to tapWorld.
    final extendStart = tapT < 0.5;
    final origin = extendStart ? target.start : target.end;
    final rayDir = extendStart ? -dir : dir;

    double bestDist = double.infinity;
    Vec2? bestHit;

    for (final other in allWalls) {
      if (other.id == target.id) continue;
      if ((other.start - origin).length < 2.0 ||
          (other.end - origin).length < 2.0) {
        continue;
      }

      // Solve origin + d * rayDir = other.start + u * (other.end - other.start)
      final r = rayDir;
      final s = other.end - other.start;
      final rxs = r.x * s.y - r.y * s.x;
      if (rxs.abs() < 1e-6) continue;

      final qp = other.start - origin;
      final d = (qp.x * s.y - qp.y * s.x) / rxs;
      final u = (qp.x * r.y - qp.y * r.x) / rxs;
      if (d > 2.0 && d <= maxExtendCm && u >= -0.02 && u <= 1.02) {
        if (d < bestDist) {
          bestDist = d;
          bestHit = origin + r * d;
        }
      }
    }

    if (bestHit == null) return null;
    return WallExtendTrimResult(
      isTrim: false,
      newStart: extendStart ? bestHit : target.start,
      newEnd: extendStart ? target.end : bestHit,
    );
  }
}
