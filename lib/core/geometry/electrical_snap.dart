import 'dart:math' as math;
import 'geo_dtos.dart';
import 'segment_ops.dart';
import 'vec2.dart';

class ElectricalSnapResult {
  final Vec2 pos;
  final double angleDeg;
  final WallGeo? wall;
  final double distFromWallStartCm;
  final double? tAlongWall;
  final int sideSign;

  const ElectricalSnapResult({
    required this.pos,
    required this.angleDeg,
    required this.wall,
    required this.distFromWallStartCm,
    required this.tAlongWall,
    required this.sideSign,
  });
}

class ElectricalWallBindingResult {
  final WallGeo wall;
  final Vec2 proj;
  final double distCm;
  final bool fromStart;
  final Vec2 badgeCenter;
  final double wallLenCm;
  final Vec2 roomDir;
  final double side;

  const ElectricalWallBindingResult({
    required this.wall,
    required this.proj,
    required this.distCm,
    required this.fromStart,
    required this.badgeCenter,
    required this.wallLenCm,
    required this.roomDir,
    required this.side,
  });
}

abstract final class ElectricalSnap {
  static const double defaultFaceOffsetCm = 8.5;

  static ElectricalSnapResult snapElectricalToWall(
    Vec2 mouseWorld,
    bool isLight,
    List<WallGeo> walls, {
    bool snapToGrid = false,
    double gridStepCm = 5.0,
    double snapDistanceCm = 80.0,
  }) {
    if (isLight) {
      Vec2 p = mouseWorld;
      if (snapToGrid && gridStepCm > 0) {
        p = Vec2(
          (p.x / gridStepCm).round() * gridStepCm,
          (p.y / gridStepCm).round() * gridStepCm,
        );
      }
      return ElectricalSnapResult(
        pos: p,
        angleDeg: 0.0,
        wall: null,
        distFromWallStartCm: 0.0,
        tAlongWall: null,
        sideSign: 1,
      );
    }

    WallGeo? bestWall;
    double bestDist = snapDistanceCm;
    Vec2 bestPos = mouseWorld;
    double bestAngle = 0.0;
    double bestDistFromStart = 0.0;
    double? bestT;
    int bestSideSign = 1;

    for (final w in walls) {
      final wallVec = w.end - w.start;
      final wallLen = wallVec.length;
      if (wallLen < 0.1) continue;

      final u = wallVec / wallLen;
      final norm = u.perp;

      final toMouse = mouseWorld - w.start;
      final distAlong = toMouse.dot(u).clamp(0.0, wallLen);
      final proj = w.start + u * distAlong;

      final d = (mouseWorld - proj).length;
      if (d < bestDist) {
        bestDist = d;
        bestWall = w;

        final diff = mouseWorld - proj;
        final sideSign = diff.dot(norm) >= 0 ? 1 : -1;
        final halfSide = sideSign > 0 ? w.halfSideACm : w.halfSideBCm;
        bestPos = proj + norm * (sideSign * (halfSide + defaultFaceOffsetCm));

        double ang = math.atan2(u.y, u.x) * 180.0 / math.pi;
        if (sideSign < 0) {
          ang = (ang + 180.0) % 360.0;
        }
        bestAngle = ang;
        bestDistFromStart = distAlong;
        bestT = distAlong / wallLen;
        bestSideSign = sideSign;
      }
    }

    return ElectricalSnapResult(
      pos: bestPos,
      angleDeg: bestAngle,
      wall: bestWall,
      distFromWallStartCm: bestDistFromStart,
      tAlongWall: bestT,
      sideSign: bestSideSign,
    );
  }

  static ({Vec2 position, double rotationDeg, double tAlongWall})
      reprojectElectricalOnWall({
    required WallGeo host,
    required double tAlongWall,
    required int sideSign,
    double faceOffsetCm = defaultFaceOffsetCm,
  }) {
    final wallVec = host.end - host.start;
    final wallLen = wallVec.length;
    if (wallLen < 1e-4) {
      return (position: host.start, rotationDeg: 0.0, tAlongWall: 0.5);
    }
    final u = wallVec / wallLen;
    final norm = u.perp;
    final minMarginT = math.min(0.45, math.min(6.0, wallLen / 2.0) / wallLen);
    final clampedT = tAlongWall.clamp(minMarginT, 1.0 - minMarginT);
    final proj = host.start + wallVec * clampedT;
    final sign = sideSign >= 0 ? 1 : -1;
    final halfSide = sign > 0 ? host.halfSideACm : host.halfSideBCm;
    final pos = proj + norm * (sign * (halfSide + faceOffsetCm));
    double ang = math.atan2(u.y, u.x) * 180.0 / math.pi;
    if (sign < 0) {
      ang = (ang + 180.0) % 360.0;
    }
    return (position: pos, rotationDeg: ang, tAlongWall: clampedT);
  }

  static ElectricalWallBindingResult? getElectricalWallBinding(
    ElectricalGeo item,
    List<WallGeo> walls,
    double canvasScale,
  ) {
    if (item.isLight) return null;

    WallGeo? nearestW;
    Vec2? nearestProj;

    if (item.hostWallId != null) {
      for (final w in walls) {
        if (w.id == item.hostWallId) {
          nearestW = w;
          nearestProj = SegmentOps.projectPointOnSegment(item.position, w.start, w.end);
          break;
        }
      }
    }

    if (nearestW == null || nearestProj == null) {
      double minD = double.infinity;
      for (final w in walls) {
        final p = SegmentOps.projectPointOnSegment(item.position, w.start, w.end);
        final d = (item.position - p).length;
        if (d < minD) {
          minD = d;
          nearestW = w;
          nearestProj = p;
        }
      }
    }

    if (nearestW == null || nearestProj == null) return null;

    final wallVec = nearestW.end - nearestW.start;
    final wallLen = wallVec.length;
    if (wallLen < 0.1) return null;
    final u = wallVec / wallLen;
    final norm = u.perp;
    final toPos = item.position - nearestProj;
    final double side = item.hostWallId == nearestW.id
        ? (item.sideSign >= 0 ? 1.0 : -1.0)
        : (toPos.dot(norm) >= 0 ? 1.0 : -1.0);
    final roomDir = norm * side;
    final halfThick =
        side >= 0 ? nearestW.halfSideACm : nearestW.halfSideBCm;

    final dStart = (nearestProj - nearestW.start).length;
    final dEnd = (nearestProj - nearestW.end).length;
    final bool fromStart = dStart <= dEnd;
    final cornerCenter = fromStart ? nearestW.start : nearestW.end;
    final distCm = fromStart ? dStart : dEnd;

    final double r = defaultFaceOffsetCm / canvasScale.clamp(0.6, 2.0);
    final cornerFace = cornerCenter + roomDir * halfThick;
    final socketFace = nearestProj + roomDir * halfThick;
    final dimOffset = roomDir * (r + 18.0 / canvasScale);
    final dimP1 = cornerFace + dimOffset;
    final dimP2 = socketFace + dimOffset;
    final midPt = Vec2((dimP1.x + dimP2.x) / 2.0, (dimP1.y + dimP2.y) / 2.0);

    return ElectricalWallBindingResult(
      wall: nearestW,
      proj: nearestProj,
      distCm: distCm,
      fromStart: fromStart,
      badgeCenter: midPt,
      wallLenCm: wallLen,
      roomDir: roomDir,
      side: side,
    );
  }

  static List<({WallGeo wall, Vec2 proj, double distCm})>
      findNearestWallsForLightOnWalls(
    Vec2 lightPos,
    List<WallGeo> walls,
  ) {
    final list = <({WallGeo wall, Vec2 proj, double distCm})>[];
    for (final w in walls) {
      final p = SegmentOps.projectPointOnSegment(lightPos, w.start, w.end);
      final d = (lightPos - p).length;
      final distToFace = math.max(0.0, d - w.thicknessCm / 2.0);
      list.add((wall: w, proj: p, distCm: distToFace));
    }
    list.sort((a, b) => a.distCm.compareTo(b.distCm));
    if (list.length <= 1) return list;

    final first = list.first;
    final firstDir = first.wall.end - first.wall.start;
    final firstLen = firstDir.length;
    final u1 = firstLen > 0.001 ? firstDir / firstLen : const Vec2(1.0, 0.0);

    ({WallGeo wall, Vec2 proj, double distCm})? second;
    for (int i = 1; i < list.length; i++) {
      final wDir = list[i].wall.end - list[i].wall.start;
      final wLen = wDir.length;
      if (wLen > 0.001) {
        final u2 = wDir / wLen;
        if (u1.dot(u2).abs() < 0.8) {
          second = list[i];
          break;
        }
      }
    }
    second ??= list[1];
    return [first, second];
  }
}
