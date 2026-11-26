import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/geometry/geo_dtos.dart';
import 'package:floor_plan/core/geometry/validation_service.dart';
import 'package:floor_plan/core/geometry/vec2.dart';

void main() {
  group('ValidationService Ergonomics & PUE Checks (M5-6)', () {
    test('detects door swing colliding with furniture and other door', () {
      final doorA = const OpeningGeo(
        id: 'd1',
        position: Vec2(100, 0),
        widthMeters: 0.9,
        isDoor: true,
        rotation: 0.0,
      );
      final doorB = const OpeningGeo(
        id: 'd2',
        position: Vec2(120, 40),
        widthMeters: 0.9,
        isDoor: true,
        rotation: 1.5708,
      );
      final bed = const FurnitureGeo(
        id: 'f1',
        position: Vec2(100, 55),
        widthMeters: 1.4,
        depthMeters: 0.6,
        name: 'Кровать',
      );

      final issues = ValidationService.validate(
        walls: const [],
        openings: [doorA, doorB],
        objects: [bed],
        electrical: const [],
      );

      expect(
        issues.any((i) => i.code == 'door_furniture_collision'),
        isTrue,
      );
      expect(
        issues.any((i) => i.code == 'door_door_collision'),
        isTrue,
      );
      final doorIssue =
          issues.firstWhere((i) => i.code == 'door_furniture_collision');
      expect(doorIssue.fixActionCode, 'flip_door_vertical');
    });

    test('enforces 700mm living / 600mm bath / 900mm wardrobe front clearances while ignoring flush contact', () {
      // Flush sofa against wall (dist ~ 0 cm) -> no false positive.
      final wall = const WallGeo(
        id: 'w1',
        start: Vec2(0, 0),
        end: Vec2(400, 0),
        thicknessCm: 15.0,
      );
      final flushSofa = const FurnitureGeo(
        id: 'sofa',
        position: Vec2(200, 57.5), // 7.5 cm half wall + 50 cm half depth = flush!
        widthMeters: 2.0,
        depthMeters: 1.0,
        name: 'Диван прямой',
      );
      final flushIssues = ValidationService.validate(
        walls: [wall],
        openings: const [],
        objects: [flushSofa],
        electrical: const [],
      );
      expect(flushIssues.where((i) => i.code == 'narrow_passage'), isEmpty);

      // Living passage 550 mm (< 700 mm) -> narrow_passage
      final tableA = const FurnitureGeo(
        id: 't1',
        position: Vec2(100, 100),
        widthMeters: 1.0,
        depthMeters: 0.6,
        name: 'Стол 1',
      );
      final tableB = const FurnitureGeo(
        id: 't2',
        position: Vec2(100, 215), // gap = 215 - 100 - 30 - 30 = 55 cm = 550 mm
        widthMeters: 1.0,
        depthMeters: 0.6,
        name: 'Стол 2',
      );
      final livingIssues = ValidationService.validate(
        walls: const [],
        openings: const [],
        objects: [tableA, tableB],
        electrical: const [],
      );
      expect(livingIssues.any((i) => i.code == 'narrow_passage'), isTrue);

      // Same 650 mm passage inside a bathroom zone (>= 600 mm) -> allowed!
      final bathZone = const ZoneSeed(
        id: 'z_bath',
        name: 'Санузел',
        visualCenter: Vec2(100, 150),
        polygon: [Vec2(0, 0), Vec2(300, 0), Vec2(300, 300), Vec2(0, 300)],
      );
      final bathTableB = const FurnitureGeo(
        id: 't2_bath',
        position: Vec2(100, 225), // gap = 65 cm = 650 mm
        widthMeters: 1.0,
        depthMeters: 0.6,
        name: 'Тумба',
      );
      final bathIssues = ValidationService.validate(
        walls: const [],
        openings: const [],
        objects: [tableA, bathTableB],
        electrical: const [],
        zones: [bathZone],
      );
      expect(bathIssues.where((i) => i.code == 'narrow_passage'), isEmpty);

      // Front of swing wardrobe < 900 mm -> narrow_front_clearance
      final wardrobe = const FurnitureGeo(
        id: 'w_swing',
        position: Vec2(200, 100),
        widthMeters: 1.2,
        depthMeters: 0.6,
        name: 'Шкаф распашной',
      );
      final blocker = const FurnitureGeo(
        id: 'bed_front',
        position: Vec2(200, 230), // front starts at 130, blocker starts at 190 => 60 cm < 90 cm
        widthMeters: 1.4,
        depthMeters: 0.8,
        name: 'Кровать',
      );
      final frontIssues = ValidationService.validate(
        walls: const [],
        openings: const [],
        objects: [wardrobe, blocker],
        electrical: const [],
      );
      expect(
        frontIssues.any((i) => i.code == 'narrow_front_clearance'),
        isTrue,
      );
    });

    test('detects PUE wet-zone socket < 600mm without IP44 and blocked socket behind fridge', () {
      final bath = const FurnitureGeo(
        id: 'bath',
        position: Vec2(100, 100),
        widthMeters: 1.7,
        depthMeters: 0.75,
        name: 'Ванна акриловая',
      );
      final nonIp44 = const ElectricalGeo(
        id: 'sock1',
        position: Vec2(100, 155), // 17.5 cm from bath edge (< 60 cm)
        subType: 'socket_single',
      );
      final ip44 = const ElectricalGeo(
        id: 'sock_ip44',
        position: Vec2(120, 155),
        subType: 'socket_ip44',
      );

      final fridge = const FurnitureGeo(
        id: 'fridge',
        position: Vec2(400, 100),
        widthMeters: 0.6,
        depthMeters: 0.65,
        heightMeters: 1.95,
        name: 'Холодильник',
      );
      final blockedSock = const ElectricalGeo(
        id: 'sock_blk',
        position: Vec2(400, 100),
        subType: 'socket_single',
        heightFromFloorMm: 300.0,
      );

      final issues = ValidationService.validate(
        walls: const [],
        openings: const [],
        objects: [bath, fridge],
        electrical: [nonIp44, ip44, blockedSock],
      );

      final pueIssues =
          issues.where((i) => i.code == 'pue_wet_zone').toList();
      expect(pueIssues.length, 1);
      expect(pueIssues.first.entityIds, contains('sock1'));
      expect(pueIssues.first.fixActionCode, 'upgrade_ip44');

      expect(
        issues.any(
          (i) => i.code == 'blocked_socket' && i.entityIds.contains('sock_blk'),
        ),
        isTrue,
      );
    });
  });
}
