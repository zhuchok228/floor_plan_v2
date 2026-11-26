import 'package:floor_plan/core/geometry/electrical_snap.dart';
import 'package:floor_plan/core/geometry/geo_dtos.dart';
import 'package:floor_plan/core/geometry/snapping_engine.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SnappingEngine (BUG-20 regression)', () {
    const horizontalWall = WallGeo(
      id: 'w1',
      start: Vec2(0, 0),
      end: Vec2(400, 0),
      thicknessCm: 20,
    );
    const verticalWall = WallGeo(
      id: 'w2',
      start: Vec2(400, 0),
      end: Vec2(400, 300),
      thicknessCm: 20,
    );

    test('wall faces are NOT snapped during drawWall unless allowWallFaces=true', () {
      // Near wall face at (200, 12) when wall centerline is y=0, halfThick=10
      final resDraw = SnappingEngine.snapPoint(
        const Vec2(200, 12),
        config: const SnapConfig(
          snapToGrid: false,
          snapToWallLines: false,
          snapToMidpoints: false,
          snapAlignmentLines: false,
          snapToWallFaces: true,
        ),
        canvasScale: 1.0,
        walls: const [horizontalWall],
        allowWallFaces: false,
      );
      // Without wall-face snapping enabled, it must stay at (200, 12) rather than jumping to y=10
      expect(resDraw.point.y, closeTo(12.0, 0.01));

      final resTape = SnappingEngine.snapPoint(
        const Vec2(200, 12),
        config: const SnapConfig(
          snapToGrid: false,
          snapToWallLines: false,
          snapToMidpoints: false,
          snapAlignmentLines: false,
          snapToWallFaces: true,
        ),
        canvasScale: 1.0,
        walls: const [horizontalWall],
        allowWallFaces: true,
        preferWallFaces: true,
      );
      expect(resTape.point.y, closeTo(10.0, 0.01));
    });

    test('ignorePoint excludes connected start corner and self walls from pulling back', () {
      // Drawing from (0,0), ignorePoint=(0,0) must skip horizontalWall for line/endpoint pull
      final res = SnappingEngine.snapPoint(
        const Vec2(4, 5),
        config: const SnapConfig(snapToGrid: false, snapToEndpoints: true, snapToWallLines: true),
        canvasScale: 1.0,
        walls: const [horizontalWall],
        ignorePoint: const Vec2(0, 0),
      );
      expect(res.point, equals(const Vec2(4, 5)));
    });

    test('Ortho 90-degree lock is NOT overwritten by snapToWallLines pull', () {
      // Slanted existing wall passes near referenceStart->raw ortho target
      const slanted = WallGeo(
        id: 'slanted',
        start: Vec2(100, -30),
        end: Vec2(260, 40),
        thicknessCm: 15,
      );
      final res = SnappingEngine.snapPoint(
        const Vec2(200, 2), // almost horizontal from (0,0) -> triggers Ortho 90 to y=0
        config: const SnapConfig(
          snapToGrid: false,
          snapToMidpoints: false,
          snapToWallLines: true,
          snapOrtho90: true,
          snapAlignmentLines: false,
        ),
        canvasScale: 1.0,
        walls: const [slanted],
        referenceStart: const Vec2(0, 0),
        allowOrtho: true,
      );
      // Ortho locks horizontal 0° guide (y=0) even though slanted wall is nearby
      expect(res.point.y, closeTo(0.0, 0.01));
      expect(res.guides.any((g) => g.label.contains('0°')), isTrue);
    });

    test('midpoint snap locks onto wall center', () {
      final res = SnappingEngine.snapPoint(
        const Vec2(203, 4),
        config: const SnapConfig(snapToGrid: false, snapToEndpoints: false),
        canvasScale: 1.0,
        walls: const [horizontalWall],
      );
      expect(res.point, equals(const Vec2(200, 0)));
      expect(res.highlight, equals(const Vec2(200, 0)));
    });

    test('grid snap respects gridStepCm when no higher-priority geometric snap matches', () {
      final res = SnappingEngine.snapPoint(
        const Vec2(127.3, 183.8),
        config: const SnapConfig(snapToGrid: true, gridStepCm: 10.0),
        canvasScale: 1.0,
        walls: const [horizontalWall, verticalWall],
      );
      expect(res.point, equals(const Vec2(130, 180)));
    });

    test('endpoint snap wins over grid snap when within snapRadius', () {
      final res = SnappingEngine.snapPoint(
        const Vec2(396, 3),
        config: const SnapConfig(snapToGrid: true, gridStepCm: 5.0),
        canvasScale: 1.0,
        walls: const [horizontalWall, verticalWall],
      );
      expect(res.point, equals(const Vec2(400, 0)));
    });

    test('snapOrtho90 never collapses drawWall endpoint onto ignorePoint / referenceStart', () {
      final resX = SnappingEngine.snapPoint(
        const Vec2(108, 102),
        config: const SnapConfig(snapToGrid: false),
        canvasScale: 1.0,
        walls: const [],
        referenceStart: const Vec2(100, 100),
        ignorePoint: const Vec2(100, 100),
        allowOrtho: true,
      );
      expect((resX.point - const Vec2(100, 100)).length, greaterThan(5.0));
      expect(resX.point, equals(const Vec2(108, 100)));

      final resY = SnappingEngine.snapPoint(
        const Vec2(102, 108),
        config: const SnapConfig(snapToGrid: false),
        canvasScale: 1.0,
        walls: const [],
        referenceStart: const Vec2(100, 100),
        ignorePoint: const Vec2(100, 100),
        allowOrtho: true,
      );
      expect((resY.point - const Vec2(100, 100)).length, greaterThan(5.0));
      expect(resY.point, equals(const Vec2(100, 108)));
    });
  });

  group('ElectricalSnap', () {
    const wall = WallGeo(
      id: 'w1',
      start: Vec2(0, 0),
      end: Vec2(400, 0),
      thicknessCm: 20,
      layersSideACm: 2.0,
      layersSideBCm: 1.0,
    );

    test('socket snaps to wall face offset = halfThick + sideLayers + 8.5 cm', () {
      // Side +A has normal (0, 1), thickness/2 = 10, layersA = 2.0, offset = 8.5 => y = +20.5
      final snapA = ElectricalSnap.snapElectricalToWall(
        const Vec2(150, 25),
        false,
        const [wall],
      );
      expect(snapA.wall?.id, 'w1');
      expect(snapA.sideSign, 1);
      expect(snapA.pos.x, closeTo(150.0, 0.01));
      expect(snapA.pos.y, closeTo(20.5, 0.01));
      expect(snapA.tAlongWall, closeTo(150 / 400, 1e-4));

      // Side -B: y = -(10 + 1 + 8.5) = -19.5
      final snapB = ElectricalSnap.snapElectricalToWall(
        const Vec2(150, -25),
        false,
        const [wall],
      );
      expect(snapB.sideSign, -1);
      expect(snapB.pos.y, closeTo(-19.5, 0.01));
    });

    test('light snaps only to grid and returns null wall binding', () {
      final snap = ElectricalSnap.snapElectricalToWall(
        const Vec2(152.3, 148.9),
        true,
        const [wall],
        snapToGrid: true,
        gridStepCm: 5.0,
      );
      expect(snap.wall, isNull);
      expect(snap.pos, equals(const Vec2(150, 150)));
    });

    test('reprojectElectricalOnWall preserves tAlongWall and sideSign after wall resize', () {
      const resized = WallGeo(
        id: 'w1',
        start: Vec2(0, 0),
        end: Vec2(600, 0),
        thicknessCm: 20,
        layersSideACm: 2.0,
      );
      final reprojected = ElectricalSnap.reprojectElectricalOnWall(
        host: resized,
        tAlongWall: 0.25,
        sideSign: 1,
      );
      expect(reprojected.position.x, closeTo(150.0, 0.01));
      expect(reprojected.position.y, closeTo(20.5, 0.01));
      expect(reprojected.rotationDeg, closeTo(0.0, 0.01));
    });

    test('getElectricalWallBinding binds to nearest wall even beyond old 65-150px corner distance', () {
      final item = ElectricalGeo(
        id: 'e1',
        position: const Vec2(200, 18.5),
        isLight: false,
        hostWallId: 'w1',
      );
      final binding = ElectricalSnap.getElectricalWallBinding(
        item,
        const [wall],
        1.0,
      );
      expect(binding, isNotNull);
      expect(binding!.wall.id, 'w1');
      expect(binding.distCm, closeTo(200.0, 0.01));
    });

    test('findNearestWallsForLightOnWalls returns up to 2 nearest walls inside clearance', () {
      const walls = [
        WallGeo(id: 'top', start: Vec2(0, 0), end: Vec2(400, 0), thicknessCm: 20),
        WallGeo(id: 'left', start: Vec2(0, 0), end: Vec2(0, 300), thicknessCm: 20),
        WallGeo(id: 'right', start: Vec2(400, 0), end: Vec2(400, 300), thicknessCm: 20),
      ];
      final res = ElectricalSnap.findNearestWallsForLightOnWalls(
        const Vec2(120, 80),
        walls,
      );
      expect(res.length, 2);
      expect(res.first.distCm, closeTo(70.0, 0.01)); // 80 - 10
      expect(res[1].distCm, closeTo(110.0, 0.01)); // 120 - 10
    });
  });
}
