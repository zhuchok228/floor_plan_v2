import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/geometry/geo_dtos.dart';
import 'package:floor_plan/core/geometry/polygon_ops.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/core/geometry/wall_graph.dart';

void main() {
  group('WallGraph', () {
    test('4.00x3.00 m room box with 15 cm walls gives exact 12.00 m^2 net & 14.00 m net perimeter (BUG-25)', () {
      // Room box exterior centerline coordinates for clear 400x300 cm interior with 15 cm walls
      final walls = [
        const WallGeo(id: 'w1', start: Vec2(92.5, 92.5), end: Vec2(507.5, 92.5), thicknessCm: 15),
        const WallGeo(id: 'w2', start: Vec2(507.5, 92.5), end: Vec2(507.5, 407.5), thicknessCm: 15),
        const WallGeo(id: 'w3', start: Vec2(507.5, 407.5), end: Vec2(92.5, 407.5), thicknessCm: 15),
        const WallGeo(id: 'w4', start: Vec2(92.5, 407.5), end: Vec2(92.5, 92.5), thicknessCm: 15),
      ];

      final zones = WallGraph.rebuildAutoZones(walls: walls);
      expect(zones.length, 1);
      final z = zones.first;
      expect(z.isOpenContour, isFalse);
      expect(PolygonOps.areaSqM(z.netFloorPolygon), closeTo(12.00, 1e-4));
      expect(PolygonOps.perimeterM(z.netFloorPolygon), closeTo(14.00, 1e-4));
      expect(PolygonOps.areaSqM(z.polygon), closeTo(4.15 * 3.15, 1e-4));
    });

    test('inward offset accounts for wall finishing layers (layersSideACm / BCm)', () {
      final walls = [
        const WallGeo(id: 'w1', start: Vec2(0, 0), end: Vec2(400, 0), thicknessCm: 20, layersSideACm: 2, layersSideBCm: 0),
        const WallGeo(id: 'w2', start: Vec2(400, 0), end: Vec2(400, 300), thicknessCm: 20, layersSideACm: 2, layersSideBCm: 0),
        const WallGeo(id: 'w3', start: Vec2(400, 300), end: Vec2(0, 300), thicknessCm: 20, layersSideACm: 2, layersSideBCm: 0),
        const WallGeo(id: 'w4', start: Vec2(0, 300), end: Vec2(0, 0), thicknessCm: 20, layersSideACm: 2, layersSideBCm: 0),
      ];
      final zones = WallGraph.rebuildAutoZones(walls: walls);
      expect(zones.length, 1);
      // 400 - 2*(10+2) = 376 cm = 3.76 m; 300 - 2*(10+2) = 276 cm = 2.76 m
      expect(PolygonOps.areaSqM(zones.first.netFloorPolygon), closeTo(3.76 * 2.76, 1e-3));
    });

    test('splits crossing X-intersection walls into 4 closed quadrant rooms', () {
      final walls = [
        // Outer 600x400 box
        const WallGeo(id: 'top', start: Vec2(0, 0), end: Vec2(600, 0), thicknessCm: 20),
        const WallGeo(id: 'right', start: Vec2(600, 0), end: Vec2(600, 400), thicknessCm: 20),
        const WallGeo(id: 'bottom', start: Vec2(600, 400), end: Vec2(0, 400), thicknessCm: 20),
        const WallGeo(id: 'left', start: Vec2(0, 400), end: Vec2(0, 0), thicknessCm: 20),
        // Crossing interior partitions (no shared vertex at (300, 200))
        const WallGeo(id: 'h', start: Vec2(0, 200), end: Vec2(600, 200), thicknessCm: 10),
        const WallGeo(id: 'v', start: Vec2(300, 0), end: Vec2(300, 400), thicknessCm: 10),
      ];

      final zones = WallGraph.rebuildAutoZones(walls: walls);
      expect(zones.length, 4);
      for (final z in zones) {
        expect(z.isOpenContour, isFalse);
        // Each quadrant: (300 - 10 - 5) = 285 cm = 2.85 m by (200 - 10 - 5) = 185 cm = 1.85 m
        expect(PolygonOps.areaSqM(z.netFloorPolygon), closeTo(2.85 * 1.85, 1e-3));
      }
    });

    test('subtracts enclosed structural column / island as hole in enclosing room (Tarjan bridge & isolated)', () {
      final walls = [
        // Outer 400x400 room (0,0)->(400,400) with 20cm walls -> 380x380 net = 14.44 m^2
        const WallGeo(id: 'w1', start: Vec2(0, 0), end: Vec2(400, 0), thicknessCm: 20),
        const WallGeo(id: 'w2', start: Vec2(400, 0), end: Vec2(400, 400), thicknessCm: 20),
        const WallGeo(id: 'w3', start: Vec2(400, 400), end: Vec2(0, 400), thicknessCm: 20),
        const WallGeo(id: 'w4', start: Vec2(0, 400), end: Vec2(0, 0), thicknessCm: 20),
        // Inner 20x20 centerline column with 10cm walls -> 30x30 cm outer footprint = 0.09 m^2
        const WallGeo(id: 'c1', start: Vec2(190, 190), end: Vec2(210, 190), thicknessCm: 10),
        const WallGeo(id: 'c2', start: Vec2(210, 190), end: Vec2(210, 210), thicknessCm: 10),
        const WallGeo(id: 'c3', start: Vec2(210, 210), end: Vec2(190, 210), thicknessCm: 10),
        const WallGeo(id: 'c4', start: Vec2(190, 210), end: Vec2(190, 190), thicknessCm: 10),
      ];

      final zones = WallGraph.rebuildAutoZones(walls: walls);
      expect(zones.length, 1);
      expect(zones.first.holes.length, 1);
      final netArea = PolygonOps.areaSqMWithHoles(
        zones.first.netFloorPolygon,
        zones.first.holes,
      );
      expect(netArea, closeTo(3.8 * 3.8 - 0.3 * 0.3, 1e-3));
    });

    test('handles Tarjan bridge connecting outer wall to inner island cleanly', () {
      final walls = [
        const WallGeo(id: 'w1', start: Vec2(0, 0), end: Vec2(500, 0), thicknessCm: 20),
        const WallGeo(id: 'w2', start: Vec2(500, 0), end: Vec2(500, 400), thicknessCm: 20),
        const WallGeo(id: 'w3', start: Vec2(500, 400), end: Vec2(0, 400), thicknessCm: 20),
        const WallGeo(id: 'w4', start: Vec2(0, 400), end: Vec2(0, 0), thicknessCm: 20),
        // Bridge wall from top wall midpoint to column
        const WallGeo(id: 'br', start: Vec2(250, 0), end: Vec2(250, 150), thicknessCm: 10),
        const WallGeo(id: 'c1', start: Vec2(250, 150), end: Vec2(280, 150), thicknessCm: 10),
        const WallGeo(id: 'c2', start: Vec2(280, 150), end: Vec2(280, 180), thicknessCm: 10),
        const WallGeo(id: 'c3', start: Vec2(280, 180), end: Vec2(250, 180), thicknessCm: 10),
        const WallGeo(id: 'c4', start: Vec2(250, 180), end: Vec2(250, 150), thicknessCm: 10),
      ];

      final zones = WallGraph.rebuildAutoZones(walls: walls);
      expect(zones.length, 1);
      expect(zones.first.isOpenContour, isFalse);
      expect(zones.first.holes.length, 1);
    });

    test('preserves parallel walls 12 cm apart without merging nodes', () {
      final walls = [
        const WallGeo(id: 'w1', start: Vec2(0, 0), end: Vec2(300, 0), thicknessCm: 10),
        const WallGeo(id: 'w2', start: Vec2(0, 12), end: Vec2(300, 12), thicknessCm: 10),
      ];
      final zones = WallGraph.rebuildAutoZones(walls: walls);
      expect(zones, isEmpty); // Not merged into degenerate loop
    });

    test('detects open L-contour and preserves user-named / manual zones across rebuilds', () {
      final lWalls = [
        const WallGeo(id: 'w1', start: Vec2(0, 0), end: Vec2(300, 0), thicknessCm: 15),
        const WallGeo(id: 'w2', start: Vec2(300, 0), end: Vec2(300, 200), thicknessCm: 15),
      ];
      final initial = WallGraph.rebuildAutoZones(walls: lWalls);
      expect(initial.length, 1);
      expect(initial.first.isOpenContour, isTrue);

      final seed = ZoneSeed(
        id: initial.first.id,
        name: 'Кухня-ниша',
        visualCenter: PolygonOps.visualCentroid(initial.first.netFloorPolygon),
        polygon: initial.first.polygon,
        colorArgb: 0xFF93C5FD,
      );
      final rebuilt = WallGraph.rebuildAutoZones(
        walls: lWalls,
        existingSeeds: [seed],
      );
      expect(rebuilt.length, 1);
      expect(rebuilt.first.name, 'Кухня-ниша');
      expect(rebuilt.first.colorArgb, 0xFF93C5FD);

      // Manual zone blocks auto-zone inside it
      final manualSeed = ZoneSeed(
        id: 'manual_1',
        name: 'Своя зона',
        visualCenter: const Vec2(150, 100),
        polygon: const [Vec2(0, 0), Vec2(300, 0), Vec2(300, 200), Vec2(0, 200)],
        isManuallyAdjusted: true,
      );
      final withManual = WallGraph.rebuildAutoZones(
        walls: lWalls,
        existingSeeds: [manualSeed],
      );
      expect(withManual.length, 1);
      expect(withManual.first.id, 'manual_1');
      expect(withManual.first.isManuallyAdjusted, isTrue);
    });
  });
}
