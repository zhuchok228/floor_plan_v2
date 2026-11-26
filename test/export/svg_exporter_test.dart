import 'dart:convert';

import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/dimension_line.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/services/export/svg_exporter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SvgExporter (Pure-Dart clean SVG & HTML escaping)', () {
    test('escapeProjectHtmlText escapes XSS tags and quotes', () {
      const payload = '<script>alert("xss")</script> & \'test\'';
      final escaped = escapeProjectHtmlText(payload);
      expect(escaped, isNot(contains('<script>')));
      expect(escaped, contains('&lt;script&gt;'));
      expect(escaped, contains('&amp;'));
      expect(escaped, contains('&quot;'));
    });

    test(
      'exportPlan renders walls, zones with holes, door swing arcs, electrical, dimensions, and escapes user labels',
      () {
        final doc = ProjectDocument();
        final w1 = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20);
        final w2 = Wall(const Vec2(400, 0), const Vec2(400, 300), thicknessCm: 20);
        final w3 = Wall(const Vec2(400, 300), const Vec2(0, 300), thicknessCm: 20);
        final w4 = Wall(const Vec2(0, 300), const Vec2(0, 0), thicknessCm: 20);
        doc.walls.addAll([w1, w2, w3, w4]);

        doc.openings.addAll([
          WallOpening(
            hostWallId: w1.id,
            tAlongWall: 0.5,
            type: OpeningType.door,
            subtypeName: 'Дверь <xss>',
            position: const Vec2(200, 0),
            widthMeters: 0.9,
          ),
          WallOpening(
            hostWallId: w3.id,
            tAlongWall: 0.5,
            type: OpeningType.window,
            subtypeName: 'Окно',
            position: const Vec2(200, 300),
            widthMeters: 1.2,
          ),
        ]);

        doc.objects.add(
          InteriorObject(
            category: 'Мебель',
            name: '<script>alert(1)</script>',
            position: const Vec2(120, 120),
            widthMeters: 1.2,
            depthMeters: 0.8,
          ),
        );

        doc.electricalItems.add(
          ElectricalItem(
            hostWallId: w1.id,
            tAlongWall: 0.25,
            name: 'Розетка',
            type: ElectricalType.socket,
            subType: 'Двойная',
            position: const Vec2(100, 18),
            groupLabel: '<b>Гр.1</b>',
          ),
        );

        doc.customDimensions.add(
          CustomDimensionLine(const Vec2(0, -40), const Vec2(400, -40)),
        );

        doc.zones.add(
          RoomZone(
            name: 'Кухня <img src=x>',
            polygon: const [
              Vec2(10, 10),
              Vec2(390, 10),
              Vec2(390, 290),
              Vec2(10, 290),
            ],
            holes: const [
              [
                Vec2(180, 100),
                Vec2(220, 100),
                Vec2(220, 140),
                Vec2(180, 140),
              ],
            ],
            colorArgb: 0xFF38BDF8,
          ),
        );

        final svg = SvgExporter.exportPlan(doc);

        expect(svg, startsWith('<svg xmlns="http://www.w3.org/2000/svg"'));
        expect(svg.trimRight(), endsWith('</svg>'));
        expect(svg, contains('id="grid"'));
        expect(svg, contains('id="zones"'));
        expect(svg, contains('fill-rule="evenodd"'));
        expect(svg, contains('id="walls"'));
        expect(svg, contains('id="openings"'));
        expect(svg, contains('id="furniture"'));
        expect(svg, contains('id="electrical"'));
        expect(svg, contains('id="dimensions"'));

        // Door swing arc path uses SVG elliptical arc 'A '
        expect(svg, contains(' A '));

        // XSS payload must be completely escaped
        expect(svg, isNot(contains('<script>')));
        expect(svg, isNot(contains('<img src=x>')));
        expect(svg, isNot(contains('<b>Гр.1</b>')));
        expect(svg, contains('&lt;script&gt;alert(1)&lt;&#47;script&gt;'));
        expect(svg, contains('Кухня &lt;img src=x&gt;'));
        expect(svg, contains('&lt;b&gt;Гр.1&lt;&#47;b&gt;'));

        final bytes = SvgExporter.exportPlanBytes(doc);
        expect(utf8.decode(bytes), equals(svg));
      },
    );

    test(
      'exportPlan under RenovationPhaseFilter.afterFinal/montage avoids RangeError and omits demolished openings and openings on demolished walls',
      () {
        final doc = ProjectDocument(
          renovationPhaseFilter: RenovationPhaseFilter.afterFinal,
        );
        final w1 = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20);
        final w2 = Wall(const Vec2(400, 0), const Vec2(400, 300), thicknessCm: 20);
        final w3 = Wall(const Vec2(400, 300), const Vec2(0, 300), thicknessCm: 20);
        final w4 = Wall(const Vec2(0, 300), const Vec2(0, 0), thicknessCm: 20);
        final wDemo = Wall(
          const Vec2(200, 0),
          const Vec2(200, 300),
          thicknessCm: 15,
          status: RenovationStatus.demolish,
        );
        doc.walls.addAll([w1, w2, w3, w4, wDemo]);
        doc.openings.addAll([
          WallOpening(
            hostWallId: w1.id,
            tAlongWall: 0.5,
            type: OpeningType.door,
            subtypeName: 'Демонт. дверь',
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
        ]);

        final svgAfter = SvgExporter.exportPlan(doc);
        expect(svgAfter, contains('<g id="openings">\n</g>'));

        doc.renovationPhaseFilter = RenovationPhaseFilter.montage;
        final svgMontage = SvgExporter.exportPlan(doc);
        expect(svgMontage, contains('<g id="openings">\n</g>'));
      },
    );
  });
}
