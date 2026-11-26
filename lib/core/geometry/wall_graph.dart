import 'dart:math' as math;
import 'geo_dtos.dart';
import 'polygon_ops.dart';
import 'segment_ops.dart';
import 'topology_ops.dart';
import 'vec2.dart';

class _SubSegment {
  final Vec2 a;
  final Vec2 b;
  final WallGeo source;

  const _SubSegment(this.a, this.b, this.source);
}

class _FaceCandidate {
  final List<int> nodeIds;
  final List<Vec2> poly;
  final double area2;
  final Vec2 centroid;
  final List<String> boundaryWallIds;
  final List<WallGeo?> edgeWalls;
  final List<Vec2> netFloorPolygon;
  final List<List<Vec2>> holes = [];
  final bool isOpenContour;

  _FaceCandidate({
    required this.nodeIds,
    required this.poly,
    required this.area2,
    required this.centroid,
    required this.boundaryWallIds,
    required this.edgeWalls,
    required this.netFloorPolygon,
    this.isOpenContour = false,
  });
}

abstract final class WallGraph {
  static const double nodeMergeToleranceCm = 10.0;
  static const List<int> defaultZonePaletteArgb = [
    0xFFD9B99B,
    0xFF93C5FD,
    0xFF86EFAC,
    0xFFFDE047,
    0xFFF9A8D4,
    0xFFC4B5FD,
    0xFF67E8F9,
    0xFFFDBA74,
  ];

  static List<DetectedZone> rebuildAutoZones({
    required List<WallGeo> walls,
    List<ZoneSeed> existingSeeds = const [],
    List<int> paletteArgb = defaultZonePaletteArgb,
    List<ConstructiveGeo> constructives = const [],
  }) {
    final manualSeeds =
        existingSeeds.where((z) => z.isManuallyAdjusted).toList();
    final oldAutoSeeds =
        existingSeeds.where((z) => !z.isManuallyAdjusted).toList();

    final result = <DetectedZone>[
      for (final m in manualSeeds)
        DetectedZone(
          id: m.id,
          matchedSeedId: m.id,
          name: m.name,
          boundaryWallIds: List<String>.from(m.boundaryWallIds),
          polygon: List<Vec2>.from(m.polygon),
          netFloorPolygon: List<Vec2>.from(m.netFloorPolygon ?? m.polygon),
          holes: [for (final h in m.holes) List<Vec2>.from(h)],
          colorArgb: m.colorArgb,
          isManuallyAdjusted: true,
          isOpenContour: m.isOpenContour,
        ),
    ];

    if (walls.isEmpty) {
      return result;
    }

    // 0. Expand curved (arc) walls into straight proxy segments sharing the same wall ID.
    final expandedWalls = <WallGeo>[];
    for (final w in walls) {
      if (w.bulgeFactor.abs() >= 1e-3) {
        final pts = TopologyOps.tessellateArcPoints(
          w.start,
          w.end,
          w.bulgeFactor,
          minSegments: 6,
          maxSegments: 18,
        );
        for (int k = 0; k < pts.length - 1; k++) {
          if ((pts[k + 1] - pts[k]).length >= 1.0) {
            expandedWalls.add(
              WallGeo(
                id: w.id,
                start: pts[k],
                end: pts[k + 1],
                thicknessCm: w.thicknessCm,
                layersSideACm: w.layersSideACm,
                layersSideBCm: w.layersSideBCm,
                bulgeFactor: 0.0,
                statusName: w.statusName,
              ),
            );
          }
        }
      } else {
        expandedWalls.add(w);
      }
    }

    // 1. Collect split parameters from T-junctions and X-intersections.
    final splitsByWall = <int, List<double>>{
      for (int i = 0; i < expandedWalls.length; i++) i: [0.0, 1.0],
    };

    for (int i = 0; i < expandedWalls.length; i++) {
      final w = expandedWalls[i];
      final ab = w.end - w.start;
      final lenSq = ab.lengthSquared;
      final len = math.sqrt(lenSq);
      if (len < 1.0) continue;

      // T-junction splits from other walls' endpoints
      for (int j = 0; j < expandedWalls.length; j++) {
        if (i == j) continue;
        for (final pt in [expandedWalls[j].start, expandedWalls[j].end]) {
          final t = (pt - w.start).dot(ab) / lenSq;
          final sCm = t * len;
          if (sCm > 1.0 && sCm < len - 1.0) {
            final proj = w.start + ab * t;
            if ((pt - proj).length <= 14.0) {
              splitsByWall[i]!.add(t);
            }
          }
        }
      }

      // X-intersection splits between wall pairs
      for (int j = i + 1; j < expandedWalls.length; j++) {
        final w2 = expandedWalls[j];
        final len2 = (w2.end - w2.start).length;
        if (len2 < 1.0) continue;
        final inter =
            SegmentOps.segmentIntersection(w.start, w.end, w2.start, w2.end);
        if (inter != null) {
          final s1 = inter.t * len;
          final s2 = inter.u * len2;
          if (s1 > 1.0 && s1 < len - 1.0) {
            splitsByWall[i]!.add(inter.t);
          }
          if (s2 > 1.0 && s2 < len2 - 1.0) {
            splitsByWall[j]!.add(inter.u);
          }
        }
      }
    }

    final segments = <_SubSegment>[];
    for (int i = 0; i < expandedWalls.length; i++) {
      final w = expandedWalls[i];
      final ab = w.end - w.start;
      final len = ab.length;
      if (len < 1.0) continue;

      final splits = splitsByWall[i]!..sort();
      final dedup = <double>[splits.first];
      for (int k = 1; k < splits.length; k++) {
        if ((splits[k] - dedup.last) * len >= 1.0) {
          dedup.add(splits[k]);
        } else if (k == splits.length - 1) {
          dedup[dedup.length - 1] = splits[k];
        }
      }

      for (int k = 0; k < dedup.length - 1; k++) {
        final p1 = w.start + ab * dedup[k];
        final p2 = w.start + ab * dedup[k + 1];
        if ((p2 - p1).length >= 1.0) {
          segments.add(_SubSegment(p1, p2, w));
        }
      }
    }

    if (segments.isEmpty) return result;

    // 2. Deterministic node clustering (sort endpoints canonically before clustering).
    final allPts = <Vec2>[];
    for (final s in segments) {
      allPts.add(s.a);
      allPts.add(s.b);
    }
    allPts.sort((p1, p2) {
      final cmpX = p1.x.compareTo(p2.x);
      return cmpX != 0 ? cmpX : p1.y.compareTo(p2.y);
    });

    final clusters = <List<Vec2>>[];
    final nodes = <Vec2>[];
    for (final pt in allPts) {
      int bestIdx = -1;
      double bestDist = nodeMergeToleranceCm;
      for (int i = 0; i < nodes.length; i++) {
        final d = (nodes[i] - pt).length;
        if (d <= bestDist) {
          bestDist = d;
          bestIdx = i;
        }
      }
      if (bestIdx == -1) {
        clusters.add([pt]);
        nodes.add(pt);
      } else {
        clusters[bestIdx].add(pt);
        double sx = 0.0;
        double sy = 0.0;
        for (final c in clusters[bestIdx]) {
          sx += c.x;
          sy += c.y;
        }
        final count = clusters[bestIdx].length;
        nodes[bestIdx] = Vec2(sx / count, sy / count);
      }
    }

    int findNode(Vec2 pt) {
      int best = 0;
      double bestD = double.infinity;
      for (int i = 0; i < nodes.length; i++) {
        final d = (nodes[i] - pt).length;
        if (d < bestD) {
          bestD = d;
          best = i;
        }
      }
      return best;
    }

    final fullAdj = <int, Set<int>>{};
    final edgeSources = <(int, int), WallGeo>{};
    for (final seg in segments) {
      final u = findNode(seg.a);
      final v = findNode(seg.b);
      if (u == v) continue;
      fullAdj.putIfAbsent(u, () => {}).add(v);
      fullAdj.putIfAbsent(v, () => {}).add(u);
      final key = (math.min(u, v), math.max(u, v));
      edgeSources.putIfAbsent(key, () => seg.source);
    }

    // 3. Peel degree <= 1 vertices to isolate 2-core.
    final coreAdj = <int, Set<int>>{
      for (final e in fullAdj.entries) e.key: Set<int>.from(e.value),
    };
    bool removedDangling = true;
    while (removedDangling) {
      removedDangling = false;
      final keys = coreAdj.keys.toList();
      for (final k in keys) {
        final neighbors = coreAdj[k];
        if (neighbors != null && neighbors.length <= 1) {
          for (final nb in neighbors) {
            coreAdj[nb]?.remove(k);
          }
          coreAdj.remove(k);
          removedDangling = true;
        }
      }
    }

    // Tarjan bridge removal so bridged inner islands/columns walk cleanly.
    final bridges = _findBridges(coreAdj);
    final walkAdj = <int, Set<int>>{
      for (final e in coreAdj.entries) e.key: Set<int>.from(e.value),
    };
    for (final b in bridges) {
      walkAdj[b.$1]?.remove(b.$2);
      walkAdj[b.$2]?.remove(b.$1);
    }

    final sortedAdj = <int, List<int>>{};
    for (final entry in walkAdj.entries) {
      if (entry.value.isEmpty) continue;
      final u = entry.key;
      final list = entry.value.toList();
      list.sort((a, b) {
        final angA = math.atan2(nodes[a].y - nodes[u].y, nodes[a].x - nodes[u].x);
        final angB = math.atan2(nodes[b].y - nodes[u].y, nodes[b].x - nodes[u].x);
        return angA.compareTo(angB);
      });
      sortedAdj[u] = list;
    }

    // 4. Planar half-edge face walk.
    final visitedHalfEdges = <(int, int)>{};
    final roomFaces = <_FaceCandidate>[];
    final smallIslandFaces = <_FaceCandidate>[];

    for (final u in sortedAdj.keys) {
      for (final v in sortedAdj[u]!) {
        if (visitedHalfEdges.contains((u, v))) continue;

        final faceNodes = <int>[];
        int curr = u;
        int next = v;
        bool valid = true;

        while (true) {
          visitedHalfEdges.add((curr, next));
          faceNodes.add(curr);

          final neighbors = sortedAdj[next];
          if (neighbors == null || neighbors.isEmpty) {
            valid = false;
            break;
          }
          final idx = neighbors.indexOf(curr);
          if (idx == -1) {
            valid = false;
            break;
          }
          final nextNode =
              neighbors[(idx - 1 + neighbors.length) % neighbors.length];
          curr = next;
          next = nextNode;

          if (curr == u && next == v) break;
          if (faceNodes.length > 500) {
            valid = false;
            break;
          }
        }

        if (!valid || faceNodes.length < 3) continue;

        final poly = [for (final id in faceNodes) nodes[id]];
        final area2 = PolygonOps.signedArea2(poly);
        if (area2 <= 25.0) continue; // Outer unbounded face or degenerate

        final edgeWalls = <WallGeo?>[];
        final wallIds = <String>[];
        final seenWallIds = <String>{};
        final inwardOffsets = <double>[];

        for (int i = 0; i < faceNodes.length; i++) {
          final aNode = faceNodes[i];
          final bNode = faceNodes[(i + 1) % faceNodes.length];
          final source = edgeSources[(math.min(aNode, bNode), math.max(aNode, bNode))];
          edgeWalls.add(source);
          if (source != null) {
            if (seenWallIds.add(source.id)) {
              wallIds.add(source.id);
            }
            final eVec = poly[(i + 1) % poly.length] - poly[i];
            final eDir = eVec.normalized;
            final inwardNormal = Vec2(-eDir.y, eDir.x); // area2 > 0
            final wDir = (source.end - source.start).normalized;
            final wallNormA = wDir.perp;
            inwardOffsets.add(
              inwardNormal.dot(wallNormA) >= 0
                  ? source.halfSideACm
                  : source.halfSideBCm,
            );
          } else {
            inwardOffsets.add(0.0);
          }
        }

        final netPoly = PolygonOps.offsetPolygon(poly, inwardOffsets);
        final candidate = _FaceCandidate(
          nodeIds: faceNodes,
          poly: poly,
          area2: area2,
          centroid: PolygonOps.visualCentroid(poly),
          boundaryWallIds: wallIds,
          edgeWalls: edgeWalls,
          netFloorPolygon: netPoly,
        );

        if (area2 > 2000.0) {
          roomFaces.add(candidate);
        } else {
          smallIslandFaces.add(candidate);
        }
      }
    }

    // 5. Subtract enclosed islands / columns from enclosing outer faces.
    final allBounded = <_FaceCandidate>[...roomFaces, ...smallIslandFaces];
    for (final inner in allBounded) {
      _FaceCandidate? smallestEnclosing;
      for (final outer in roomFaces) {
        if (identical(outer, inner)) continue;
        if (inner.area2 >= outer.area2) continue;
        if (PolygonOps.pointInRing(
              inner.centroid,
              outer.poly,
              includeBoundary: false,
            ) &&
            PolygonOps.pointInRing(
              inner.poly.first,
              outer.poly,
              includeBoundary: false,
            )) {
          if (smallestEnclosing == null ||
              outer.area2 < smallestEnclosing.area2) {
            smallestEnclosing = outer;
          }
        }
      }

      if (smallestEnclosing != null) {
        // Expand inner island outward into enclosing room by wall half-thickness + layers
        final outwardOffsets = <double>[];
        for (int i = 0; i < inner.poly.length; i++) {
          final source = inner.edgeWalls[i];
          if (source == null) {
            outwardOffsets.add(0.0);
            continue;
          }
          final eVec = inner.poly[(i + 1) % inner.poly.length] - inner.poly[i];
          final eDir = eVec.normalized;
          final outwardNormal = Vec2(eDir.y, -eDir.x); // opposite of inward
          final wDir = (source.end - source.start).normalized;
          final wallNormA = wDir.perp;
          final mag = outwardNormal.dot(wallNormA) >= 0
              ? source.halfSideACm
              : source.halfSideBCm;
          outwardOffsets.add(-mag);
        }
        final holeRing = PolygonOps.offsetPolygon(
          inner.poly,
          outwardOffsets,
          fallbackOnCollapse: false,
        );
        if (holeRing.length >= 3 && PolygonOps.polygonAreaCm2(holeRing) > 10.0) {
          smallestEnclosing.holes.add(holeRing);
        }
      }
    }

    // 5b. Subtract constructive elements (columns, shafts) from enclosing rooms.
    if (constructives.isNotEmpty) {
      for (final c in constructives) {
        if (!c.subtractsFloorArea ||
            c.statusName == 'demolish' ||
            c.footprintPolygon.length < 3) {
          continue;
        }
        _FaceCandidate? smallestEnclosing;
        for (final outer in roomFaces) {
          final ring = outer.netFloorPolygon.length >= 3
              ? outer.netFloorPolygon
              : outer.poly;
          final inside = PolygonOps.pointInRing(
                c.position,
                ring,
                includeBoundary: true,
              ) ||
              c.footprintPolygon.any(
                (pt) => PolygonOps.pointInRing(pt, ring, includeBoundary: false),
              );
          if (!inside) continue;
          if (smallestEnclosing == null ||
              outer.area2 < smallestEnclosing.area2) {
            smallestEnclosing = outer;
          }
        }
        if (smallestEnclosing != null) {
          final duplicate = smallestEnclosing.holes.any((h) {
            if (h.isEmpty) return false;
            final hc = PolygonOps.visualCentroid(h);
            return (hc - c.position).length < 5.0;
          });
          if (!duplicate) {
            smallestEnclosing.holes.add(List<Vec2>.from(c.footprintPolygon));
          }
        }
      }
    }

    // 6. Open contours from dangling components.
    final coreEdges = <(int, int)>{};
    for (final u in coreAdj.keys) {
      for (final v in coreAdj[u]!) {
        coreEdges.add((math.min(u, v), math.max(u, v)));
      }
    }

    final danglingAdj = <int, Set<int>>{};
    for (final u in fullAdj.keys) {
      for (final v in fullAdj[u]!) {
        final edgeKey = (math.min(u, v), math.max(u, v));
        if (!coreEdges.contains(edgeKey)) {
          danglingAdj.putIfAbsent(u, () => {}).add(v);
          danglingAdj.putIfAbsent(v, () => {}).add(u);
        }
      }
    }

    final visitedDangling = <int>{};
    final openFaces = <_FaceCandidate>[];
    final sortedDanglingKeys = danglingAdj.keys.toList()..sort();

    for (final startNode in sortedDanglingKeys) {
      if (visitedDangling.contains(startNode)) continue;

      final compNodes = <int>[];
      final queue = <int>[startNode];
      visitedDangling.add(startNode);
      while (queue.isNotEmpty) {
        final curr = queue.removeAt(0);
        compNodes.add(curr);
        final nbs = (danglingAdj[curr] ?? const <int>{}).toList()..sort();
        for (final nb in nbs) {
          if (!visitedDangling.contains(nb)) {
            visitedDangling.add(nb);
            queue.add(nb);
          }
        }
      }

      if (compNodes.length >= 3) {
        final endA = compNodes.firstWhere(
          (n) => (danglingAdj[n]?.length ?? 0) == 1,
          orElse: () => compNodes.first,
        );
        final chain = <int>[endA];
        final usedInChain = <int>{endA};

        while (true) {
          final last = chain.last;
          final nextCandidates = (danglingAdj[last] ?? const <int>{})
              .where((n) => !usedInChain.contains(n))
              .toList()
            ..sort();
          if (nextCandidates.isEmpty) break;
          chain.add(nextCandidates.first);
          usedInChain.add(nextCandidates.first);
        }

        if (chain.length >= 3) {
          final openPoly = <Vec2>[for (final id in chain) nodes[id]];
          final chainWalls = <WallGeo?>[];
          final wallIds = <String>[];
          final seenWallIds = <String>{};

          for (int i = 0; i < chain.length - 1; i++) {
            final a = chain[i];
            final b = chain[i + 1];
            final src = edgeSources[(math.min(a, b), math.max(a, b))];
            chainWalls.add(src);
            if (src != null && seenWallIds.add(src.id)) {
              wallIds.add(src.id);
            }
          }

          if (chain.length == 3) {
            // 2-wall L-shape (orthogonal or angled): complete parallelogram
            final p0 = openPoly[0];
            final p1 = openPoly[1];
            final p2 = openPoly[2];
            if ((p0 - p2).length > 25.0) {
              openPoly.add(p0 + (p2 - p1));
              chainWalls.add(null);
            }
          } else {
            final firstPt = openPoly.first;
            final lastPt = openPoly.last;
            if ((firstPt.x - lastPt.x).abs() > 25.0 &&
                (firstPt.y - lastPt.y).abs() > 25.0) {
              final corner1 = Vec2(firstPt.x, lastPt.y);
              final corner2 = Vec2(lastPt.x, firstPt.y);
              final d1 = openPoly
                  .skip(1)
                  .take(openPoly.length - 2)
                  .fold<double>(
                    double.infinity,
                    (m, p) => math.min(m, (p - corner1).length),
                  );
              final d2 = openPoly
                  .skip(1)
                  .take(openPoly.length - 2)
                  .fold<double>(
                    double.infinity,
                    (m, p) => math.min(m, (p - corner2).length),
                  );
              openPoly.add(d1 >= d2 ? corner1 : corner2);
              chainWalls.add(null);
            }
          }
          // Closing edge back to openPoly[0] is virtual
          while (chainWalls.length < openPoly.length) {
            chainWalls.add(null);
          }

          final areaCm2 = PolygonOps.polygonAreaCm2(openPoly);
          if (areaCm2 > 1000.0) {
            final area2 = PolygonOps.signedArea2(openPoly);
            final orientSign = area2 >= 0 ? 1.0 : -1.0;
            final inwardOffsets = <double>[];
            for (int i = 0; i < openPoly.length; i++) {
              final src = chainWalls[i];
              if (src == null) {
                inwardOffsets.add(0.0);
              } else {
                final eDir =
                    (openPoly[(i + 1) % openPoly.length] - openPoly[i])
                        .normalized;
                final inwardNormal =
                    Vec2(-eDir.y * orientSign, eDir.x * orientSign);
                final wDir = (src.end - src.start).normalized;
                final wallNormA = wDir.perp;
                inwardOffsets.add(
                  inwardNormal.dot(wallNormA) >= 0
                      ? src.halfSideACm
                      : src.halfSideBCm,
                );
              }
            }
            final netPoly = PolygonOps.offsetPolygon(openPoly, inwardOffsets);
            openFaces.add(
              _FaceCandidate(
                nodeIds: chain,
                poly: openPoly,
                area2: area2,
                centroid: PolygonOps.visualCentroid(openPoly),
                boundaryWallIds: wallIds,
                edgeWalls: chainWalls,
                netFloorPolygon: netPoly,
                isOpenContour: true,
              ),
            );
          }
        }
      }
    }

    // 7. Match detected faces to existing auto seeds to preserve names/colors/ids.
    final detectedAll = <_FaceCandidate>[...roomFaces, ...openFaces];
    final availableSeeds = List<ZoneSeed>.from(oldAutoSeeds);

    for (final face in detectedAll) {
      final netCenter = PolygonOps.visualCentroid(face.netFloorPolygon);
      if (manualSeeds.any(
        (mz) => PolygonOps.pointInRing(netCenter, mz.polygon),
      )) {
        continue;
      }

      ZoneSeed? matched;
      double bestSeedDist = 75.0;
      for (final old in availableSeeds) {
        final d = (old.visualCenter - netCenter).length;
        if (d < bestSeedDist) {
          bestSeedDist = d;
          matched = old;
        }
      }
      if (matched == null) {
        for (final old in availableSeeds) {
          if (PolygonOps.pointInRing(netCenter, old.polygon)) {
            matched = old;
            break;
          }
        }
      }
      if (matched != null) {
        availableSeeds.remove(matched);
      }

      final idx = result.length + 1;
      result.add(
        DetectedZone(
          id: matched?.id ?? 'auto_$idx',
          matchedSeedId: matched?.id,
          name: matched?.name ??
              (face.isOpenContour ? 'Зона $idx' : 'Комната $idx'),
          boundaryWallIds: face.boundaryWallIds,
          polygon: face.poly,
          netFloorPolygon: face.netFloorPolygon,
          holes: face.holes,
          colorArgb: matched?.colorArgb ??
              paletteArgb[(idx - 1) % paletteArgb.length],
          isManuallyAdjusted: false,
          isOpenContour: face.isOpenContour,
        ),
      );
    }

    return result;
  }

  static Set<(int, int)> _findBridges(Map<int, Set<int>> adj) {
    final disc = <int, int>{};
    final low = <int, int>{};
    final bridges = <(int, int)>{};
    int timer = 0;

    void dfs(int u, int parent) {
      timer++;
      disc[u] = timer;
      low[u] = timer;
      final neighbors = (adj[u] ?? const <int>{}).toList()..sort();
      for (final v in neighbors) {
        if (v == parent) continue;
        if (!disc.containsKey(v)) {
          dfs(v, u);
          low[u] = math.min(low[u]!, low[v]!);
          if (low[v]! > disc[u]!) {
            bridges.add((math.min(u, v), math.max(u, v)));
          }
        } else {
          low[u] = math.min(low[u]!, disc[v]!);
        }
      }
    }

    final keys = adj.keys.toList()..sort();
    for (final k in keys) {
      if (!disc.containsKey(k)) {
        dfs(k, -1);
      }
    }
    return bridges;
  }
}
