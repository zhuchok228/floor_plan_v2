import 'dart:math' as math;

import '../../core/geometry/polygon_ops.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/vec2.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/tile_layout_config.dart';
import 'tile_models.dart';

class _ConvexRegion {
  final List<Vec2> poly;
  final Rect2 bounds;

  _ConvexRegion(this.poly) : bounds = _computeBounds(poly);

  static Rect2 _computeBounds(List<Vec2> pts) {
    double minX = pts.first.x;
    double maxX = pts.first.x;
    double minY = pts.first.y;
    double maxY = pts.first.y;
    for (int i = 1; i < pts.length; i++) {
      final p = pts[i];
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }
    return Rect2(minX, minY, maxX, maxY);
  }
}

abstract final class TileLayoutCalculator {
  static const int _maxCollectGridCells = 400000;

  static TileCalculationReport calculate(
    List<Vec2> polygon,
    TileLayoutConfig config, {
    List<List<Vec2>> holes = const [],
    Rect2? viewportBoundsCm,
    int outerCornersCount = 0,
    double wallHeightM = 2.70,
    double skirtingPerimeterM = 0.0,
    bool isFloorMode = true,
    bool collectPieces = true,
  }) {
    final cleanOuter = _cleanPolygon(polygon);
    final wMm = config.tileWidthMm.clamp(10.0, 5000.0);
    final hMm = config.tileHeightMm.clamp(10.0, 5000.0);
    final singleTileAreaSqM = (wMm / 1000.0) * (hMm / 1000.0);

    if (cleanOuter.length < 3) {
      return _emptyReport(
        config: config,
        singleTileAreaSqM: singleTileAreaSqM > 1e-6 ? singleTileAreaSqM : 0.36,
      );
    }

    final roomBox = _computeBounds(cleanOuter);
    final roomAreaSqM = PolygonOps.areaSqM(cleanOuter);

    final cleanHoles = <List<Vec2>>[];
    final holeBoxes = <Rect2>[];
    final holeConvexLists = <List<_ConvexRegion>>[];
    for (final h in holes) {
      final ch = _cleanPolygon(h);
      if (ch.length >= 3 && PolygonOps.polygonAreaCm2(ch) > 1e-3) {
        cleanHoles.add(ch);
        holeBoxes.add(_computeBounds(ch));
        holeConvexLists.add(_decomposeToConvex(ch));
      }
    }

    final netSurfaceAreaSqM =
        PolygonOps.areaSqMWithHoles(cleanOuter, cleanHoles);
    final holesAreaSqM = math.max(0.0, roomAreaSqM - netSurfaceAreaSqM);

    final tileWCm = math.max(0.5, wMm / 10.0);
    final tileHCm = math.max(0.5, hMm / 10.0);
    final jointCm = math.max(0.0, config.jointWidthMm / 10.0);
    final stepX = math.max(0.5, tileWCm + jointCm);
    final stepY = math.max(0.5, tileHCm + jointCm);

    final anchor = _computeAnchor(roomBox, config);
    final double thetaDeg;
    if (config.pattern == TilePattern.diagonal ||
        config.pattern == TilePattern.herringbone) {
      thetaDeg = config.rotationDeg + 45.0;
    } else {
      thetaDeg = config.rotationDeg;
    }
    final theta = thetaDeg * math.pi / 180.0;
    final uAxis = Vec2(math.cos(theta), math.sin(theta));
    final vAxis = Vec2(-math.sin(theta), math.cos(theta));

    double uMin = double.infinity;
    double uMax = -double.infinity;
    double vMin = double.infinity;
    double vMax = -double.infinity;
    for (final p in cleanOuter) {
      final rel = p - anchor;
      final u = rel.dot(uAxis);
      final v = rel.dot(vAxis);
      if (u < uMin) uMin = u;
      if (u > uMax) uMax = u;
      if (v < vMin) vMin = v;
      if (v > vMax) vMax = v;
    }

    final margin = math.max(tileWCm, tileHCm) * 2.0 + jointCm;
    uMin -= margin;
    uMax += margin;
    vMin -= margin;
    vMax += margin;

    final isOuterConvex = _isConvex(cleanOuter);
    final outerConvexRegions =
        isOuterConvex ? [_ConvexRegion(cleanOuter)] : _decomposeToConvex(cleanOuter);

    final singleTileAreaCm2 = tileWCm * tileHCm;
    final bool hasHoles = cleanHoles.isNotEmpty;

    final estimatedCells = ((uMax - uMin) / stepX).ceil() *
        ((vMax - vMin) / stepY).ceil();
    final bool shouldCollect =
        collectPieces && (viewportBoundsCm != null || estimatedCells <= _maxCollectGridCells);

    final pieces = <PlacedTilePiece>[];
    int pieceId = 1;
    int totalCalculatedTiles = 0;
    int fullCount = 0;
    int largeCount = 0;
    int smallCount = 0;
    int critCount = 0;
    double coveredAreaCm2 = 0.0;

    Vec2 toWorld(double u, double v) => anchor + uAxis * u + vAxis * v;

    bool tileBoxIntersectsOuterEdge(Rect2 box) {
      for (int i = 0; i < cleanOuter.length; i++) {
        final a = cleanOuter[i];
        final b = cleanOuter[(i + 1) % cleanOuter.length];
        if (SegmentOps.segmentIntersectsRect(a, b, box)) {
          return true;
        }
      }
      return false;
    }

    void processQuad({
      required int col,
      required int row,
      required int subIndex,
      required Vec2 q0,
      required Vec2 q1,
      required Vec2 q2,
      required Vec2 q3,
      required double pieceRotDeg,
      required Vec2 pieceU,
      required Vec2 pieceV,
    }) {
      final w0 = toWorld(q0.x, q0.y);
      final w1 = toWorld(q1.x, q1.y);
      final w2 = toWorld(q2.x, q2.y);
      final w3 = toWorld(q3.x, q3.y);

      final tMinX = math.min(math.min(w0.x, w1.x), math.min(w2.x, w3.x));
      final tMaxX = math.max(math.max(w0.x, w1.x), math.max(w2.x, w3.x));
      final tMinY = math.min(math.min(w0.y, w1.y), math.min(w2.y, w3.y));
      final tMaxY = math.max(math.max(w0.y, w1.y), math.max(w2.y, w3.y));
      final tileBox = Rect2(tMinX, tMinY, tMaxX, tMaxY);

      if (!tileBox.overlaps(roomBox)) return;

      bool overlapsAnyHole = false;
      if (hasHoles) {
        for (int hi = 0; hi < holeBoxes.length; hi++) {
          if (tileBox.overlaps(holeBoxes[hi])) {
            overlapsAnyHole = true;
            break;
          }
        }
      }

      // Fast-path interior acceptance: avoids clipping for interior tiles.
      if (!overlapsAnyHole &&
          PolygonOps.pointInRing(w0, cleanOuter) &&
          PolygonOps.pointInRing(w1, cleanOuter) &&
          PolygonOps.pointInRing(w2, cleanOuter) &&
          PolygonOps.pointInRing(w3, cleanOuter) &&
          (isOuterConvex || !tileBoxIntersectsOuterEdge(tileBox))) {
        totalCalculatedTiles++;
        fullCount++;
        coveredAreaCm2 += singleTileAreaCm2;

        if (shouldCollect &&
            (viewportBoundsCm == null || tileBox.overlaps(viewportBoundsCm))) {
          pieces.add(
            PlacedTilePiece(
              id: pieceId++,
              col: col,
              row: row,
              subIndex: subIndex,
              polygon: [w0, w1, w2, w3],
              unclippedQuad: [w0, w1, w2, w3],
              bounds: tileBox,
              cutType: TileCutType.full,
              areaSqM: singleTileAreaSqM,
              fillRatio: 1.0,
              clippedWidthCm: tileWCm,
              clippedHeightCm: tileHCm,
              minStripThicknessCm: math.min(tileWCm, tileHCm),
              rotationDeg: pieceRotDeg,
            ),
          );
        }
        return;
      }

      // Boundary or hole-crossing tile: Sutherland-Hodgman against outer triangles
      final worldQuad = [w0, w1, w2, w3];
      var clippedSubPolys = <List<Vec2>>[];
      for (final reg in outerConvexRegions) {
        if (!tileBox.overlaps(reg.bounds)) continue;
        final clipped = PolygonOps.clipPolygon(worldQuad, reg.poly);
        if (clipped.length >= 3 && PolygonOps.polygonAreaCm2(clipped) > 1e-3) {
          clippedSubPolys.add(clipped);
        }
      }

      if (clippedSubPolys.isEmpty) return;

      if (overlapsAnyHole) {
        for (int hi = 0; hi < holeBoxes.length; hi++) {
          if (!tileBox.overlaps(holeBoxes[hi])) continue;
          for (final holeConvex in holeConvexLists[hi]) {
            if (!tileBox.overlaps(holeConvex.bounds)) continue;
            final nextSubs = <List<Vec2>>[];
            for (final sub in clippedSubPolys) {
              _subtractConvex(sub, holeConvex.poly, nextSubs);
            }
            clippedSubPolys = nextSubs;
            if (clippedSubPolys.isEmpty) break;
          }
          if (clippedSubPolys.isEmpty) break;
        }
      }

      if (clippedSubPolys.isEmpty) return;

      double clippedAreaCm2 = 0.0;
      for (final sp in clippedSubPolys) {
        clippedAreaCm2 += PolygonOps.polygonAreaCm2(sp);
      }
      if (clippedAreaCm2 < 0.05) return;

      totalCalculatedTiles++;
      coveredAreaCm2 += clippedAreaCm2;

      double minU = double.infinity;
      double maxU = -double.infinity;
      double minV = double.infinity;
      double maxV = -double.infinity;
      double cMinX = double.infinity;
      double cMaxX = -double.infinity;
      double cMinY = double.infinity;
      double cMaxY = -double.infinity;
      double minStrip = double.infinity;

      for (final sp in clippedSubPolys) {
        for (final pt in sp) {
          final pu = pt.dot(pieceU);
          final pv = pt.dot(pieceV);
          if (pu < minU) minU = pu;
          if (pu > maxU) maxU = pu;
          if (pv < minV) minV = pv;
          if (pv > maxV) maxV = pv;
          if (pt.x < cMinX) cMinX = pt.x;
          if (pt.x > cMaxX) cMaxX = pt.x;
          if (pt.y < cMinY) cMinY = pt.y;
          if (pt.y > cMaxY) cMaxY = pt.y;
        }
        final cal = _minCaliperWidthCm(sp);
        if (cal < minStrip) minStrip = cal;
      }

      final clippedW = math.max(0.0, maxU - minU);
      final clippedH = math.max(0.0, maxV - minV);
      final fillRatio = (clippedAreaCm2 / singleTileAreaCm2).clamp(0.0, 1.0);

      final TileCutType cutType;
      if (fillRatio >= 0.995) {
        cutType = TileCutType.full;
        fullCount++;
      } else if (clippedW < 5.0 ||
          clippedH < 5.0 ||
          minStrip < 5.0 ||
          fillRatio < 0.08) {
        cutType = TileCutType.critical;
        critCount++;
      } else if (fillRatio >= 0.50) {
        cutType = TileCutType.large;
        largeCount++;
      } else {
        cutType = TileCutType.small;
        smallCount++;
      }

      if (shouldCollect &&
          (viewportBoundsCm == null || tileBox.overlaps(viewportBoundsCm))) {
        final primaryPoly = clippedSubPolys.first;
        pieces.add(
          PlacedTilePiece(
            id: pieceId++,
            col: col,
            row: row,
            subIndex: subIndex,
            polygon: primaryPoly,
            subPolygons: clippedSubPolys.length > 1 ? clippedSubPolys : const [],
            unclippedQuad: worldQuad,
            bounds: Rect2(cMinX, cMinY, cMaxX, cMaxY),
            cutType: cutType,
            areaSqM: clippedAreaCm2 / 10000.0,
            fillRatio: fillRatio,
            clippedWidthCm: clippedW,
            clippedHeightCm: clippedH,
            minStripThicknessCm: minStrip.isFinite ? minStrip : math.min(clippedW, clippedH),
            rotationDeg: pieceRotDeg,
          ),
        );
      }
    }

    // Generate pattern quads in local (u, v) frame
    final centerShiftU =
        config.originAlignment == TileOriginAlignment.center ? -tileWCm / 2.0 : 0.0;
    final centerShiftV =
        config.originAlignment == TileOriginAlignment.center ? -tileHCm / 2.0 : 0.0;

    switch (config.pattern) {
      case TilePattern.straight:
      case TilePattern.diagonal:
        final cMin = (uMin / stepX).floor() - 1;
        final cMax = (uMax / stepX).ceil() + 1;
        final rMin = (vMin / stepY).floor() - 1;
        final rMax = (vMax / stepY).ceil() + 1;
        for (int r = rMin; r <= rMax; r++) {
          final v = r * stepY + centerShiftV;
          for (int c = cMin; c <= cMax; c++) {
            final u = c * stepX + centerShiftU;
            processQuad(
              col: c,
              row: r,
              subIndex: 0,
              q0: Vec2(u, v),
              q1: Vec2(u + tileWCm, v),
              q2: Vec2(u + tileWCm, v + tileHCm),
              q3: Vec2(u, v + tileHCm),
              pieceRotDeg: thetaDeg,
              pieceU: uAxis,
              pieceV: vAxis,
            );
          }
        }
        break;

      case TilePattern.brickHalf:
      case TilePattern.brickThird:
        final cMin = (uMin / stepX).floor() - 2;
        final cMax = (uMax / stepX).ceil() + 2;
        final rMin = (vMin / stepY).floor() - 1;
        final rMax = (vMax / stepY).ceil() + 1;
        for (int r = rMin; r <= rMax; r++) {
          final double rowShift = config.pattern == TilePattern.brickHalf
              ? ((r % 2 == 1) ? 0.5 * stepX : 0.0)
              : ((r % 3) * (stepX / 3.0));
          final v = r * stepY + centerShiftV;
          for (int c = cMin; c <= cMax; c++) {
            final u = c * stepX + rowShift + centerShiftU;
            processQuad(
              col: c,
              row: r,
              subIndex: 0,
              q0: Vec2(u, v),
              q1: Vec2(u + tileWCm, v),
              q2: Vec2(u + tileWCm, v + tileHCm),
              q3: Vec2(u, v + tileHCm),
              pieceRotDeg: thetaDeg,
              pieceU: uAxis,
              pieceV: vAxis,
            );
          }
        }
        break;

      case TilePattern.herringbone:
        final L = math.max(tileWCm, tileHCm);
        final S = math.min(tileWCm, tileHCm);
        final P = S + jointCm;
        final d = Vec2(P, P);
        final T = Vec2(L + S + 2.0 * jointCm, S - L);
        final det = d.x * T.y - d.y * T.x;
        if (det.abs() > 1e-6) {
          double mMinF = double.infinity;
          double mMaxF = -double.infinity;
          double nMinF = double.infinity;
          double nMaxF = -double.infinity;
          for (final corner in [
            Vec2(uMin, vMin),
            Vec2(uMax, vMin),
            Vec2(uMax, vMax),
            Vec2(uMin, vMax),
          ]) {
            final nVal = (corner.x * T.y - corner.y * T.x) / det;
            final mVal = (d.x * corner.y - d.y * corner.x) / det;
            if (nVal < nMinF) nMinF = nVal;
            if (nVal > nMaxF) nMaxF = nVal;
            if (mVal < mMinF) mMinF = mVal;
            if (mVal > mMaxF) mMaxF = mVal;
          }
          final mMin = mMinF.floor() - 2;
          final mMax = mMaxF.ceil() + 2;
          final nMin = nMinF.floor() - 2;
          final nMax = nMaxF.ceil() + 2;

          final rot90U = vAxis;
          final rot90V = -uAxis;

          for (int m = mMin; m <= mMax; m++) {
            for (int n = nMin; n <= nMax; n++) {
              final b = d * n.toDouble() + T * m.toDouble();
              // Horizontal plank (subIndex = 0)
              processQuad(
                col: m,
                row: n,
                subIndex: 0,
                q0: Vec2(b.x, b.y),
                q1: Vec2(b.x + L, b.y),
                q2: Vec2(b.x + L, b.y + S),
                q3: Vec2(b.x, b.y + S),
                pieceRotDeg: thetaDeg,
                pieceU: uAxis,
                pieceV: vAxis,
              );
              // Vertical plank (subIndex = 1)
              processQuad(
                col: m,
                row: n,
                subIndex: 1,
                q0: Vec2(b.x, b.y + P),
                q1: Vec2(b.x + S, b.y + P),
                q2: Vec2(b.x + S, b.y + P + L),
                q3: Vec2(b.x, b.y + P + L),
                pieceRotDeg: thetaDeg + 90.0,
                pieceU: rot90U,
                pieceV: rot90V,
              );
            }
          }
        }
        break;

      case TilePattern.chevron:
        final L = math.max(tileWCm, tileHCm);
        final S = math.min(tileWCm, tileHCm);
        final k = math.sqrt1_2;
        final dx = L * k;
        final plankVertH = S / k;
        final rowStepV = (S + jointCm) / k;
        final colStepU = 2.0 * (dx + jointCm);
        final cMin = (uMin / colStepU).floor() - 1;
        final cMax = (uMax / colStepU).ceil() + 1;
        final rMin = ((vMin - dx) / rowStepV).floor() - 1;
        final rMax = ((vMax + dx) / rowStepV).ceil() + 1;

        final radNeg45 = (thetaDeg - 45.0) * math.pi / 180.0;
        final uNeg45 = Vec2(math.cos(radNeg45), math.sin(radNeg45));
        final vNeg45 = Vec2(-math.sin(radNeg45), math.cos(radNeg45));

        final radPos45 = (thetaDeg + 45.0) * math.pi / 180.0;
        final uPos45 = Vec2(math.cos(radPos45), math.sin(radPos45));
        final vPos45 = Vec2(-math.sin(radPos45), math.cos(radPos45));

        for (int r = rMin; r <= rMax; r++) {
          for (int c = cMin; c <= cMax; c++) {
            final u0L = c * colStepU;
            final u1L = u0L + dx;
            final v0L = r * rowStepV;
            processQuad(
              col: c,
              row: r,
              subIndex: 0,
              q0: Vec2(u0L, v0L),
              q1: Vec2(u1L, v0L - dx),
              q2: Vec2(u1L, v0L - dx + plankVertH),
              q3: Vec2(u0L, v0L + plankVertH),
              pieceRotDeg: thetaDeg - 45.0,
              pieceU: uNeg45,
              pieceV: vNeg45,
            );

            final u0R = c * colStepU + dx + jointCm;
            final u1R = u0R + dx;
            final v0R = r * rowStepV - dx;
            processQuad(
              col: c,
              row: r,
              subIndex: 1,
              q0: Vec2(u0R, v0R),
              q1: Vec2(u1R, v0R + dx),
              q2: Vec2(u1R, v0R + dx + plankVertH),
              q3: Vec2(u0R, v0R + plankVertH),
              pieceRotDeg: thetaDeg + 45.0,
              pieceU: uPos45,
              pieceV: vPos45,
            );
          }
        }
        break;

      case TilePattern.checkerboard:
        final L = math.max(tileWCm, tileHCm);
        final S = math.min(tileWCm, tileHCm);
        final rot90U = vAxis;
        final rot90V = -uAxis;

        if ((L - S).abs() < 1.0) {
          final cMin = (uMin / stepX).floor() - 1;
          final cMax = (uMax / stepX).ceil() + 1;
          final rMin = (vMin / stepY).floor() - 1;
          final rMax = (vMax / stepY).ceil() + 1;
          for (int r = rMin; r <= rMax; r++) {
            final v = r * stepY + centerShiftV;
            for (int c = cMin; c <= cMax; c++) {
              final u = c * stepX + centerShiftU;
              final subIdx = (c + r) % 2;
              processQuad(
                col: c,
                row: r,
                subIndex: subIdx,
                q0: Vec2(u, v),
                q1: Vec2(u + tileWCm, v),
                q2: Vec2(u + tileWCm, v + tileHCm),
                q3: Vec2(u, v + tileHCm),
                pieceRotDeg: thetaDeg + (subIdx == 1 ? 90.0 : 0.0),
                pieceU: subIdx == 1 ? rot90U : uAxis,
                pieceV: subIdx == 1 ? rot90V : vAxis,
              );
            }
          }
        } else {
          final k = math.max(1, (L / (S + jointCm)).round());
          final moduleSize = math.max(L + jointCm, k * (S + jointCm));
          final mcMin = (uMin / moduleSize).floor() - 1;
          final mcMax = (uMax / moduleSize).ceil() + 1;
          final mrMin = (vMin / moduleSize).floor() - 1;
          final mrMax = (vMax / moduleSize).ceil() + 1;

          for (int mr = mrMin; mr <= mrMax; mr++) {
            final mV = mr * moduleSize;
            for (int mc = mcMin; mc <= mcMax; mc++) {
              final mU = mc * moduleSize;
              final parity = (mc + mr) % 2;
              if (parity == 0) {
                for (int idx = 0; idx < k; idx++) {
                  final pv = mV + idx * (S + jointCm);
                  processQuad(
                    col: mc,
                    row: mr * k + idx,
                    subIndex: 0,
                    q0: Vec2(mU, pv),
                    q1: Vec2(mU + L, pv),
                    q2: Vec2(mU + L, pv + S),
                    q3: Vec2(mU, pv + S),
                    pieceRotDeg: thetaDeg,
                    pieceU: uAxis,
                    pieceV: vAxis,
                  );
                }
              } else {
                for (int idx = 0; idx < k; idx++) {
                  final pu = mU + idx * (S + jointCm);
                  processQuad(
                    col: mc * k + idx,
                    row: mr,
                    subIndex: 1,
                    q0: Vec2(pu, mV),
                    q1: Vec2(pu + S, mV),
                    q2: Vec2(pu + S, mV + L),
                    q3: Vec2(pu, mV + L),
                    pieceRotDeg: thetaDeg + 90.0,
                    pieceU: rot90U,
                    pieceV: rot90V,
                  );
                }
              }
            }
          }
        }
        break;
    }

    final coveredAreaSqM = coveredAreaCm2 / 10000.0;
    final totalCuts = largeCount + smallCount + critCount;
    final rawTilesNeeded = fullCount + (totalCuts * 0.70).ceil();
    final withReserve = math.max(
      rawTilesNeeded,
      (netSurfaceAreaSqM /
              math.max(1e-6, singleTileAreaSqM) *
              (1.0 + config.reservePercent / 100.0))
          .ceil(),
    );
    final totalPurchasedTiles =
        netSurfaceAreaSqM > 0.001 ? math.max(1, withReserve) : 0;
    final totalBoxes = totalPurchasedTiles > 0
        ? (totalPurchasedTiles / math.max(1, config.tilesPerBox)).ceil()
        : 0;
    final grossAreaSqM = totalPurchasedTiles * singleTileAreaSqM;
    final totalCostRub = grossAreaSqM * config.pricePerSqM;
    final wastePercent = netSurfaceAreaSqM > 0.001
        ? math.max(
            0.0,
            ((grossAreaSqM - netSurfaceAreaSqM) / netSurfaceAreaSqM) * 100.0,
          )
        : 0.0;

    final adhesiveKg = netSurfaceAreaSqM * config.glueThicknessMm * 1.35;

    final wM = wMm / 1000.0;
    final hM = hMm / 1000.0;
    final jMm = config.jointWidthMm;
    final groutKg = netSurfaceAreaSqM > 0.01 && wM > 0 && hM > 0
        ? ((wM + hM) / (wM * hM)) *
            (jMm * 0.001) *
            0.008 *
            1600.0 *
            netSurfaceAreaSqM
        : 0.0;

    final isLargeFormat = (wMm >= 300.0 && hMm >= 300.0) ||
        (math.max(wMm, hMm) >= 400.0);
    int svpClips = 0;
    int svpClipsPacks = 0;
    int svpWedges = 0;
    int crossSpacers = 0;
    int crossSpacersPacks = 0;

    if (isLargeFormat && netSurfaceAreaSqM > 0.01 && wM > 0 && hM > 0) {
      final clipsPerSqM = ((1.0 / wM) + (1.0 / hM)) * 2.0;
      svpClips = (netSurfaceAreaSqM * clipsPerSqM * 1.15).ceil();
      svpClipsPacks = math.max(1, (svpClips / 250.0).ceil());
      svpWedges = math.min(svpClips, math.max(50, (svpClips * 0.35).ceil()));
      crossSpacers = (netSurfaceAreaSqM * 12).ceil();
      crossSpacersPacks = math.max(1, (crossSpacers / 300.0).ceil());
    } else if (netSurfaceAreaSqM > 0.01) {
      crossSpacers = (totalPurchasedTiles * 4 * 1.1).ceil();
      crossSpacersPacks = math.max(1, (crossSpacers / 300.0).ceil());
    }

    // Creator #5: 45° Mitre / L-Profile & Tile Skirting
    final int totalOuterCorners =
        math.max(0, outerCornersCount + config.extraOuterCornersCount);
    final double rawCornerMeters =
        totalOuterCorners * math.max(0.0, wallHeightM);
    final double mitre45LinearMeters =
        config.preferMitre45 ? rawCornerMeters : 0.0;
    final double lProfileLinearMeters =
        config.preferMitre45 ? 0.0 : rawCornerMeters * 1.10;
    final int lProfileBarsCount =
        lProfileLinearMeters > 0.01 ? (lProfileLinearMeters / 2.5).ceil() : 0;

    final double skirtingLinearMeters =
        isFloorMode ? math.max(0.0, skirtingPerimeterM) : 0.0;
    final double skirtingTileLenCm = math.max(tileWCm, tileHCm);
    final double skirtingTileShortCm = math.min(tileWCm, tileHCm);
    final int skirtingPiecesCount = skirtingLinearMeters > 0.01
        ? (skirtingLinearMeters * 100.0 / skirtingTileLenCm * 1.05).ceil()
        : 0;
    final int stripsPerTile = math.max(
      1,
      (skirtingTileShortCm / math.max(3.0, config.skirtingHeightCm)).floor(),
    );
    final int skirtingExtraTilesNeeded = skirtingPiecesCount > 0
        ? (skirtingPiecesCount / stripsPerTile).ceil()
        : 0;

    return TileCalculationReport(
      roomAreaSqM: roomAreaSqM,
      netSurfaceAreaSqM: netSurfaceAreaSqM,
      holesAreaSqM: holesAreaSqM,
      coveredAreaSqM: coveredAreaSqM,
      singleTileAreaSqM: singleTileAreaSqM,
      totalCalculatedTiles: totalCalculatedTiles,
      totalVisiblePieces: pieces.length,
      isViewportCulled: viewportBoundsCm != null || !shouldCollect,
      fullTiles: fullCount,
      largeCuts: largeCount,
      smallCuts: smallCount,
      criticalCuts: critCount,
      totalPurchasedTiles: totalPurchasedTiles,
      totalBoxes: totalBoxes,
      grossAreaSqM: grossAreaSqM,
      wastePercent: wastePercent,
      adhesiveKg: adhesiveKg,
      glueThicknessMm: config.glueThicknessMm,
      groutKg: groutKg,
      totalCostRub: totalCostRub,
      svpClipsCount: svpClips,
      svpClipsPacks: svpClipsPacks,
      svpWedgesCount: svpWedges,
      crossSpacersCount: crossSpacers,
      crossSpacersPacks: crossSpacersPacks,
      outerCornersCount: totalOuterCorners,
      mitre45LinearMeters: mitre45LinearMeters,
      lProfileLinearMeters: lProfileLinearMeters,
      lProfileBarsCount: lProfileBarsCount,
      skirtingLinearMeters: skirtingLinearMeters,
      skirtingPiecesCount: skirtingPiecesCount,
      skirtingExtraTilesNeeded: skirtingExtraTilesNeeded,
      pieces: pieces,
    );
  }

  static AntiSliverOptimizationResult optimizeAntiSliver(
    List<Vec2> polygon,
    TileLayoutConfig config, {
    List<List<Vec2>> holes = const [],
    int outerCornersCount = 0,
    double wallHeightM = 2.70,
    double skirtingPerimeterM = 0.0,
    bool isFloorMode = true,
  }) {
    final beforeReport = calculate(
      polygon,
      config,
      holes: holes,
      outerCornersCount: outerCornersCount,
      wallHeightM: wallHeightM,
      skirtingPerimeterM: skirtingPerimeterM,
      isFloorMode: isFloorMode,
      collectPieces: false,
    );

    final tileWCm = math.max(0.5, config.tileWidthMm / 10.0);
    final tileHCm = math.max(0.5, config.tileHeightMm / 10.0);
    final jointCm = math.max(0.0, config.jointWidthMm / 10.0);
    final periodX = tileWCm + jointCm;
    final periodY = tileHCm + jointCm;

    final box = _computeBounds(polygon);
    final estCells =
        ((box.width / periodX).ceil()) * ((box.height / periodY).ceil());
    final gridN = estCells > 4000 ? 6 : 10;

    int bestCrit = beforeReport.criticalCuts;
    int bestSmall = beforeReport.smallCuts;
    int bestFull = beforeReport.fullTiles;
    double bestOx = config.offsetXCm;
    double bestOy = config.offsetYCm;
    double bestShiftCost = 0.0;

    bool isBetter(
      int crit,
      int small,
      int full,
      double shiftCost,
    ) {
      if (crit != bestCrit) return crit < bestCrit;
      if (small != bestSmall) return small < bestSmall;
      if (full != bestFull) return full > bestFull;
      return shiftCost < bestShiftCost - 1e-6;
    }

    final coarseCandidates = <(double ox, double oy, int crit, int small, int full)>[
      (
        config.offsetXCm,
        config.offsetYCm,
        beforeReport.criticalCuts,
        beforeReport.smallCuts,
        beforeReport.fullTiles,
      ),
    ];

    final xSamples = <double>{
      0.0,
      periodX / 2.0,
      for (int i = 0; i < gridN; i++) (periodX * i) / gridN,
    };
    final ySamples = <double>{
      0.0,
      periodY / 2.0,
      for (int j = 0; j < gridN; j++) (periodY * j) / gridN,
    };

    for (final ox in xSamples) {
      for (final oy in ySamples) {
        final cand = config.clone()
          ..offsetXCm = ox
          ..offsetYCm = oy;
        final rep = calculate(
          polygon,
          cand,
          holes: holes,
          outerCornersCount: outerCornersCount,
          wallHeightM: wallHeightM,
          skirtingPerimeterM: skirtingPerimeterM,
          isFloorMode: isFloorMode,
          collectPieces: false,
        );
        coarseCandidates.add((ox, oy, rep.criticalCuts, rep.smallCuts, rep.fullTiles));
        final shiftCost = (ox - config.offsetXCm).abs() + (oy - config.offsetYCm).abs();
        if (isBetter(rep.criticalCuts, rep.smallCuts, rep.fullTiles, shiftCost)) {
          bestCrit = rep.criticalCuts;
          bestSmall = rep.smallCuts;
          bestFull = rep.fullTiles;
          bestOx = ox;
          bestOy = oy;
          bestShiftCost = shiftCost;
        }
      }
    }

    coarseCandidates.sort((a, b) {
      final cCmp = a.$3.compareTo(b.$3);
      if (cCmp != 0) return cCmp;
      final sCmp = a.$4.compareTo(b.$4);
      if (sCmp != 0) return sCmp;
      return b.$5.compareTo(a.$5);
    });

    // Stage 2: Fine search around top 3 coarse candidates
    final topCount = math.min(3, coarseCandidates.length);
    for (int t = 0; t < topCount; t++) {
      final base = coarseCandidates[t];
      for (final step in const [0.5, 0.1]) {
        for (int dx = -1; dx <= 1; dx++) {
          for (int dy = -1; dy <= 1; dy++) {
            if (dx == 0 && dy == 0) continue;
            final ox = base.$1 + dx * step;
            final oy = base.$2 + dy * step;
            final cand = config.clone()
              ..offsetXCm = ox
              ..offsetYCm = oy;
            final rep = calculate(
              polygon,
              cand,
              holes: holes,
              outerCornersCount: outerCornersCount,
              wallHeightM: wallHeightM,
              skirtingPerimeterM: skirtingPerimeterM,
              isFloorMode: isFloorMode,
              collectPieces: false,
            );
            final shiftCost =
                (ox - config.offsetXCm).abs() + (oy - config.offsetYCm).abs();
            if (isBetter(
                rep.criticalCuts, rep.smallCuts, rep.fullTiles, shiftCost)) {
              bestCrit = rep.criticalCuts;
              bestSmall = rep.smallCuts;
              bestFull = rep.fullTiles;
              bestOx = ox;
              bestOy = oy;
              bestShiftCost = shiftCost;
            }
          }
        }
      }
    }

    final finalCfg = config.clone()
      ..offsetXCm = bestOx
      ..offsetYCm = bestOy;
    final finalReport = calculate(
      polygon,
      finalCfg,
      holes: holes,
      outerCornersCount: outerCornersCount,
      wallHeightM: wallHeightM,
      skirtingPerimeterM: skirtingPerimeterM,
      isFloorMode: isFloorMode,
      collectPieces: true,
    );

    return AntiSliverOptimizationResult(
      bestOffsetXCm: bestOx,
      bestOffsetYCm: bestOy,
      beforeCriticalCuts: beforeReport.criticalCuts,
      afterCriticalCuts: finalReport.criticalCuts,
      afterSmallCuts: finalReport.smallCuts,
      report: finalReport,
    );
  }

  static double getEstimaRecommendedJointMm({
    required bool isFloor,
    required TileMaterialType material,
    required double widthMm,
    required double heightMm,
  }) {
    final maxDim = math.max(widthMm, heightMm);
    if (material == TileMaterialType.mosaic || maxDim < 150) {
      return isFloor ? 2.0 : 1.5;
    }
    if (material == TileMaterialType.porcelainRectified) {
      return isFloor ? 2.0 : 1.5;
    }
    if (isFloor) {
      if (maxDim <= 250) return 2.5;
      if (maxDim <= 600) return 3.0;
      return 3.5;
    } else {
      if (maxDim <= 250) return 2.0;
      if (maxDim <= 600) return 2.5;
      return 3.0;
    }
  }

  static Vec2 _computeAnchor(Rect2 box, TileLayoutConfig config) {
    switch (config.originAlignment) {
      case TileOriginAlignment.center:
        return Vec2(
          box.center.x + config.offsetXCm,
          box.center.y + config.offsetYCm,
        );
      case TileOriginAlignment.topLeft:
      case TileOriginAlignment.custom:
        return Vec2(
          box.left + config.offsetXCm,
          box.top + config.offsetYCm,
        );
      case TileOriginAlignment.topRight:
        return Vec2(
          box.right + config.offsetXCm,
          box.top + config.offsetYCm,
        );
      case TileOriginAlignment.bottomLeft:
        return Vec2(
          box.left + config.offsetXCm,
          box.bottom + config.offsetYCm,
        );
      case TileOriginAlignment.bottomRight:
        return Vec2(
          box.right + config.offsetXCm,
          box.bottom + config.offsetYCm,
        );
    }
  }

  static Rect2 _computeBounds(List<Vec2> poly) {
    if (poly.isEmpty) return const Rect2(0, 0, 0, 0);
    double minX = poly.first.x;
    double maxX = poly.first.x;
    double minY = poly.first.y;
    double maxY = poly.first.y;
    for (int i = 1; i < poly.length; i++) {
      final p = poly[i];
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }
    return Rect2(minX, minY, maxX, maxY);
  }

  static List<Vec2> _cleanPolygon(List<Vec2> poly) {
    if (poly.length < 3) return const [];
    final dedup = <Vec2>[];
    for (final p in poly) {
      if (dedup.isEmpty || (p - dedup.last).length > 1e-4) {
        dedup.add(p);
      }
    }
    if (dedup.length > 2 && (dedup.first - dedup.last).length <= 1e-4) {
      dedup.removeLast();
    }
    if (dedup.length < 3) return const [];

    // Strip redundant collinear vertices
    final out = <Vec2>[];
    final n = dedup.length;
    for (int i = 0; i < n; i++) {
      final prev = dedup[(i - 1 + n) % n];
      final curr = dedup[i];
      final next = dedup[(i + 1) % n];
      final e1 = (curr - prev).normalized;
      final e2 = (next - curr).normalized;
      if (e1.cross(e2).abs() > 1e-5 || e1.dot(e2) < 0) {
        out.add(curr);
      }
    }
    return out.length >= 3 ? out : dedup;
  }

  static bool _isConvex(List<Vec2> poly) {
    if (poly.length < 3) return false;
    if (poly.length == 3) return true;
    double sign = 0.0;
    for (int i = 0; i < poly.length; i++) {
      final a = poly[i];
      final b = poly[(i + 1) % poly.length];
      final c = poly[(i + 2) % poly.length];
      final cross = (b - a).cross(c - b);
      if (cross.abs() > 1e-5) {
        if (sign == 0.0) {
          sign = cross;
        } else if (sign * cross < 0) {
          return false;
        }
      }
    }
    return sign != 0.0;
  }

  /// Ear-clipping triangulation of a simple polygon into convex triangles.
  static List<_ConvexRegion> _decomposeToConvex(List<Vec2> poly) {
    if (poly.length < 3) return const [];
    if (_isConvex(poly)) return [_ConvexRegion(poly)];

    // Ensure positive signed area orientation for consistent ear checks
    final work = List<Vec2>.from(poly);
    if (PolygonOps.signedArea2(work) < 0) {
      work.setAll(0, work.reversed.toList());
    }

    final tris = <_ConvexRegion>[];
    int guard = work.length * work.length + 10;

    while (work.length > 3 && guard-- > 0) {
      bool clippedEar = false;
      final n = work.length;
      for (int i = 0; i < n; i++) {
        final prev = work[(i - 1 + n) % n];
        final curr = work[i];
        final next = work[(i + 1) % n];

        if ((curr - prev).cross(next - curr) <= 1e-6) {
          continue; // Reflex or collinear vertex
        }

        final tri = [prev, curr, next];
        bool containsOther = false;
        for (int j = 0; j < n; j++) {
          if (j == (i - 1 + n) % n || j == i || j == (i + 1) % n) continue;
          if (_pointInTriangle(work[j], prev, curr, next)) {
            containsOther = true;
            break;
          }
        }
        if (containsOther) continue;

        if (PolygonOps.polygonAreaCm2(tri) > 1e-4) {
          tris.add(_ConvexRegion(tri));
        }
        work.removeAt(i);
        clippedEar = true;
        break;
      }
      if (!clippedEar) break;
    }

    if (work.length == 3 && PolygonOps.polygonAreaCm2(work) > 1e-4) {
      tris.add(_ConvexRegion(work));
    }
    return tris;
  }

  static bool _pointInTriangle(Vec2 p, Vec2 a, Vec2 b, Vec2 c) {
    final c1 = (b - a).cross(p - a);
    final c2 = (c - b).cross(p - b);
    final c3 = (a - c).cross(p - c);
    return c1 >= -1e-6 && c2 >= -1e-6 && c3 >= -1e-6;
  }

  /// Splits convex [subject] against convex [hole], appending convex pieces
  /// strictly outside [hole] to [outPieces].
  static void _subtractConvex(
    List<Vec2> subject,
    List<Vec2> hole,
    List<List<Vec2>> outPieces,
  ) {
    final holeArea2 = PolygonOps.signedArea2(hole);
    if (holeArea2.abs() < 1e-6) {
      outPieces.add(subject);
      return;
    }
    final insideSign = holeArea2 > 0 ? 1.0 : -1.0;

    var rem = subject;
    for (int i = 0; i < hole.length; i++) {
      final a = hole[i];
      final b = hole[(i + 1) % hole.length];
      final outside = PolygonOps.clipPolygonHalfPlane(
        rem,
        a,
        b,
        insideSign: -insideSign,
      );
      if (outside.length >= 3 && PolygonOps.polygonAreaCm2(outside) > 1e-3) {
        outPieces.add(outside);
      }
      rem = PolygonOps.clipPolygonHalfPlane(
        rem,
        a,
        b,
        insideSign: insideSign,
      );
      if (rem.length < 3 || PolygonOps.polygonAreaCm2(rem) <= 1e-3) {
        return;
      }
    }
    // `rem` is completely inside `hole`, so it is discarded.
  }

  static double _minCaliperWidthCm(List<Vec2> convexPoly) {
    if (convexPoly.length < 3) return 0.0;
    double minWidth = double.infinity;
    final n = convexPoly.length;
    for (int i = 0; i < n; i++) {
      final edge = convexPoly[(i + 1) % n] - convexPoly[i];
      if (edge.length < 1e-6) continue;
      final normal = edge.normalized.perp;
      double minProj = double.infinity;
      double maxProj = -double.infinity;
      for (final v in convexPoly) {
        final d = v.dot(normal);
        if (d < minProj) minProj = d;
        if (d > maxProj) maxProj = d;
      }
      final span = maxProj - minProj;
      if (span < minWidth) minWidth = span;
    }
    return minWidth.isFinite ? minWidth : 0.0;
  }

  static TileCalculationReport _emptyReport({
    required TileLayoutConfig config,
    required double singleTileAreaSqM,
  }) {
    return TileCalculationReport(
      roomAreaSqM: 0.0,
      netSurfaceAreaSqM: 0.0,
      holesAreaSqM: 0.0,
      coveredAreaSqM: 0.0,
      singleTileAreaSqM: singleTileAreaSqM,
      totalCalculatedTiles: 0,
      totalVisiblePieces: 0,
      fullTiles: 0,
      largeCuts: 0,
      smallCuts: 0,
      criticalCuts: 0,
      totalPurchasedTiles: 0,
      totalBoxes: 0,
      grossAreaSqM: 0.0,
      wastePercent: 0.0,
      adhesiveKg: 0.0,
      glueThicknessMm: config.glueThicknessMm,
      groutKg: 0.0,
      totalCostRub: 0.0,
      pieces: const [],
    );
  }
}
