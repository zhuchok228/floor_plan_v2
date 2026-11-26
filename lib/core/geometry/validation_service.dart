import 'dart:math' as math;
import 'geo_dtos.dart';
import 'polygon_ops.dart';
import 'segment_ops.dart';
import 'topology_ops.dart';
import 'vec2.dart';

enum ValidationSeverity { error, warning, info }

class ValidationIssue {
  final String id;
  final ValidationSeverity severity;
  final String code;
  final String title;
  final String description;
  final Vec2 worldPosition;
  final List<Vec2> highlightPolygon;
  final Vec2? highlightSegmentA;
  final Vec2? highlightSegmentB;
  final List<String> entityIds;
  final String? fixActionCode;
  final String? fixLabel;

  const ValidationIssue({
    required this.id,
    required this.severity,
    required this.code,
    required this.title,
    required this.description,
    required this.worldPosition,
    this.highlightPolygon = const [],
    this.highlightSegmentA,
    this.highlightSegmentB,
    this.entityIds = const [],
    this.fixActionCode,
    this.fixLabel,
  });
}

abstract final class ValidationService {
  static List<ValidationIssue> validate({
    required List<WallGeo> walls,
    required List<OpeningGeo> openings,
    required List<FurnitureGeo> objects,
    required List<ElectricalGeo> electrical,
    List<ConstructiveGeo> constructives = const [],
    List<ZoneSeed> zones = const [],
  }) {
    final issues = <ValidationIssue>[];

    final activeWalls =
        walls.where((w) => w.statusName != 'demolish').toList();
    final activeOpenings =
        openings.where((o) => o.statusName != 'demolish').toList();
    final activeConstructives = constructives
        .where((c) => c.statusName != 'demolish' && c.subtractsFloorArea)
        .toList();

    final objectObbs = <String, List<Vec2>>{
      for (final obj in objects)
        obj.id: _buildObb(
          obj.position,
          obj.widthMeters * 100.0,
          obj.depthMeters * 100.0,
          obj.rotationDeg,
        ),
    };

    // 1. Door swing collisions (with furniture, constructives, and other doors)
    final doorSectors = <({OpeningGeo door, List<Vec2> poly})>[];
    for (final op in activeOpenings) {
      if (!op.isDoor) continue;
      final sector = _buildDoorSwingSector(op);
      if (sector.length >= 3) {
        doorSectors.add((door: op, poly: sector));
      }
    }

    for (int i = 0; i < doorSectors.length; i++) {
      final dA = doorSectors[i];

      // Door vs furniture
      for (final obj in objects) {
        final obb = objectObbs[obj.id]!;
        if (_polygonsOverlap(dA.poly, obb)) {
          issues.add(
            ValidationIssue(
              id: 'door_obj_${dA.door.id}_${obj.id}',
              severity: ValidationSeverity.warning,
              code: 'door_furniture_collision',
              title: 'Коллизия двери с мебелью',
              description:
                  'Полотно двери пересекает "${obj.name.isEmpty ? "объект" : obj.name}".',
              worldPosition: dA.door.position,
              highlightPolygon: dA.poly,
              entityIds: [dA.door.id, obj.id],
              fixActionCode: 'flip_door_vertical',
              fixLabel: 'Поменять открывание',
            ),
          );
        }
      }

      // Door vs constructive columns/shafts
      for (final c in activeConstructives) {
        if (c.footprintPolygon.length >= 3 &&
            _polygonsOverlap(dA.poly, c.footprintPolygon)) {
          issues.add(
            ValidationIssue(
              id: 'door_cons_${dA.door.id}_${c.id}',
              severity: ValidationSeverity.warning,
              code: 'door_constructive_collision',
              title: 'Дверь задевает колонну / шахту',
              description:
                  'Сектор открывания двери пересекает конструктивный элемент.',
              worldPosition: dA.door.position,
              highlightPolygon: dA.poly,
              entityIds: [dA.door.id, c.id],
              fixActionCode: 'flip_door_vertical',
              fixLabel: 'Поменять открывание',
            ),
          );
        }
      }

      // Door vs door
      for (int j = i + 1; j < doorSectors.length; j++) {
        final dB = doorSectors[j];
        if (_polygonsOverlap(dA.poly, dB.poly)) {
          issues.add(
            ValidationIssue(
              id: 'door_door_${dA.door.id}_${dB.door.id}',
              severity: ValidationSeverity.warning,
              code: 'door_door_collision',
              title: 'Столкновение дверей',
              description:
                  'Секторы открывания двух дверей пересекаются между собой.',
              worldPosition: dA.door.position,
              highlightPolygon: dA.poly,
              entityIds: [dA.door.id, dB.door.id],
              fixActionCode: 'flip_door_vertical',
              fixLabel: 'Поменять открывание',
            ),
          );
        }
      }
    }

    // 2. Narrow passages (<700 mm living, <600 mm bath/WC, <900 mm front of swing wardrobe/oven)
    final reportedPairs = <String>{};
    for (int i = 0; i < objects.length; i++) {
      final obj = objects[i];
      final obb = objectObbs[obj.id]!;
      final minPassCm = _isInWetZone(obj.position, zones) ? 60.0 : 70.0;

      // 2a. Object to other objects
      for (int j = i + 1; j < objects.length; j++) {
        final other = objects[j];
        final otherObb = objectObbs[other.id]!;
        final pairMinCm =
            (_isInWetZone(other.position, zones) && minPassCm == 60.0)
                ? 60.0
                : math.max(minPassCm, _isInWetZone(other.position, zones) ? 60.0 : 70.0);
        final closest = _closestPointsBetweenPolygons(obb, otherObb);
        if (closest.distCm >= 4.0 && closest.distCm < pairMinCm) {
          final key = '${obj.id}_${other.id}';
          if (reportedPairs.add(key)) {
            final mm = (closest.distCm * 10.0).round();
            final reqMm = (pairMinCm * 10.0).round();
            issues.add(
              ValidationIssue(
                id: 'narrow_obj_$key',
                severity: ValidationSeverity.warning,
                code: 'narrow_passage',
                title: 'Узкий проход: $mm мм',
                description:
                    'Между "${obj.name.isEmpty ? "объект 1" : obj.name}" и "${other.name.isEmpty ? "объект 2" : other.name}" $mm мм (норма ≥ $reqMm мм).',
                worldPosition: Vec2(
                  (closest.a.x + closest.b.x) / 2.0,
                  (closest.a.y + closest.b.y) / 2.0,
                ),
                highlightSegmentA: closest.a,
                highlightSegmentB: closest.b,
                entityIds: [obj.id, other.id],
              ),
            );
          }
        }
      }

      // 2b. Object to walls (subtracting wall half thickness)
      for (final w in activeWalls) {
        final closest = _closestPointsPolyToWall(obb, w);
        final clearDistCm = closest.distCm - (w.totalEffectiveThicknessCm / 2.0);
        if (clearDistCm >= 4.0 && clearDistCm < minPassCm) {
          final mm = (clearDistCm * 10.0).round();
          final reqMm = (minPassCm * 10.0).round();
          issues.add(
            ValidationIssue(
              id: 'narrow_wall_${obj.id}_${w.id}',
              severity: ValidationSeverity.warning,
              code: 'narrow_passage',
              title: 'Узкий проход у стены: $mm мм',
              description:
                  'Проход между "${obj.name.isEmpty ? "мебелью" : obj.name}" и стеной составляет $mm мм (норма ≥ $reqMm мм).',
              worldPosition: Vec2(
                (closest.a.x + closest.b.x) / 2.0,
                (closest.a.y + closest.b.y) / 2.0,
              ),
              highlightSegmentA: closest.a,
              highlightSegmentB: closest.b,
              entityIds: [obj.id, w.id],
            ),
          );
        }
      }

      // 2c. Object to constructive columns/shafts
      for (final c in activeConstructives) {
        if (c.footprintPolygon.length < 3) continue;
        final closest = _closestPointsBetweenPolygons(obb, c.footprintPolygon);
        if (closest.distCm >= 4.0 && closest.distCm < minPassCm) {
          final mm = (closest.distCm * 10.0).round();
          final reqMm = (minPassCm * 10.0).round();
          issues.add(
            ValidationIssue(
              id: 'narrow_cons_${obj.id}_${c.id}',
              severity: ValidationSeverity.warning,
              code: 'narrow_passage',
              title: 'Узкий проход у колонны: $mm мм',
              description:
                  'Проход у конструктивного элемента $mm мм (норма ≥ $reqMm мм).',
              worldPosition: Vec2(
                (closest.a.x + closest.b.x) / 2.0,
                (closest.a.y + closest.b.y) / 2.0,
              ),
              highlightSegmentA: closest.a,
              highlightSegmentB: closest.b,
              entityIds: [obj.id, c.id],
            ),
          );
        }
      }

      // 2d. Front clearance 900 mm for swing wardrobe / oven / appliances
      if (_needs900mmFrontClearance(obj)) {
        final frontZone = _buildFrontClearanceRect(obj, 90.0);
        bool blockedFront = false;
        String blockerName = 'препятствие';
        String blockerId = '';

        for (int j = 0; j < objects.length; j++) {
          if (i == j) continue;
          final other = objects[j];
          final otherObb = objectObbs[other.id]!;
          if (_polygonsOverlap(frontZone, otherObb) &&
              !_polygonsOverlap(obb, otherObb)) {
            blockedFront = true;
            blockerName = other.name.isEmpty ? 'мебель' : other.name;
            blockerId = other.id;
            break;
          }
        }
        if (!blockedFront) {
          for (final c in activeConstructives) {
            if (c.footprintPolygon.length >= 3 &&
                _polygonsOverlap(frontZone, c.footprintPolygon)) {
              blockedFront = true;
              blockerName = 'колонну/шахту';
              blockerId = c.id;
              break;
            }
          }
        }
        if (!blockedFront) {
          for (final w in activeWalls) {
            final closest = _closestPointsPolyToWall(frontZone, w);
            if (closest.distCm < w.totalEffectiveThicknessCm / 2.0 - 2.0) {
              blockedFront = true;
              blockerName = 'стену';
              blockerId = w.id;
              break;
            }
          }
        }

        if (blockedFront) {
          issues.add(
            ValidationIssue(
              id: 'front900_${obj.id}',
              severity: ValidationSeverity.warning,
              code: 'narrow_front_clearance',
              title: 'Зона открывания < 900 мм',
              description:
                  'Перед "${obj.name.isEmpty ? "шкафом/техникой" : obj.name}" менее 900 мм (препятствие: $blockerName).',
              worldPosition: obj.position,
              highlightPolygon: frontZone,
              entityIds: [obj.id, if (blockerId.isNotEmpty) blockerId],
            ),
          );
        }
      }
    }

    // 3. PUE wet zones (< 600 mm non-IP44 socket near bath/shower) & blocked sockets
    final wetFixtures = objects.where((o) {
      final lower = o.name.toLowerCase();
      return lower.contains('ванн') || lower.contains('душев');
    }).toList();

    final blockingFurniture = objects.where((o) {
      final lower = o.name.toLowerCase();
      return lower.contains('шкаф') ||
          lower.contains('холодильник') ||
          lower.contains('стеллаж') ||
          lower.contains('пенал') ||
          o.heightMeters >= 1.50;
    }).toList();

    for (final el in electrical) {
      if (el.isLight) continue;
      final sub = el.subType.toLowerCase();
      final isSocket = sub.startsWith('socket');
      if (!isSocket) continue;

      if (!sub.contains('ip44')) {
        for (final wet in wetFixtures) {
          final wetObb = objectObbs[wet.id]!;
          final distCm = _pointToPolygonDistance(el.position, wetObb);
          if (distCm < 60.0) {
            issues.add(
              ValidationIssue(
                id: 'pue_wet_${el.id}_${wet.id}',
                severity: ValidationSeverity.error,
                code: 'pue_wet_zone',
                title: 'ПУЭ: розетка без IP44 в мокрой зоне',
                description:
                    'Розетка ближе 600 мм (${(distCm * 10).round()} мм) к "${wet.name}". Требуется IP44 или перенос.',
                worldPosition: el.position,
                entityIds: [el.id, wet.id],
                fixActionCode: 'upgrade_ip44',
                fixLabel: 'Заменить на IP44',
              ),
            );
            break;
          }
        }
      }

      for (final blocker in blockingFurniture) {
        final obb = objectObbs[blocker.id]!;
        final distCm = _pointToPolygonDistance(el.position, obb);
        if (distCm <= 6.0 &&
            el.heightFromFloorMm < blocker.heightMeters * 1000.0) {
          issues.add(
            ValidationIssue(
              id: 'blocked_socket_${el.id}_${blocker.id}',
              severity: ValidationSeverity.warning,
              code: 'blocked_socket',
              title: 'Розетка перекрыта мебелью',
              description:
                  'Розетка на высоте ${el.heightFromFloorMm.round()} мм перекрывается объектом "${blocker.name}".',
              worldPosition: el.position,
              entityIds: [el.id, blocker.id],
            ),
          );
          break;
        }
      }
    }

    return issues;
  }

  static bool _isInWetZone(Vec2 pos, List<ZoneSeed> zones) {
    for (final z in zones) {
      final lower = z.name.toLowerCase();
      final isWet = lower.contains('санузел') ||
          lower.contains('ванн') ||
          lower.contains('туалет') ||
          lower.contains('душ') ||
          lower == 'су' ||
          lower.startsWith('су ') ||
          lower.startsWith('с/у');
      if (!isWet) continue;
      final ring = (z.netFloorPolygon != null && z.netFloorPolygon!.length >= 3)
          ? z.netFloorPolygon!
          : z.polygon;
      if (PolygonOps.pointInPolygon(pos, ring, holes: z.holes)) {
        return true;
      }
    }
    return false;
  }

  static bool _needs900mmFrontClearance(FurnitureGeo obj) {
    final lower = obj.name.toLowerCase();
    if (lower.contains('шкаф-купе')) return false;
    return lower.contains('шкаф') ||
        lower.contains('гардероб') ||
        lower.contains('духовк') ||
        lower.contains('плита') ||
        lower.contains('стиральн') ||
        lower.contains('посудомо');
  }

  static List<Vec2> _buildFrontClearanceRect(FurnitureGeo obj, double depthCm) {
    final hw = math.max(5.0, obj.widthMeters * 50.0 - 4.0);
    final hd = obj.depthMeters * 50.0;
    final rad = obj.rotationDeg * math.pi / 180.0;
    final c = math.cos(rad);
    final s = math.sin(rad);
    Vec2 world(double lx, double ly) => Vec2(
          obj.position.x + lx * c - ly * s,
          obj.position.y + lx * s + ly * c,
        );
    // Front of furniture faces local +Y (beyond +hd + 2 cm to +hd + depthCm).
    return [
      world(-hw, hd + 2.0),
      world(hw, hd + 2.0),
      world(hw, hd + depthCm),
      world(-hw, hd + depthCm),
    ];
  }

  static List<Vec2> _buildDoorSwingSector(OpeningGeo op) {
    final wCm = op.widthMeters * 100.0;
    if (wCm < 10.0) return const [];
    final dirX = op.flipHorizontal ? -1.0 : 1.0;
    final dirY = op.flipVertical ? -1.0 : 1.0;
    final hingeLocal = Vec2(-wCm * 0.5 * dirX, 0.0);
    final radius = wCm * 0.94;
    final startAngle = dirX > 0
        ? (dirY > 0 ? 0.0 : -math.pi / 2.0)
        : (dirY > 0 ? math.pi / 2.0 : -math.pi);

    final c = math.cos(op.rotation);
    final s = math.sin(op.rotation);
    Vec2 toWorld(Vec2 local) => Vec2(
          op.position.x + local.x * c - local.y * s,
          op.position.y + local.x * s + local.y * c,
        );

    final pts = <Vec2>[toWorld(hingeLocal)];
    const steps = 10;
    // Trim 4 degrees near the closed wall leaf so the wall jamb itself doesn't trigger.
    final a0 = startAngle + 0.07;
    final a1 = startAngle + math.pi / 2.0 - 0.03;
    for (int i = 0; i <= steps; i++) {
      final a = a0 + (a1 - a0) * (i / steps);
      pts.add(
        toWorld(
          Vec2(
            hingeLocal.x + radius * math.cos(a),
            hingeLocal.y + radius * math.sin(a),
          ),
        ),
      );
    }
    return pts;
  }

  static List<Vec2> _buildObb(
    Vec2 center,
    double widthCm,
    double depthCm,
    double rotationDeg,
  ) {
    final hw = widthCm / 2.0;
    final hd = depthCm / 2.0;
    final rad = rotationDeg * math.pi / 180.0;
    final c = math.cos(rad);
    final s = math.sin(rad);
    Vec2 corner(double lx, double ly) => Vec2(
          center.x + lx * c - ly * s,
          center.y + lx * s + ly * c,
        );
    return [
      corner(-hw, -hd),
      corner(hw, -hd),
      corner(hw, hd),
      corner(-hw, hd),
    ];
  }

  static bool _polygonsOverlap(List<Vec2> a, List<Vec2> b) {
    if (a.length < 3 || b.length < 3) return false;
    for (final p in a) {
      if (PolygonOps.pointInRing(p, b, includeBoundary: false)) return true;
    }
    for (final p in b) {
      if (PolygonOps.pointInRing(p, a, includeBoundary: false)) return true;
    }
    for (int i = 0; i < a.length; i++) {
      final a1 = a[i];
      final a2 = a[(i + 1) % a.length];
      for (int j = 0; j < b.length; j++) {
        final b1 = b[j];
        final b2 = b[(j + 1) % b.length];
        final inter = SegmentOps.segmentIntersection(a1, a2, b1, b2);
        if (inter != null &&
            inter.t > 0.01 &&
            inter.t < 0.99 &&
            inter.u > 0.01 &&
            inter.u < 0.99) {
          return true;
        }
      }
    }
    return false;
  }

  static ({double distCm, Vec2 a, Vec2 b}) _closestPointsBetweenPolygons(
    List<Vec2> p1,
    List<Vec2> p2,
  ) {
    if (_polygonsOverlap(p1, p2)) {
      return (distCm: 0.0, a: p1.first, b: p2.first);
    }
    double best = double.infinity;
    Vec2 bestA = p1.first;
    Vec2 bestB = p2.first;

    void checkVerticesAgainstEdges(List<Vec2> pts, List<Vec2> edges, bool flip) {
      for (final v in pts) {
        for (int i = 0; i < edges.length; i++) {
          final e1 = edges[i];
          final e2 = edges[(i + 1) % edges.length];
          final proj = SegmentOps.projectPointOnSegment(v, e1, e2);
          final d = (v - proj).length;
          if (d < best) {
            best = d;
            bestA = flip ? proj : v;
            bestB = flip ? v : proj;
          }
        }
      }
    }

    checkVerticesAgainstEdges(p1, p2, false);
    checkVerticesAgainstEdges(p2, p1, true);
    return (distCm: best, a: bestA, b: bestB);
  }

  static ({double distCm, Vec2 a, Vec2 b}) _closestPointsPolyToWall(
    List<Vec2> poly,
    WallGeo w,
  ) {
    final pts = w.bulgeFactor.abs() >= 1e-4
        ? TopologyOps.tessellateArcPoints(w.start, w.end, w.bulgeFactor)
        : [w.start, w.end];

    double best = double.infinity;
    Vec2 bestA = poly.first;
    Vec2 bestB = w.start;

    for (final v in poly) {
      for (int i = 0; i < pts.length - 1; i++) {
        final proj = SegmentOps.projectPointOnSegment(v, pts[i], pts[i + 1]);
        final d = (v - proj).length;
        if (d < best) {
          best = d;
          bestA = v;
          bestB = proj;
        }
      }
    }
    for (final wp in pts) {
      if (PolygonOps.pointInRing(wp, poly)) {
        return (distCm: 0.0, a: wp, b: wp);
      }
      for (int i = 0; i < poly.length; i++) {
        final e1 = poly[i];
        final e2 = poly[(i + 1) % poly.length];
        final proj = SegmentOps.projectPointOnSegment(wp, e1, e2);
        final d = (wp - proj).length;
        if (d < best) {
          best = d;
          bestA = proj;
          bestB = wp;
        }
      }
    }
    return (distCm: best, a: bestA, b: bestB);
  }

  static double _pointToPolygonDistance(Vec2 pt, List<Vec2> poly) {
    if (PolygonOps.pointInRing(pt, poly)) return 0.0;
    double best = double.infinity;
    for (int i = 0; i < poly.length; i++) {
      final d = SegmentOps.distanceToSegment(
        pt,
        poly[i],
        poly[(i + 1) % poly.length],
      );
      if (d < best) best = d;
    }
    return best;
  }
}
