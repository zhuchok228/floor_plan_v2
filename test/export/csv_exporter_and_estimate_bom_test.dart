import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_layer.dart';
import 'package:floor_plan/features/estimate/estimate_calculator.dart';
import 'package:floor_plan/services/export/csv_exporter.dart';

void main() {
  group('EstimateCalculator BOM, Budgets, Demolition & CsvExporter (M5-7, M5-8)', () {
    test('calculates Wall Pirog BOM, ceiling/skirting, demolition m³/bags, and 3 budget tiers', () {
      final layersPlasterPaint = [
        WallLayer(
          id: 'plaster',
          name: 'Штукатурка',
          thicknessMm: 15,
          enabled: true,
          colorArgb: 0xFFCBD5E1,
          materialCode: 'plaster',
        ),
        WallLayer(
          id: 'putty',
          name: 'Шпатлёвка и краска',
          thicknessMm: 2,
          enabled: true,
          colorArgb: 0xFFF8FAFC,
          materialCode: 'paint',
        ),
        WallLayer(
          id: 'drywall',
          name: 'ГКЛ',
          thicknessMm: 12.5,
          enabled: true,
          colorArgb: 0xFFE2E8F0,
          materialCode: 'drywall',
        ),
      ];

      final walls = [
        Wall(const Vec2(0, 0), const Vec2(400, 0),
            layersSideA: layersPlasterPaint, textureSideA: 'oboi_1'),
        Wall(const Vec2(400, 0), const Vec2(400, 300),
            layersSideA: layersPlasterPaint),
        Wall(const Vec2(400, 300), const Vec2(0, 300),
            layersSideA: layersPlasterPaint),
        Wall(const Vec2(0, 300), const Vec2(0, 0),
            layersSideA: layersPlasterPaint),
        // Demolition wall: 2.0m * 2.7m * 0.15m = 0.81 m³
        Wall(const Vec2(100, 100), const Vec2(300, 100),
            thicknessCm: 15, status: RenovationStatus.demolish),
      ];

      final doc = ProjectDocument(
        wallHeightMeters: 2.70,
        walls: walls,
      );
      doc.rebuildAutoZones();

      final report = EstimateCalculator.calculate(doc);

      // Demolition
      expect(report.demolition.hasDemolition, isTrue);
      expect(report.demolition.wallsCount, 1);
      expect(report.demolition.volumeCuM, closeTo(0.81, 0.02));
      expect(report.demolition.debrisBags30Kg, greaterThan(30));

      // Wall Pirog BOM items
      expect(
        report.bomLines.any((b) => b.name.contains('Штукатурка') && b.unit == 'меш.'),
        isTrue,
      );
      expect(
        report.bomLines.any((b) => b.name.contains('Грунтовка') && b.unit == 'л'),
        isTrue,
      );
      expect(
        report.bomLines.any((b) => b.name.contains('ГКЛ') && b.unit == 'лист.'),
        isTrue,
      );
      expect(
        report.bomLines.any((b) => b.name.contains('Обои') && b.unit == 'рул.'),
        isTrue,
      );

      // Ceiling & Skirting
      expect(report.ceilingSkirting.ceilingAreaSqM, greaterThan(10.0));
      expect(report.ceilingSkirting.skirtingBars240cm, greaterThan(0));

      // 3 Budget Scenarios strictly ordered: economy < optimal < premium
      final econ = report.budgetScenarios[BudgetTier.economy]!;
      final opt = report.budgetScenarios[BudgetTier.optimal]!;
      final prem = report.budgetScenarios[BudgetTier.premium]!;
      expect(econ.grandTotalRub, greaterThan(0));
      expect(econ.grandTotalRub, lessThan(opt.grandTotalRub));
      expect(opt.grandTotalRub, lessThan(prem.grandTotalRub));
    });

    test('CsvExporter emits UTF-8 BOM, semicolon delimiter, and neutralizes formula injection', () {
      final doc = ProjectDocument(
        zones: [
          RoomZone(
            name: '=CMD()";danger',
            polygon: const [
              Vec2(0, 0),
              Vec2(300, 0),
              Vec2(300, 300),
              Vec2(0, 300),
            ],
            colorArgb: 0xFFD9B99B,
          ),
        ],
      );
      final report = EstimateCalculator.calculate(doc);
      final bytes = CsvExporter.exportBomBytes(doc, report);

      // UTF-8 BOM check
      expect(bytes.take(3).toList(), [0xEF, 0xBB, 0xBF]);
      final text = utf8.decode(bytes.sublist(3));
      expect(text, contains(';'));
      expect(text, contains('Эконом'));
      expect(text, contains('Оптима'));
      expect(text, contains('Премиум'));

      // Formula injection sanitization
      expect(CsvExporter.escapeCell('=SUM(A1)'), "'=SUM(A1)");
      expect(CsvExporter.escapeCell('+1+1'), "'+1+1");
      expect(CsvExporter.escapeCell('-100'), "'-100");
      expect(CsvExporter.escapeCell('@cmd'), "'@cmd");
    });
  });
}
