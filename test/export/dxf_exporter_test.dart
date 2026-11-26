import 'dart:convert';
import 'dart:math' as math;

import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/dimension_line.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/services/export/dxf_exporter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DxfExporter (Pure-Dart ASCII AC1015 in mm, -y up)', () {
    test(
      'contains AC1015 HEADER, \$INSUNITS=4, all 7 layers, ENTITIES, and EOF',
      () {
        final doc = ProjectDocument();
        final w1 = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20);
        final w2 = Wall(const Vec2(400, 0), const Vec2(400, 300), thicknessCm: 20);
        doc.walls.addAll([w1, w2]);

        doc.openings.addAll([
          WallOpening(
            hostWallId: w1.id,
            tAlongWall: 0.5,
            type: OpeningType.door,
            subtypeName: 'Дверь 90',
            position: const Vec2(200, 0),
            rotation: 0.0,
            widthMeters: 0.9,
            flipHorizontal: false,
            flipVertical: false,
          ),
          WallOpening(
            hostWallId: w2.id,
            tAlongWall: 0.5,
            type: OpeningType.window,
            subtypeName: 'Окно 120',
            position: const Vec2(400, 150),
            rotation: math.pi / 2,
            widthMeters: 1.2,
          ),
        ]);

        doc.objects.add(
          InteriorObject(
            category: 'Мебель',
            name: 'Стол\nОбеденный\r\nДуб',
            position: const Vec2(150, 150),
            widthMeters: 1.4,
            depthMeters: 0.8,
          ),
        );

        doc.electricalItems.add(
          ElectricalItem(
            hostWallId: w1.id,
            tAlongWall: 0.25,
            name: 'Розетка',
            type: ElectricalType.socket,
            subType: 'Одинарная',
            position: const Vec2(100, 18),
            groupLabel: 'Г1\nСвет',
          ),
        );

        doc.customDimensions.add(
          CustomDimensionLine(const Vec2(0, -30), const Vec2(400, -30)),
        );

        doc.zones.add(
          RoomZone(
            name: 'Комната\n1',
            polygon: const [
              Vec2(10, 10),
              Vec2(390, 10),
              Vec2(390, 290),
              Vec2(10, 290),
            ],
            colorArgb: 0xFF38BDF8,
          ),
        );

        final dxf = DxfExporter.export(doc);
        final lines = const LineSplitter().convert(dxf);

        expect(dxf, contains('AC1015'));
        expect(dxf, contains('\$INSUNITS'));
        expect(lines.contains('4'), isTrue);

        for (final layer in DxfExporter.layers) {
          expect(lines, contains(layer.name));
        }
        expect(
          DxfExporter.layers.map((l) => l.name),
          containsAll([
            'A-WALL',
            'A-DOOR',
            'A-WIND',
            'A-FURN',
            'E-ELEC',
            'A-DIMS',
            'A-AREA',
          ]),
        );

        expect(lines, contains('LINE'));
        expect(lines, contains('LWPOLYLINE'));
        expect(lines, contains('ARC'));
        expect(lines, contains('CIRCLE'));
        expect(lines, contains('TEXT'));
        expect(lines.last, equals('EOF'));

        // Coordinate conversion check: (400 cm, 300 cm) -> (4000.0 mm, -3000.0 mm)
        expect(dxf, contains('4000.000'));
        expect(dxf, contains('-3000.000'));

        // Sanitized single-line TEXT values (no embedded multiline group breakage)
        expect(dxf, contains('Стол Обеденный Дуб'));
        expect(dxf, contains('Г1 Свет'));
        expect(dxf, contains('Комната 1'));

        // ARC group codes (50 = start angle, 51 = end angle)
        final arcIdx = lines.indexOf('ARC');
        expect(arcIdx, greaterThan(-1));
        final arcSlice = lines.sublist(arcIdx, math.min(arcIdx + 24, lines.length));
        expect(arcSlice, contains('50'));
        expect(arcSlice, contains('51'));

        final bytes = DxfExporter.exportBytes(doc);
        expect(utf8.decode(bytes), equals(dxf));
      },
    );

    test(
      'includeGrid emits A-DIMS grid lines at gridStepCm (converted to mm) rather than 10x step',
      () {
        final doc = ProjectDocument();
        doc.snapSettings.gridStepCm = 20.0;
        doc.walls.addAll([
          Wall(const Vec2(0, 0), const Vec2(100, 0), thicknessCm: 15),
          Wall(const Vec2(100, 0), const Vec2(100, 100), thicknessCm: 15),
        ]);

        final dxf = DxfExporter.export(doc, includeGrid: true);
        final lines = const LineSplitter().convert(dxf);

        // Extract X coordinates (group code 10) of vertical grid LINEs on layer A-DIMS
        final gridXsMm = <double>{};
        for (int i = 0; i + 7 < lines.length; i += 2) {
          if (lines[i] == '0' &&
              lines[i + 1] == 'LINE' &&
              lines[i + 2] == '8' &&
              lines[i + 3] == 'A-DIMS') {
            double? x1, y1, x2, y2;
            int j = i + 4;
            while (j + 1 < lines.length && lines[j] != '0') {
              final code = lines[j];
              final val = double.tryParse(lines[j + 1]);
              if (code == '10') x1 = val;
              if (code == '20') y1 = val;
              if (code == '11') x2 = val;
              if (code == '21') y2 = val;
              j += 2;
            }
            if (x1 != null &&
                x2 != null &&
                y1 != null &&
                y2 != null &&
                (x1 - x2).abs() < 1e-3 &&
                (y1 - y2).abs() > 1e-3) {
              gridXsMm.add(x1);
            }
          }
        }

        // 0..100 cm at 20 cm step -> 0, 200, 400, 600, 800, 1000 mm
        expect(
          gridXsMm,
          containsAll([0.0, 200.0, 400.0, 600.0, 800.0, 1000.0]),
        );
      },
    );

    test(
      'filters demolished openings and openings hosted on demolished walls in afterFinal phase',
      () {
        final doc = ProjectDocument(
          renovationPhaseFilter: RenovationPhaseFilter.afterFinal,
        );
        final wKeep = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20);
        final wDemo = Wall(
          const Vec2(200, 0),
          const Vec2(200, 300),
          thicknessCm: 15,
          status: RenovationStatus.demolish,
        );
        doc.walls.addAll([wKeep, wDemo]);
        doc.openings.addAll([
          WallOpening(
            hostWallId: wKeep.id,
            tAlongWall: 0.5,
            type: OpeningType.door,
            subtypeName: 'Дверь снос',
            position: const Vec2(200, 0),
            widthMeters: 0.9,
            status: RenovationStatus.demolish,
          ),
          WallOpening(
            hostWallId: wDemo.id,
            tAlongWall: 0.5,
            type: OpeningType.door,
            subtypeName: 'Дверь на сносимой стене',
            position: const Vec2(200, 150),
            widthMeters: 0.8,
            status: RenovationStatus.existing,
          ),
          WallOpening(
            hostWallId: wKeep.id,
            tAlongWall: 0.25,
            type: OpeningType.window,
            subtypeName: 'Сущ. окно',
            position: const Vec2(100, 0),
            widthMeters: 1.2,
            status: RenovationStatus.existing,
          ),
        ]);

        final dxf = DxfExporter.export(doc);
        final lines = const LineSplitter().convert(dxf);
        final entitiesIdx = lines.indexOf('ENTITIES');
        final entitiesPart = lines.sublist(entitiesIdx);

        expect(entitiesPart, isNot(contains('A-DOOR')));
        expect(entitiesPart, contains('A-WIND'));
      },
    );
  });
}
