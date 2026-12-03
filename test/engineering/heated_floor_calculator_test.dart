import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:floor_plan/domain/models/engineering_item.dart';
import 'package:floor_plan/engine/cad_2d/engineering_painter.dart';
import 'package:floor_plan/features/engineering/engineering_calculator.dart';

void main() {
  group('HeatedFloor EngineeringCalculator (inner.su)', () {
    test('matches inner.su worked example (20 m², 10% furn, 0.8x5m edge, 150mm, 5m manifold)', () {
      final zone = HeatedFloorZone(
        zoneId: 'z1',
        name: 'Гостиная',
        polygon: const [],
        netAreaSqM: 20.0,
        furniturePercent: 10.0,
        pipeSpacingMm: 150.0,
        edgeZoneWidthM: 0.8,
        edgeWallLengthM: 5.0,
        layoutScheme: 'snail',
        feedLengthM: 5.0,
        pipeDiameterMm: 16,
        maxLoopLengthM: 80.0,
      );

      final res = EngineeringCalculator.calculateHeatedFloor(zone);
      expect(res.activeAreaSqM, closeTo(18.0, 0.01));
      expect(res.edgeAreaSqM, closeTo(4.0, 0.01));
      expect(res.mainAreaSqM, closeTo(14.0, 0.01));
      expect(res.totalPipeM, closeTo(156.7, 0.2));
      expect(res.waterVolumeL, closeTo(17.7, 0.2));
      expect(res.loops, 2);
      expect(res.loopLengthM, closeTo(78.33, 0.2));
    });

    test('EN 1264-2 flux limit (29°C / 20°C => 100 W/m²) and warnings', () {
      final overheated = HeatedFloorZone(
        zoneId: 'z2',
        name: 'Угловая',
        polygon: const [],
        netAreaSqM: 10.0,
        heatLossWatts: 1500.0, // 150 W/m² > 100 limit
        airTempC: 20.0,
        maxSurfaceTempC: 29.0,
        floorCoverR: 0.15,
        screedThicknessMm: 45.0,
        maxLoopLengthM: 140.0,
      );

      final res = EngineeringCalculator.calculateHeatedFloor(overheated);
      expect(res.maxFluxWPerSqM, closeTo(100.0, 0.5));
      expect(res.specificFluxWPerSqM, closeTo(150.0, 0.5));
      expect(res.supplyTempC, greaterThan(50.0));
      expect(res.overallLevel, HeatedFloorAlertLevel.danger);
      expect(res.warnings.any((w) => w.title.contains('поток')), isTrue);
      expect(res.warnings.any((w) => w.title.contains('50 °C')), isTrue);
    });

    test('hydraulics pressure drop warns above 25 kPa for long high-load loop', () {
      final highDp = HeatedFloorZone(
        zoneId: 'z3',
        name: 'Зал',
        polygon: const [],
        netAreaSqM: 25.0,
        pipeSpacingMm: 100.0,
        pipeDiameterMm: 16,
        maxLoopLengthM: 150.0,
        heatLossWatts: 2500.0,
        deltaTK: 5.0,
      );
      final res = EngineeringCalculator.calculateHeatedFloor(highDp);
      expect(res.pressureDropKpa, greaterThan(25.0));
      expect(
        res.warnings.any((w) => w.title.contains('Потери давления')),
        isTrue,
      );
    });

    test('coil cutting plan packs whole loops without joints and warns on shortage', () {
      // 3 loops * ~73.3m with 100m coils => needs 3 coils (1 loop per 100m coil)
      final hf = HeatedFloorZone(
        zoneId: 'z4',
        name: 'Большая комната',
        polygon: const [],
        netAreaSqM: 30.0,
        pipeSpacingMm: 150.0,
        feedLengthM: 0.0,
        maxLoopLengthM: 80.0,
        coilCount: 2,
        coilLengthM: 100.0,
      );
      final resShort = EngineeringCalculator.calculateHeatedFloor(hf);
      expect(resShort.loops, 3);
      expect(resShort.loopLengthM, closeTo(73.33, 0.2));
      expect(resShort.coilPlan.requiredCoilCount, 3);
      expect(resShort.coilPlan.isEnough, isFalse);
      expect(resShort.coilPlan.missingCoils, 1);

      // With 240m coil: all 3 loops (220m total) fit in 1 coil
      final hf240 = hf.clone()
        ..coilCount = 1
        ..coilLengthM = 240.0;
      final res240 = EngineeringCalculator.calculateHeatedFloor(hf240);
      expect(res240.coilPlan.requiredCoilCount, 1);
      expect(res240.coilPlan.isEnough, isTrue);
      expect(res240.coilPlan.allocations.first.loopNumbers, [1, 2, 3]);
    });
  });

  group('EngineeringPainter Snail & Multi-loop subdivision', () {
    test('subdivideBoundsIntoLoops covers 100% area with 6 non-overlapping cells', () {
      const bounds = Rect.fromLTWH(0, 0, 562, 1075);
      final cells = EngineeringPainter.subdivideBoundsIntoLoops(bounds, 6);
      expect(cells.length, 6);

      double sumArea = 0.0;
      for (int i = 0; i < cells.length; i++) {
        expect(cells[i].width, greaterThan(0));
        expect(cells[i].height, greaterThan(0));
        sumArea += cells[i].width * cells[i].height;
        for (int j = i + 1; j < cells.length; j++) {
          final inter = cells[i].intersect(cells[j]);
          expect(inter.width <= 1e-6 || inter.height <= 1e-6, isTrue);
        }
      }
      expect(sumArea, closeTo(bounds.width * bounds.height, 1e-3));
    });

    test('buildSnailSpiralPolylines produces axis-aligned segments with zero diagonal jumps', () {
      const cell = Rect.fromLTWH(0, 0, 300, 300);
      final snail = EngineeringPainter.buildSnailSpiralPolylines(cell, 15.0);
      expect(snail.supply.length, greaterThan(6));
      expect(snail.returnPts.length, greaterThan(6));

      void assertAxisAligned(List<Offset> pts) {
        for (int i = 1; i < pts.length; i++) {
          final dx = (pts[i].dx - pts[i - 1].dx).abs();
          final dy = (pts[i].dy - pts[i - 1].dy).abs();
          expect(
            dx < 1e-6 || dy < 1e-6,
            isTrue,
            reason: 'Diagonal segment from ${pts[i - 1]} to ${pts[i]}',
          );
        }
      }

      assertAxisAligned(snail.supply);
      assertAxisAligned(snail.returnPts);

      // Return pipe exits beside supply start (stepCm offset apart)
      expect(
        (snail.returnPts.last - snail.supply.first).distance,
        closeTo(15.0, 1e-4),
      );
    });
  });
}
