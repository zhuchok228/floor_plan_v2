import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/constructive_element.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/tile_layout_config.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/features/tile_studio/tile_calculator.dart';
import 'package:floor_plan/features/tile_studio/tile_elevation_builder.dart';

void main() {
  group('WallGraph Constructives & Arc Walls + Tile Elevation (M5-5)', () {
    test('subtracts columnRect and shaft from RoomZone area, tile area, and adds outer tile faces & skirting', () {
      final walls = [
        Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 15),
        Wall(const Vec2(400, 0), const Vec2(400, 400), thicknessCm: 15),
        Wall(const Vec2(400, 400), const Vec2(0, 400), thicknessCm: 15),
        Wall(const Vec2(0, 400), const Vec2(0, 0), thicknessCm: 15),
      ];
      final column = ConstructiveElement(
        kind: ConstructiveKind.columnRect,
        position: const Vec2(200, 200),
        widthCm: 40,
        depthCm: 40,
      );
      final shaft = ConstructiveElement(
        kind: ConstructiveKind.shaft,
        position: const Vec2(120, 120),
        widthCm: 80,
        depthCm: 50,
      );

      final doc = ProjectDocument(
        walls: walls,
        constructiveElements: [column, shaft],
      );
      doc.rebuildAutoZones();

      expect(doc.zones.length, 1);
      final zone = doc.zones.first;
      expect(zone.holes.length, 2);

      // Net interior room is 385x385 cm = 14.8225 m², minus 0.16 m² column - 0.40 m² shaft = 14.2625 m²
      expect(zone.areaSqM, closeTo(14.8225 - 0.16 - 0.40, 0.02));

      // Floor tile layout respects holes
      final tileReport = TileLayoutCalculator.calculate(
        zone.effectiveFloorPolygon,
        TileLayoutConfig(tileWidthMm: 400, tileHeightMm: 400),
        holes: zone.holes,
      );
      expect(tileReport.holesAreaSqM, closeTo(0.16 + 0.40, 0.01));
      expect(tileReport.netSurfaceAreaSqM, closeTo(zone.areaSqM, 0.02));

      // Floor skirting includes column (1.6 m) + shaft (2.6 m) perimeters
      final skirtingM = TileElevationBuilder.computeFloorSkirtingPerimeterM(
        zone: zone,
        allWalls: walls,
        allOpenings: const [],
      );
      expect(skirtingM, closeTo(4 * 3.85 + 1.60 + 2.60, 0.05));

      // Wall elevation adds 4 outer faces & 4 outer corners per rectangular column/shaft
      final elev = TileElevationBuilder.buildForRoomPerimeter(
        zone: zone,
        allWalls: walls,
        allOpenings: const [],
        wallHeightMeters: 2.7,
        constructives: [column, shaft],
      );
      expect(elev.outerCornersCount, greaterThanOrEqualTo(8));
      expect(elev.segments.length, 4 + 4 + 4);
    });

    test('closes room zone when one wall is an arc bay window (bulgeFactor != 0)', () {
      final outwardWalls = [
        Wall(const Vec2(0, 0), const Vec2(400, 0), bulgeFactor: -0.25),
        Wall(const Vec2(400, 0), const Vec2(400, 300)),
        Wall(const Vec2(400, 300), const Vec2(0, 300)),
        Wall(const Vec2(0, 300), const Vec2(0, 0)),
      ];
      final docOut = ProjectDocument(walls: outwardWalls)..rebuildAutoZones();
      expect(docOut.zones.length, 1);
      // Outward bay-window bulge increases enclosed area beyond 4*3=12 m²
      expect(docOut.zones.first.grossAreaSqM, greaterThan(12.8));

      final inwardWalls = [
        Wall(const Vec2(0, 0), const Vec2(400, 0), bulgeFactor: 0.25),
        Wall(const Vec2(400, 0), const Vec2(400, 300)),
        Wall(const Vec2(400, 300), const Vec2(0, 300)),
        Wall(const Vec2(0, 300), const Vec2(0, 0)),
      ];
      final docIn = ProjectDocument(walls: inwardWalls)..rebuildAutoZones();
      expect(docIn.zones.length, 1);
      expect(docIn.zones.first.grossAreaSqM, lessThan(11.2));
    });

    test('wallNiche with subtractsFloorArea=false does not subtract floor area', () {
      final walls = [
        Wall(const Vec2(0, 0), const Vec2(400, 0)),
        Wall(const Vec2(400, 0), const Vec2(400, 400)),
        Wall(const Vec2(400, 400), const Vec2(0, 400)),
        Wall(const Vec2(0, 400), const Vec2(0, 0)),
      ];
      final niche = ConstructiveElement(
        kind: ConstructiveKind.wallNiche,
        position: const Vec2(200, 0),
        hostWallId: walls.first.id,
      );
      final doc = ProjectDocument(walls: walls, constructiveElements: [niche]);
      doc.rebuildAutoZones();
      expect(doc.zones.first.holes, isEmpty);
    });
  });
}
