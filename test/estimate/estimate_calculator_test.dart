import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/features/estimate/estimate_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EstimateCalculator (BUG-25)', () {
    test('4.00x3.00 m closed room box computes 12.00 m^2 net floor area & 1-sided exterior walls', () {
      // Interior box (0,0)-(400,300) with 15cm walls => centerline (-7.5,-7.5)..(407.5,307.5)
      final doc = ProjectDocument(wallHeightMeters: 2.70);
      doc.walls.addAll([
        Wall(const Vec2(-7.5, -7.5), const Vec2(407.5, -7.5), thicknessCm: 15),
        Wall(const Vec2(407.5, -7.5), const Vec2(407.5, 307.5), thicknessCm: 15),
        Wall(const Vec2(407.5, 307.5), const Vec2(-7.5, 307.5), thicknessCm: 15),
        Wall(const Vec2(-7.5, 307.5), const Vec2(-7.5, -7.5), thicknessCm: 15),
      ]);
      doc.rebuildAutoZones();

      final report = EstimateCalculator.calculate(doc);
      expect(report.netFloorAreaSqM, closeTo(12.0, 0.01));
      expect(report.grossSkirtingM, closeTo(14.0, 0.01));
      expect(report.exteriorWallsCount, 4);
      expect(report.interiorWallsCount, 0);
      // 4 walls * 4.15+3.15+4.15+3.15 = 14.60 m centerline * 2.70 m * 1 side = 39.42 m^2
      expect(report.grossWallFinishAreaSqM, closeTo(14.60 * 2.70, 0.05));
      expect(report.netWallFinishAreaSqM, closeTo(report.grossWallFinishAreaSqM, 0.01));
    });

    test('interior partition wall between two rooms counts 2 finishable sides', () {
      final doc = ProjectDocument(wallHeightMeters: 3.0);
      // Two side-by-side 4x3m rooms sharing a central vertical partition at x=400
      doc.walls.addAll([
        Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20),
        Wall(const Vec2(400, 0), const Vec2(800, 0), thicknessCm: 20),
        Wall(const Vec2(800, 0), const Vec2(800, 300), thicknessCm: 20),
        Wall(const Vec2(800, 300), const Vec2(400, 300), thicknessCm: 20),
        Wall(const Vec2(400, 300), const Vec2(0, 300), thicknessCm: 20),
        Wall(const Vec2(0, 300), const Vec2(0, 0), thicknessCm: 20),
        // Central partition separating Room 1 (x=0..400) and Room 2 (x=400..800)
        Wall(const Vec2(400, 0), const Vec2(400, 300), thicknessCm: 15),
      ]);
      doc.rebuildAutoZones();
      expect(doc.zones.length, 2);

      final report = EstimateCalculator.calculate(doc);
      expect(report.interiorWallsCount, 1);
      expect(report.exteriorWallsCount, 6);
    });

    test('deducts door & window openings and merges overlapping openings on the same wall', () {
      final doc = ProjectDocument(wallHeightMeters: 2.70);
      final wall = Wall(const Vec2(0, 0), const Vec2(500, 0), thicknessCm: 20);
      doc.walls.add(wall);

      // Door 1.0 x 2.0 = 2.0 m^2 centered at x=150 (range [100, 200])
      doc.openings.add(
        WallOpening(
          type: OpeningType.door,
          subtypeName: 'Door',
          position: const Vec2(150, 0),
          widthMeters: 1.0,
          heightMeters: 2.0,
          hostWallId: wall.id,
          tAlongWall: 0.3,
        ),
      );
      // Second overlapping door centered at x=200 (range [150, 250]) with same height 2.0
      // Merged interval [100, 250] => 1.50 m * 2.00 m = 3.00 m^2 (NOT 4.00 m^2!)
      doc.openings.add(
        WallOpening(
          type: OpeningType.door,
          subtypeName: 'Door2',
          position: const Vec2(200, 0),
          widthMeters: 1.0,
          heightMeters: 2.0,
          hostWallId: wall.id,
          tAlongWall: 0.4,
        ),
      );

      final report = EstimateCalculator.calculate(doc);
      // Standalone wall has 1 finishable side fallback
      expect(report.grossWallFinishAreaSqM, closeTo(5.0 * 2.70, 0.01));
      expect(report.totalOpeningsDeductedSqM, closeTo(3.0, 0.01));
      expect(report.netWallFinishAreaSqM, closeTo(13.5 - 3.0, 0.01));
    });

    test('subtracts internal column hole from net floor area in EstimateReport', () {
      final doc = ProjectDocument();
      doc.walls.addAll([
        Wall(const Vec2(0, 0), const Vec2(600, 0), thicknessCm: 20),
        Wall(const Vec2(600, 0), const Vec2(600, 400), thicknessCm: 20),
        Wall(const Vec2(600, 400), const Vec2(0, 400), thicknessCm: 20),
        Wall(const Vec2(0, 400), const Vec2(0, 0), thicknessCm: 20),
        // Central 30x30 cm structural column with 10cm walls -> outer footprint 40x40 = 0.16 m^2
        Wall(const Vec2(285, 185), const Vec2(315, 185), thicknessCm: 10),
        Wall(const Vec2(315, 185), const Vec2(315, 215), thicknessCm: 10),
        Wall(const Vec2(315, 215), const Vec2(285, 215), thicknessCm: 10),
        Wall(const Vec2(285, 215), const Vec2(285, 185), thicknessCm: 10),
      ]);
      doc.rebuildAutoZones();
      expect(doc.zones.length, 1);
      expect(doc.zones.single.holes.length, 1);

      final report = EstimateCalculator.calculate(doc);
      // Outer room net interior: 5.8 * 3.8 = 22.04 m^2 minus column footprint 0.16 m^2 = 21.88 m^2
      expect(report.netFloorAreaSqM, closeTo(21.88, 0.05));
    });

    test('aggregates WallLayer material areas and volumes + electrical/object counts', () {
      final doc = ProjectDocument(wallHeightMeters: 3.0);
      final layersA = Wall.createStandardLayers();
      layersA[0].enabled = true; // plaster 15 mm = 0.015 m
      final w = Wall(
        const Vec2(0, 0),
        const Vec2(400, 0),
        thicknessCm: 20,
        layersSideA: layersA,
      );
      doc.walls.add(w);
      doc.objects.add(InteriorObject(category: 'decor', name: 'Vase', position: const Vec2(50, 50), widthMeters: 0.4, depthMeters: 0.4));
      doc.electricalItems.addAll([
        ElectricalItem(type: ElectricalType.socket, subType: 's1', name: 'S1', position: const Vec2(20, 18.5)),
        ElectricalItem(type: ElectricalType.switchItem, subType: 'sw1', name: 'SW', position: const Vec2(60, 18.5)),
        ElectricalItem(type: ElectricalType.light, subType: 'spot', name: 'L1', position: const Vec2(200, 150)),
      ]);

      final report = EstimateCalculator.calculate(doc);
      expect(report.objectsCount, 1);
      expect(report.socketsCount, 1);
      expect(report.switchesCount, 1);
      expect(report.lightsCount, 1);
      expect(report.wallLayerEstimates.length, 1);
      final plaster = report.wallLayerEstimates.single;
      expect(plaster.totalAreaSqM, closeTo(12.0, 0.01));
      expect(plaster.totalVolumeCuM, closeTo(12.0 * 0.015, 0.001));
    });

    test('M3 clear internal wall length deducts corner intersections accurately', () {
      final doc = ProjectDocument(wallHeightMeters: 2.70);
      // 4.00 m x 3.00 m box with 20 cm walls -> clear lengths: 3.80 m & 2.80 m
      doc.walls.addAll([
        Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20),
        Wall(const Vec2(400, 0), const Vec2(400, 300), thicknessCm: 20),
        Wall(const Vec2(400, 300), const Vec2(0, 300), thicknessCm: 20),
        Wall(const Vec2(0, 300), const Vec2(0, 0), thicknessCm: 20),
      ]);
      doc.rebuildAutoZones();

      final axial = EstimateCalculator.calculate(doc);
      // Clear perimeter = (3.80 + 2.80) * 2 = 13.20 m
      expect(axial.totalWallClearLengthM, closeTo(13.20, 0.02));
      expect(axial.clearGrossWallFinishAreaSqM, closeTo(13.20 * 2.70, 0.05));
      expect(axial.clearNetWallFinishAreaSqM, closeTo(13.20 * 2.70, 0.05));
      // Default mode preserves axial gross/net values
      expect(axial.grossWallFinishAreaSqM, closeTo(14.0 * 2.70, 0.05));

      final clear = EstimateCalculator.calculate(doc, useClearInternalLength: true);
      expect(clear.grossWallFinishAreaSqM, closeTo(13.20 * 2.70, 0.05));
      expect(clear.netWallFinishAreaSqM, closeTo(13.20 * 2.70, 0.05));
    });

    test('demolition estimate uses arcLengthInMeters for demolished arc walls', () {
      final doc = ProjectDocument(wallHeightMeters: 2.70);
      doc.walls.add(
        Wall(
          const Vec2(0, 0),
          const Vec2(200, 0),
          thicknessCm: 15,
          bulgeFactor: 1.0,
          status: RenovationStatus.demolish,
        ),
      );
      final report = EstimateCalculator.calculate(doc);
      expect(report.demolition.hasDemolition, isTrue);
      // Semicircle arc length = pi * 1.0 m ~ 3.14 m (not chord 2.0 m)
      expect(report.demolition.lengthM, greaterThan(3.0));
      expect(report.demolition.volumeCuM, closeTo(3.1416 * 2.70 * 0.15, 0.03));
    });
  });
}
