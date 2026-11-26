import 'dart:math' as math;
import 'geo_dtos.dart';
import 'segment_ops.dart';
import 'vec2.dart';

class SnapConfig {
  final bool snapToGrid;
  final double gridStepCm;
  final bool snapToEndpoints;
  final bool snapToWallLines;
  final bool snapToWallFaces;
  final bool snapToMidpoints;
  final bool snapAlignmentLines;
  final bool snapOrtho90;

  const SnapConfig({
    this.snapToGrid = true,
    this.gridStepCm = 5.0,
    this.snapToEndpoints = true,
    this.snapToWallLines = true,
    this.snapToWallFaces = true,
    this.snapToMidpoints = true,
    this.snapAlignmentLines = true,
    this.snapOrtho90 = true,
  });
}

class SnapGuideLine {
  final Vec2 from;
  final Vec2 to;
  final String label;

  const SnapGuideLine(this.from, this.to, {this.label = ''});
}

class SnapResult {
  final Vec2 point;
  final Vec2? highlight;
  final List<SnapGuideLine> guides;

  const SnapResult({
    required this.point,
    this.highlight,
    this.guides = const [],
  });
}

abstract final class SnappingEngine {
  static bool _isWallIgnored(
    WallGeo wall,
    Vec2? ignorePoint,
    Set<String> ignoreWallIds,
  ) {
    if (ignoreWallIds.contains(wall.id)) return true;
    if (ignorePoint != null &&
        ((wall.start - ignorePoint).length < 2.0 ||
            (wall.end - ignorePoint).length < 2.0)) {
      return true;
    }
    return false;
  }

  static SnapResult snapPoint(
    Vec2 rawWorld, {
    required SnapConfig config,
    required double canvasScale,
    required List<WallGeo> walls,
    List<OpeningGeo> openings = const [],
    List<ElectricalGeo> electrical = const [],
    bool showElectrical = true,
    Vec2? referenceStart,
    Vec2? ignorePoint,
    Set<String> ignoreWallIds = const {},
    bool allowOrtho = true,
    bool allowWallFaces = false,
    bool preferWallFaces = false,
  }) {
    final double safeScale = canvasScale.clamp(0.1, 10.0);
    final double snapRadius = 26.0 / safeScale;
    final double alignRadius = 15.0 / safeScale;
    final guides = <SnapGuideLine>[];

    // =========================================================================
    // 1. WALL FACES & FINISH CORNERS (Tape Measure / explicit wall-face mode)
    // =========================================================================
    final bool runWallFaces =
        preferWallFaces || (allowWallFaces && config.snapToWallFaces);
    if (runWallFaces) {
      final faceCorners = <({Vec2 pt, String label})>[];
      final faceSegments =
          <({Vec2 start, Vec2 end, WallGeo wall, String label})>[];

      for (int i = 0; i < walls.length; i++) {
        final w = walls[i];
        if (_isWallIgnored(w, ignorePoint, ignoreWallIds)) continue;

        final wVec = w.end - w.start;
        final wLen = wVec.length;
        if (wLen < 1.0) continue;
        final dir = wVec / wLen;
        final norm = dir.perp;
        final halfA = w.halfSideACm;
        final halfB = w.halfSideBCm;

        final faStart = w.start + norm * halfA;
        final faEnd = w.end + norm * halfA;
        final fbStart = w.start - norm * halfB;
        final fbEnd = w.end - norm * halfB;

        faceSegments.add((start: faStart, end: faEnd, wall: w, label: 'Грань стены'));
        faceSegments.add((start: fbStart, end: fbEnd, wall: w, label: 'Грань стены'));

        faceCorners.add((pt: faStart, label: 'Край стены'));
        faceCorners.add((pt: faEnd, label: 'Край стены'));
        faceCorners.add((pt: fbStart, label: 'Край стены'));
        faceCorners.add((pt: fbEnd, label: 'Край стены'));

        for (int j = i + 1; j < walls.length; j++) {
          final w2 = walls[j];
          if (_isWallIgnored(w2, ignorePoint, ignoreWallIds)) continue;
          final w2Vec = w2.end - w2.start;
          final w2Len = w2Vec.length;
          if (w2Len < 1.0) continue;
          final dir2 = w2Vec / w2Len;
          final norm2 = dir2.perp;
          final w2FaStart = w2.start + norm2 * w2.halfSideACm;
          final w2FbStart = w2.start - norm2 * w2.halfSideBCm;

          for (final c1 in [w.start, w.end]) {
            for (final c2 in [w2.start, w2.end]) {
              if ((c1 - c2).length <=
                  math.max(
                    30.0,
                    w.totalEffectiveThicknessCm + w2.totalEffectiveThicknessCm,
                  )) {
                final junction = Vec2((c1.x + c2.x) / 2.0, (c1.y + c2.y) / 2.0);
                final maxDist =
                    (w.totalEffectiveThicknessCm + w2.totalEffectiveThicknessCm) *
                        1.5;
                for (final f1 in [(faStart, dir), (fbStart, dir)]) {
                  for (final f2 in [(w2FaStart, dir2), (w2FbStart, dir2)]) {
                    final inter = SegmentOps.intersectInfiniteLines(
                      f1.$1,
                      f1.$2,
                      f2.$1,
                      f2.$2,
                      eps: 1e-4,
                    );
                    if (inter != null && (inter - junction).length <= maxDist) {
                      faceCorners.add((pt: inter, label: 'Угол стены'));
                    }
                  }
                }
              }
            }
          }
        }
      }

      for (final op in openings) {
        WallGeo? host;
        if (op.hostWallId != null) {
          for (final w in walls) {
            if (w.id == op.hostWallId) {
              host = w;
              break;
            }
          }
        }
        host ??= () {
          for (final w in walls) {
            if (SegmentOps.distanceToSegment(op.position, w.start, w.end) <=
                w.thicknessCm) {
              return w;
            }
          }
          return null;
        }();
        if (host != null && !_isWallIgnored(host, ignorePoint, ignoreWallIds)) {
          final hVec = host.end - host.start;
          final hLen = hVec.length;
          if (hLen > 1.0) {
            final hDir = hVec / hLen;
            final hNorm = hDir.perp;
            final halfA = host.halfSideACm;
            final halfB = host.halfSideBCm;
            final halfW = (op.widthMeters * 100.0) / 2.0;

            faceCorners.add((
              pt: (op.position - hDir * halfW) + hNorm * halfA,
              label: 'Откос проема',
            ));
            faceCorners.add((
              pt: (op.position + hDir * halfW) + hNorm * halfA,
              label: 'Откос проема',
            ));
            faceCorners.add((
              pt: (op.position - hDir * halfW) - hNorm * halfB,
              label: 'Откос проема',
            ));
            faceCorners.add((
              pt: (op.position + hDir * halfW) - hNorm * halfB,
              label: 'Откос проема',
            ));
          }
        }
      }

      if (showElectrical) {
        for (final item in electrical) {
          faceCorners.add((pt: item.position, label: 'Электрика'));
        }
      }

      // 1.1 Corner / jamb / electrical point hit
      ({Vec2 pt, String label})? bestCorner;
      double minCornerDist = snapRadius;
      for (final fc in faceCorners) {
        if (ignorePoint != null && (fc.pt - ignorePoint).length < 2.0) continue;
        final d = (fc.pt - rawWorld).length;
        if (d < minCornerDist) {
          minCornerDist = d;
          bestCorner = fc;
        }
      }
      if (bestCorner != null) {
        return SnapResult(
          point: bestCorner.pt,
          highlight: bestCorner.pt,
          guides: [
            SnapGuideLine(bestCorner.pt, bestCorner.pt, label: bestCorner.label),
          ],
        );
      }

      // 1.2 Closest perpendicular projection from referenceStart to any wall face
      if (allowOrtho && config.snapOrtho90 && referenceStart != null) {
        Vec2? bestOrthoPt;
        double bestOrthoDist = snapRadius * 1.25;
        for (final seg in faceSegments) {
          final segVec = seg.end - seg.start;
          final segLen = segVec.length;
          if (segLen < 1.0) continue;
          final segDir = segVec / segLen;
          final t = (referenceStart - seg.start).dot(segDir);
          if (t >= -10.0 && t <= segLen + 10.0) {
            final orthoPt = seg.start + segDir * t;
            final d = (rawWorld - orthoPt).length;
            if (d < bestOrthoDist) {
              bestOrthoDist = d;
              bestOrthoPt = orthoPt;
            }
          }
        }
        if (bestOrthoPt != null) {
          return SnapResult(
            point: bestOrthoPt,
            highlight: bestOrthoPt,
            guides: [
              SnapGuideLine(referenceStart, bestOrthoPt, label: '90° к грани'),
            ],
          );
        }
      }

      // 1.3 Closest longitudinal projection onto wall face
      Vec2? bestFaceProj;
      String bestFaceLabel = 'Грань стены';
      Vec2? bestFaceStart;
      Vec2? bestFaceEnd;
      double minFaceDist = snapRadius * 0.95;

      for (final seg in faceSegments) {
        final proj =
            SegmentOps.projectPointOnSegment(rawWorld, seg.start, seg.end);
        final d = (rawWorld - proj).length;
        if (d < minFaceDist) {
          minFaceDist = d;
          bestFaceProj = proj;
          bestFaceLabel = seg.label;
          bestFaceStart = seg.start;
          bestFaceEnd = seg.end;
        }
      }
      if (bestFaceProj != null) {
        return SnapResult(
          point: bestFaceProj,
          highlight: bestFaceProj,
          guides: [
            SnapGuideLine(bestFaceStart!, bestFaceEnd!, label: bestFaceLabel),
          ],
        );
      }
    }

    // =========================================================================
    // 2. STANDARD CAD SNAPS (Endpoints, Midpoints, Ortho, Alignment, Lines, Grid)
    // =========================================================================
    if (!preferWallFaces) {
      Vec2? bestEndpoint;
      double minEndDist = snapRadius;
      if (config.snapToEndpoints) {
        for (final wall in walls) {
          if (_isWallIgnored(wall, ignorePoint, ignoreWallIds)) continue;
          for (final corner in [wall.start, wall.end]) {
            if (ignorePoint != null && (corner - ignorePoint).length < 2.0) {
              continue;
            }
            final d = (corner - rawWorld).length;
            if (d < minEndDist) {
              minEndDist = d;
              bestEndpoint = corner;
            }
          }
        }
      }

      Vec2? bestMid;
      WallGeo? bestMidWall;
      double minMidDist = snapRadius * 0.85;
      if (config.snapToMidpoints) {
        for (final wall in walls) {
          if (_isWallIgnored(wall, ignorePoint, ignoreWallIds)) continue;
          final mid = Vec2(
            (wall.start.x + wall.end.x) / 2.0,
            (wall.start.y + wall.end.y) / 2.0,
          );
          final d = (mid - rawWorld).length;
          if (d < minMidDist) {
            minMidDist = d;
            bestMid = mid;
            bestMidWall = wall;
          }
        }
      }

      if (bestMid != null &&
          (bestEndpoint == null || minMidDist < minEndDist)) {
        return SnapResult(
          point: bestMid,
          highlight: bestMid,
          guides: [
            SnapGuideLine(bestMidWall!.start, bestMidWall.end, label: 'Середина'),
          ],
        );
      }
      if (bestEndpoint != null) {
        return SnapResult(
          point: bestEndpoint,
          highlight: bestEndpoint,
        );
      }
    }

    double x = rawWorld.x;
    double y = rawWorld.y;
    bool snappedX = false;
    bool snappedY = false;

    if (allowOrtho && config.snapOrtho90 && referenceStart != null) {
      final dx = x - referenceStart.x;
      final dy = y - referenceStart.y;
      final bool matchX = dx.abs() < alignRadius;
      final bool matchY = dy.abs() < alignRadius;
      final bool blockCollapse = ignorePoint != null &&
          ((referenceStart - ignorePoint).length < 2.0 ||
              (Vec2(
                        matchX ? referenceStart.x : x,
                        matchY ? referenceStart.y : y,
                      ) -
                      ignorePoint)
                  .length <
                  5.0);
      if (matchX && matchY && blockCollapse) {
        if (dx.abs() < dy.abs()) {
          x = referenceStart.x;
          snappedX = true;
          guides.add(SnapGuideLine(referenceStart, Vec2(x, y), label: '90°'));
        } else {
          y = referenceStart.y;
          snappedY = true;
          guides.add(SnapGuideLine(referenceStart, Vec2(x, y), label: '0°'));
        }
      } else {
        if (matchX) {
          x = referenceStart.x;
          snappedX = true;
          guides.add(SnapGuideLine(referenceStart, Vec2(x, y), label: '90°'));
        }
        if (matchY) {
          y = referenceStart.y;
          snappedY = true;
          guides.add(SnapGuideLine(referenceStart, Vec2(x, y), label: '0°'));
        }
      }
    }

    if (config.snapAlignmentLines) {
      for (final wall in walls) {
        if (_isWallIgnored(wall, ignorePoint, ignoreWallIds)) continue;
        for (final corner in [wall.start, wall.end]) {
          if (ignorePoint != null && (corner - ignorePoint).length < 2.0) {
            continue;
          }
          if (!snappedX && (x - corner.x).abs() < alignRadius) {
            if (ignorePoint == null ||
                (Vec2(corner.x, y) - ignorePoint).length >= 5.0) {
              x = corner.x;
              snappedX = true;
              guides.add(SnapGuideLine(corner, Vec2(x, y)));
            }
          }
          if (!snappedY && (y - corner.y).abs() < alignRadius) {
            if (ignorePoint == null ||
                (Vec2(x, corner.y) - ignorePoint).length >= 5.0) {
              y = corner.y;
              snappedY = true;
              guides.add(SnapGuideLine(corner, Vec2(x, y)));
            }
          }
        }
      }
    }

    // Wall-line snap respects locked Ortho/Alignment axes so 0°/90° is never overwritten.
    if (!preferWallFaces && config.snapToWallLines && !(snappedX && snappedY)) {
      WallGeo? hitWall;
      Vec2? hitProj;
      double bestWallDist = snapRadius * 0.85;
      final candidatePt = Vec2(x, y);

      for (final wall in walls) {
        if (_isWallIgnored(wall, ignorePoint, ignoreWallIds)) continue;

        if (snappedX) {
          // Intersect vertical line x = lockedX with wall segment
          final dx = wall.end.x - wall.start.x;
          if (dx.abs() > 1e-4) {
            final t = (x - wall.start.x) / dx;
            if (t >= 0.0 && t <= 1.0) {
              final iy = wall.start.y + t * (wall.end.y - wall.start.y);
              final d = (y - iy).abs();
              if (d < bestWallDist) {
                bestWallDist = d;
                hitWall = wall;
                hitProj = Vec2(x, iy);
              }
            }
          }
        } else if (snappedY) {
          // Intersect horizontal line y = lockedY with wall segment
          final dy = wall.end.y - wall.start.y;
          if (dy.abs() > 1e-4) {
            final t = (y - wall.start.y) / dy;
            if (t >= 0.0 && t <= 1.0) {
              final ix = wall.start.x + t * (wall.end.x - wall.start.x);
              final d = (x - ix).abs();
              if (d < bestWallDist) {
                bestWallDist = d;
                hitWall = wall;
                hitProj = Vec2(ix, y);
              }
            }
          }
        } else {
          final proj =
              SegmentOps.projectPointOnSegment(candidatePt, wall.start, wall.end);
          final d = (candidatePt - proj).length;
          if (d < bestWallDist) {
            bestWallDist = d;
            hitWall = wall;
            hitProj = proj;
          }
        }
      }

      if (hitWall != null && hitProj != null) {
        guides.add(SnapGuideLine(hitWall.start, hitWall.end));
        return SnapResult(
          point: hitProj,
          highlight: hitProj,
          guides: guides,
        );
      }
    }

    if (config.snapToGrid && config.gridStepCm > 0) {
      final step = config.gridStepCm;
      x = snappedX ? x : (x / step).round() * step;
      y = snappedY ? y : (y / step).round() * step;
    }

    final result = Vec2(x, y);
    return SnapResult(
      point: result,
      highlight: (snappedX || snappedY) ? result : null,
      guides: guides,
    );
  }
}
