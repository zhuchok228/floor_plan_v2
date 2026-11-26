import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/constructive_element.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/underlay_config.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/services/persistence/project_serializer.dart';
import 'package:floor_plan/services/persistence/schema_migrator.dart';

void main() {
  group('Schema v6 Backward Compatibility & M5 Persistence (M5-3, M5-5, M5-8)', () {
    test('round-trips ProjectDocument v6 with underlay, constructives, phase, arc bulge, and ceiling/skirting', () {
      final doc = ProjectDocument(
        renovationPhaseFilter: RenovationPhaseFilter.montage,
        underlay: UnderlayConfig(
          base64Bytes: 'AQIDBA==',
          sourceLabel: 'BTI Scan',
          opacity: 0.65,
          rotationDeg: 1.5,
          scaleCmPerPx: 0.42,
          offsetWorld: const Vec2(120, 80),
          locked: true,
          highContrastBw: true,
        ),
        walls: [
          Wall(
            const Vec2(0, 0),
            const Vec2(400, 0),
            status: RenovationStatus.newBuild,
            bulgeFactor: 0.3,
          ),
        ],
        zones: [
          RoomZone(
            name: 'Гостиная',
            polygon: const [
              Vec2(0, 0),
              Vec2(400, 0),
              Vec2(400, 300),
              Vec2(0, 300),
            ],
            colorArgb: 0xFFD9B99B,
            ceilingType: CeilingFinishType.stretch,
            curtainNicheLengthM: 3.6,
            ceilingSpotsCutouts: 6,
            skirtingHeightCm: 10.0,
          ),
        ],
        constructiveElements: [
          ConstructiveElement(
            kind: ConstructiveKind.shaft,
            position: const Vec2(100, 100),
            widthCm: 80,
            depthCm: 50,
          ),
        ],
      );

      final encoded = ProjectSerializer.encode(doc);
      final decoded = ProjectSerializer.decodeDocument(encoded);

      expect(decoded.schemaVersion, ProjectDocument.currentSchemaVersion);
      expect(decoded.renovationPhaseFilter, RenovationPhaseFilter.montage);
      expect(decoded.underlay, isNotNull);
      expect(decoded.underlay!.base64Bytes, 'AQIDBA==');
      expect(decoded.underlay!.scaleCmPerPx, closeTo(0.42, 1e-4));
      expect(decoded.underlay!.highContrastBw, isTrue);
      expect(decoded.underlay!.locked, isTrue);

      expect(decoded.walls.first.status, RenovationStatus.newBuild);
      expect(decoded.walls.first.bulgeFactor, closeTo(0.3, 1e-4));

      expect(decoded.zones.first.ceilingType, CeilingFinishType.stretch);
      expect(decoded.zones.first.curtainNicheLengthM, closeTo(3.6, 1e-4));
      expect(decoded.zones.first.ceilingSpotsCutouts, 6);
      expect(decoded.zones.first.skirtingHeightCm, closeTo(10.0, 1e-4));

      expect(decoded.constructiveElements.length, 1);
      expect(decoded.constructiveElements.first.kind, ConstructiveKind.shaft);
    });

    test('decodes legacy v6 JSON without M5 optional fields safely', () {
      final legacyV6 = {
        'schemaVersion': 6,
        'wallHeight': 2.7,
        'walls': [
          {'id': 'w1', 'sx': 0, 'sy': 0, 'ex': 300, 'ey': 0, 'th': 15},
        ],
        'zones': [],
        'openings': [],
        'objects': [],
        'dimensions': [],
        'electrical': [],
      };
      final mig = SchemaMigrator.migrateToV6(legacyV6);
      expect(mig.v6Json['walls'][0]['status'], 'existing');
      expect(mig.v6Json['walls'][0]['bulge'], 0.0);
    });
  });
}
