import 'package:floor_plan/core/geometry/clearance_ops.dart';
import 'package:floor_plan/core/geometry/geo_dtos.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/core/geometry/wall_deductions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WallDeductions', () {
    test('orthogonal closed rectangle deducts half thickness at both ends', () {
      const top = WallGeo(id: 'w1', start: Vec2(0, 0), end: Vec2(400, 0), thicknessCm: 20);
      const right = WallGeo(id: 'w2', start: Vec2(400, 0), end: Vec2(400, 300), thicknessCm: 20);
      const bottom = WallGeo(id: 'w3', start: Vec2(400, 300), end: Vec2(0, 300), thicknessCm: 20);
      const left = WallGeo(id: 'w4', start: Vec2(0, 300), end: Vec2(0, 0), thicknessCm: 20);
      const walls = [top, right, bottom, left];

      final ded = WallDeductions.calcWallDeductions(top, walls);
      expect(ded.$1, closeTo(10.0, 0.01));
      expect(ded.$2, closeTo(10.0, 0.01));
      expect(WallDeductions.calcWallInternalLength(top, walls), closeTo(3.80, 0.01));
    });

    test('asymmetric finishing layers yield distinct Side A and Side B deductions', () {
      const main = WallGeo(
        id: 'w1',
        start: Vec2(0, 0),
        end: Vec2(400, 0),
        thicknessCm: 20,
        layersSideACm: 4.0,
        layersSideBCm: 0.0,
      );
      const left = WallGeo(
        id: 'w2',
        start: Vec2(0, 0),
        end: Vec2(0, 300),
        thicknessCm: 15,
        layersSideACm: 3.0,
        layersSideBCm: 1.0,
      );
      final sides = WallDeductions.calcWallDeductionsBySide(main, [main, left]);
      expect(sides.startSideACm, greaterThan(7.5));
      expect(sides.startSideBCm, greaterThan(7.5));
      expect(sides.endSideACm, closeTo(0.0, 0.01));
    });

    test('angled 45-degree wall joint computes bounded intersection without over-deduction', () {
      const base = WallGeo(id: 'w1', start: Vec2(0, 0), end: Vec2(300, 0), thicknessCm: 20);
      const diag = WallGeo(id: 'w2', start: Vec2(0, 0), end: Vec2(200, 200), thicknessCm: 20);

      final dedBase = WallDeductions.calcWallDeductions(base, [base, diag]);
      final dedDiag = WallDeductions.calcWallDeductions(diag, [base, diag]);
      expect(dedBase.$1, greaterThan(5.0));
      expect(dedBase.$1, lessThan(45.0));
      expect(dedDiag.$1, greaterThan(5.0));
      expect(dedDiag.$1, lessThan(45.0));
    });

    test('non-touching parallel gap wall within 18cm is NOT falsely deducted', () {
      const w1 = WallGeo(id: 'w1', start: Vec2(0, 0), end: Vec2(300, 0), thicknessCm: 15);
      // Starts 18cm past w1.end (not touching!)
      const w2 = WallGeo(id: 'w2', start: Vec2(318, -100), end: Vec2(318, 100), thicknessCm: 15);

      final ded = WallDeductions.calcWallDeductions(w1, [w1, w2]);
      expect(ded.$1, closeTo(0.0, 0.01));
      expect(ded.$2, closeTo(0.0, 0.01));
    });

    test('T-junction splits perpendicular wall internal clearance accurately', () {
      const top = WallGeo(id: 'w1', start: Vec2(0, 0), end: Vec2(600, 0), thicknessCm: 20);
      const partition = WallGeo(id: 'w2', start: Vec2(300, 0), end: Vec2(300, 300), thicknessCm: 10);

      final dedPart = WallDeductions.calcWallDeductions(partition, [top, partition]);
      expect(dedPart.$1, closeTo(10.0, 0.01));
      expect(dedPart.$2, closeTo(0.0, 0.01));
    });

    test('zero-length degenerate wall returns zero deductions safely', () {
      const deg = WallGeo(id: 'deg', start: Vec2(10, 10), end: Vec2(10, 10), thicknessCm: 20);
      final ded = WallDeductions.calcWallDeductions(deg, [deg]);
      expect(ded, (0.0, 0.0));
    });
  });

  group('ClearanceOps', () {
    const roomWalls = [
      WallGeo(id: 'top', start: Vec2(0, 0), end: Vec2(400, 0), thicknessCm: 20),
      WallGeo(id: 'right', start: Vec2(400, 0), end: Vec2(400, 300), thicknessCm: 20),
      WallGeo(id: 'bottom', start: Vec2(400, 300), end: Vec2(0, 300), thicknessCm: 20),
      WallGeo(id: 'left', start: Vec2(0, 300), end: Vec2(0, 0), thicknessCm: 20),
    ];

    test('axis-aligned furniture computes exact clearances to all 4 walls', () {
      // Box 200x100 cm at center (200, 150): halfW=100, halfD=50.
      // Inner faces at x=10, x=390, y=10, y=290.
      // Left clearance = (200 - 100 - 10) = 90 cm = 0.90 m
      // Top clearance = (150 - 50 - 10) = 90 cm = 0.90 m
      const sofa = FurnitureGeo(
        id: 'f1',
        position: Vec2(200, 150),
        widthMeters: 2.0,
        depthMeters: 1.0,
        rotationDeg: 0,
      );
      final d = ClearanceOps.computeFurnitureWallDistances(sofa, roomWalls);
      expect(d.halfExtentXCm, closeTo(100.0, 0.01));
      expect(d.halfExtentYCm, closeTo(50.0, 0.01));
      expect(d.leftDistM, closeTo(0.90, 0.01));
      expect(d.rightDistM, closeTo(0.90, 0.01));
      expect(d.topDistM, closeTo(0.90, 0.01));
      expect(d.bottomDistM, closeTo(0.90, 0.01));
    });

    test('rotated 90-deg furniture swaps X and Y clearances accurately', () {
      const bed = FurnitureGeo(
        id: 'f2',
        position: Vec2(200, 150),
        widthMeters: 2.0,
        depthMeters: 1.0,
        rotationDeg: 90,
      );
      final d = ClearanceOps.computeFurnitureWallDistances(bed, roomWalls);
      // Now halfExtentX = 50, halfExtentY = 100
      // Left = (200 - 50 - 10)/100 = 1.40 m, Top = (150 - 100 - 10)/100 = 0.40 m
      expect(d.halfExtentXCm, closeTo(50.0, 0.01));
      expect(d.halfExtentYCm, closeTo(100.0, 0.01));
      expect(d.leftDistM, closeTo(1.40, 0.01));
      expect(d.rightDistM, closeTo(1.40, 0.01));
      expect(d.topDistM, closeTo(0.40, 0.01));
      expect(d.bottomDistM, closeTo(0.40, 0.01));
    });

    test('rotated 45-deg furniture uses trig projected bounding extents', () {
      const table = FurnitureGeo(
        id: 'f3',
        position: Vec2(200, 150),
        widthMeters: 1.0,
        depthMeters: 1.0,
        rotationDeg: 45,
      );
      final d = ClearanceOps.computeFurnitureWallDistances(table, roomWalls);
      // halfW=50, halfD=50 at 45 deg -> ext = 50 * sqrt(2) ~= 70.7107
      expect(d.halfExtentXCm, closeTo(70.71, 0.05));
      expect(d.halfExtentYCm, closeTo(70.71, 0.05));
      expect(d.leftDistM, closeTo((200 - 70.7107 - 10) / 100.0, 0.01));
    });

    test('wall finishing layers reduce furniture clearance distance', () {
      const thickFinishWall = [
        WallGeo(
          id: 'left',
          start: Vec2(0, 300),
          end: Vec2(0, 0),
          thicknessCm: 20,
          layersSideACm: 5.0,
          layersSideBCm: 5.0,
        ),
      ];
      const cabinet = FurnitureGeo(
        id: 'f4',
        position: Vec2(100, 150),
        widthMeters: 1.0,
        depthMeters: 0.6,
        rotationDeg: 0,
      );
      final d = ClearanceOps.computeFurnitureWallDistances(cabinet, thickFinishWall);
      // 100 - 50 - (10 + 5) = 35 cm = 0.35 m
      expect(d.leftDistM, closeTo(0.35, 0.01));
    });
  });
}
