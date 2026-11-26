import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/engineering_item.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/services/export/html_viewer_exporter.dart';

void main() {
  group('Creator #13 — Standalone HTML5 2D/3D Viewer Exporter', () {
    test('Generates valid offline interactive HTML with 2D/3D canvas, rooms, day/night, pin comments & XSS escaping', () {
      final doc = ProjectDocument(northAngleDeg: 30, sunTimeHours: 14.5);
      doc.walls.addAll([
        Wall(const Vec2(0, 0), const Vec2(400, 0)),
        Wall(const Vec2(400, 0), const Vec2(400, 300)),
        Wall(const Vec2(400, 300), const Vec2(0, 300)),
        Wall(const Vec2(0, 300), const Vec2(0, 0)),
      ]);
      doc.zones.add(
        RoomZone(
          name: 'Гостиная <script>alert("xss")</script>',
          colorArgb: 0xFF3B82F6,
          polygon: const [
            Vec2(0, 0),
            Vec2(400, 0),
            Vec2(400, 300),
            Vec2(0, 300),
          ],
        ),
      );
      doc.electricalItems.add(
        ElectricalItem(
          name: 'Светильник',
          type: ElectricalType.light,
          subType: 'chandelier',
          position: const Vec2(200, 150),
        ),
      );
      doc.engineeringItems.add(
        EngineeringItem(
          system: EngineeringSystem.hvac,
          kind: EngineeringKind.radiator,
          name: 'Радиатор 1000 Вт',
          position: const Vec2(200, 20),
          powerWatts: 1000,
        ),
      );

      final html = HtmlViewerExporter.exportHtml(
        doc,
        projectName: 'Кейс <img src=x onerror=alert(1)>',
      );
      final bytes = HtmlViewerExporter.exportHtmlBytes(doc);

      expect(bytes, isNotEmpty);
      expect(html, startsWith('<!DOCTYPE html>'));
      expect(html, contains('<canvas id="cadCanvas"'));
      expect(html, contains('roomBar'));
      expect(html, contains('btnLight'));
      expect(html, contains('btnPin'));
      expect(html, contains('exportComments()'));
      expect(html, contains('&lt;img src=x onerror=alert(1)&gt;'));
      expect(html.contains('<img src=x'), isFalse);
      expect(html.contains('<script>alert("xss")</script>'), isFalse);
      expect(html.contains('https://'), isFalse);
      expect(html.contains('http://'), isFalse);
    });
  });
}
