import 'dart:math' as math;
import 'geo_dtos.dart';
import 'segment_ops.dart';
import 'vec2.dart';

class FurnitureWallDistances {
  WallGeo? leftWall;
  double? leftDistM;
  Vec2? leftWallPt;

  WallGeo? rightWall;
  double? rightDistM;
  Vec2? rightWallPt;

  WallGeo? topWall;
  double? topDistM;
  Vec2? topWallPt;

  WallGeo? bottomWall;
  double? bottomDistM;
  Vec2? bottomWallPt;

  final double halfExtentXCm;
  final double halfExtentYCm;

  FurnitureWallDistances({
    required this.halfExtentXCm,
    required this.halfExtentYCm,
  });
}

abstract final class ClearanceOps {
  /// Computes rotation-aware orthogonal clearances from a furniture OBB
  /// (`widthMeters` x `depthMeters` rotated by `rotationDeg`) to surrounding walls,
  /// accounting for side-specific wall thickness and finishing layers.
  static FurnitureWallDistances computeFurnitureWallDistances(
    FurnitureGeo obj,
    List<WallGeo> walls,
  ) {
    final double halfW = (obj.widthMeters * 100.0) / 2.0;
    final double halfD = (obj.depthMeters * 100.0) / 2.0;
    final double rad = obj.rotationDeg * math.pi / 180.0;
    final double c = math.cos(rad).abs();
    final double s = math.sin(rad).abs();

    final double extX = halfW * c + halfD * s;
    final double extY = halfW * s + halfD * c;

    final res = FurnitureWallDistances(
      halfExtentXCm: extX,
      halfExtentYCm: extY,
    );
    final pos = obj.position;

    for (final w in walls) {
      final wVec = w.end - w.start;
      final wLen = wVec.length;
      if (wLen < 1.0) continue;
      final u = wVec / wLen;
      final norm = u.perp;

      final proj = SegmentOps.projectPointOnSegment(pos, w.start, w.end);
      final dx = proj.x - pos.x;
      final dy = proj.y - pos.y;

      final toObj = pos - proj;
      final wallFaceOffset = toObj.dot(norm) >= 0 ? w.halfSideACm : w.halfSideBCm;

      if ((w.start.x - w.end.x).abs() < (w.start.y - w.end.y).abs()) {
        final minY = math.min(w.start.y, w.end.y) - 40.0;
        final maxY = math.max(w.start.y, w.end.y) + 40.0;
        if (pos.y >= minY && pos.y <= maxY) {
          if (dx < 0) {
            final clearPx = (-dx) - extX - wallFaceOffset;
            if (clearPx >= 0 &&
                (res.leftDistM == null || clearPx / 100.0 < res.leftDistM!)) {
              res.leftDistM = clearPx / 100.0;
              res.leftWall = w;
              res.leftWallPt = Vec2(proj.x + wallFaceOffset, pos.y);
            }
          } else {
            final clearPx = dx - extX - wallFaceOffset;
            if (clearPx >= 0 &&
                (res.rightDistM == null || clearPx / 100.0 < res.rightDistM!)) {
              res.rightDistM = clearPx / 100.0;
              res.rightWall = w;
              res.rightWallPt = Vec2(proj.x - wallFaceOffset, pos.y);
            }
          }
        }
      } else {
        final minX = math.min(w.start.x, w.end.x) - 40.0;
        final maxX = math.max(w.start.x, w.end.x) + 40.0;
        if (pos.x >= minX && pos.x <= maxX) {
          if (dy < 0) {
            final clearPx = (-dy) - extY - wallFaceOffset;
            if (clearPx >= 0 &&
                (res.topDistM == null || clearPx / 100.0 < res.topDistM!)) {
              res.topDistM = clearPx / 100.0;
              res.topWall = w;
              res.topWallPt = Vec2(pos.x, proj.y + wallFaceOffset);
            }
          } else {
            final clearPx = dy - extY - wallFaceOffset;
            if (clearPx >= 0 &&
                (res.bottomDistM == null || clearPx / 100.0 < res.bottomDistM!)) {
              res.bottomDistM = clearPx / 100.0;
              res.bottomWall = w;
              res.bottomWallPt = Vec2(pos.x, proj.y - wallFaceOffset);
            }
          }
        }
      }
    }
    return res;
  }
}
