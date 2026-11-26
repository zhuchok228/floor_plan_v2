import 'dart:convert';
import 'package:floor_plan/core/errors/cad_exceptions.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/services/persistence/autosave_service.dart';
import 'package:floor_plan/services/persistence/project_serializer.dart';
import 'package:floor_plan/services/persistence/schema_migrator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SchemaMigrator v1..v5 -> v6', () {
    test('migrates legacy v1 schema with x1/y1/x2/y2 wall keys to v6', () {
      final v1 = {
        'version': 1,
        'wallHeight': 2.8,
        'walls': [
          {'x1': 0, 'y1': 0, 'x2': 400, 'y2': 0, 'thickness': 20},
          {'x1': 400, 'y1': 0, 'x2': 400, 'y2': 300, 'thickness': 20},
        ],
      };
      final res = SchemaMigrator.migrateToV6(v1);
      expect(res.sourceVersion, 1);
      expect(res.wasMigrated, isTrue);
      expect(res.v6Json['schemaVersion'], 6);
      final walls = res.v6Json['walls'] as List;
      expect(walls.length, 2);
      expect((walls[0] as Map)['sx'], 0);
      expect((walls[0] as Map)['ex'], 400);
      expect((walls[0] as Map)['id'], isNotEmpty);

      final doc = ProjectSerializer.decodeDocument(jsonEncode(v1));
      expect(doc.walls.length, 2);
      expect(doc.walls[0].thicknessCm, 20.0);
      expect(doc.walls[1].thicknessCm, 20.0);
    });

    test('migrates v5 JSON, generates stable UUIDs, and geometrically binds openings & electrical items', () {
      final v5 = {
        'schemaVersion': 5,
        'wallHeight': 2.7,
        'walls': [
          {'sx': 0.0, 'sy': 0.0, 'ex': 400.0, 'ey': 0.0, 'thick': 20.0},
        ],
        'openings': [
          {'type': 'door', 'sub': 'Door', 'px': 200.0, 'py': 0.0, 'w': 0.9, 'h': 2.1},
        ],
        'electrical': [
          {'type': 'socket', 'sub': 'socket_1', 'name': 'S1', 'px': 100.0, 'py': 18.5},
        ],
      };

      final res = SchemaMigrator.migrateToV6(v5);
      expect(res.sourceVersion, 5);
      expect(res.wasMigrated, isTrue);

      final walls = res.v6Json['walls'] as List;
      final wallId = (walls.single as Map)['id'] as String;
      final opening = (res.v6Json['openings'] as List).single as Map;
      final el = (res.v6Json['electrical'] as List).single as Map;

      expect(opening['hostWallId'], wallId);
      expect((opening['t'] as num).toDouble(), closeTo(0.5, 1e-4));
      expect(el['hostWallId'], wallId);
      expect((el['t'] as num).toDouble(), closeTo(0.25, 1e-4));
      expect(el['side'], 1);

      final doc = ProjectSerializer.decodeDocument(jsonEncode(v5));
      expect(doc.walls.single.thicknessCm, 20.0);
      expect(doc.openings.single.hostWallId, doc.walls.single.id);
      expect(doc.electricalItems.single.hostWallId, doc.walls.single.id);
    });

    test('normalizes legacy Russian wall layer names and preserves thicknessCm and layer thicknessMm across v3/v4->v6', () {
      final v3 = {
        'version': 3,
        'wallHeight': 2.7,
        'walls': [
          {
            'sx': 0,
            'sy': 0,
            'ex': 300,
            'ey': 0,
            'thick': 20,
            'layersA': [
              {'id': 'Штукатурка', 'name': 'Штукатурка', 'mm': 20, 'en': true},
            ],
            'layersB': [],
          },
        ],
      };
      final docV3 = ProjectSerializer.decodeDocument(jsonEncode(v3));
      expect(docV3.walls.single.thicknessCm, 20.0);
      expect(docV3.walls.single.layersSideA.single.id, 'plaster');
      expect(docV3.walls.single.layersSideA.single.thicknessMm, 20.0);
      expect(docV3.walls.single.layersSideB, isEmpty);

      final v5WithLegacyLayers = {
        'schemaVersion': 5,
        'wallHeight': 2.7,
        'walls': [
          {
            'sx': 0,
            'sy': 0,
            'ex': 300,
            'ey': 0,
            'thick': 20.0,
            'layersA': [
              {'id': 'Плитка', 'name': 'Плитка', 'mm': 20, 'en': true},
            ],
            'layersB': [],
          },
        ],
      };
      final docV5 =
          ProjectSerializer.decodeDocument(jsonEncode(v5WithLegacyLayers));
      expect(docV5.walls.single.thicknessCm, 20.0);
      expect(docV5.walls.single.layersSideA.single.id, 'tile');
      expect(docV5.walls.single.layersSideA.single.thicknessMm, 20.0);
    });

    test('rejects unknown future major schema version (e.g. v7) cleanly', () {
      final futureJson = {'schemaVersion': 7, 'walls': []};
      expect(
        () => SchemaMigrator.migrateToV6(futureJson),
        throwsA(isA<UnsupportedSchemaVersionException>()),
      );
    });

    test('rejects corrupt JSON structures without silent data loss', () {
      expect(
        () => ProjectSerializer.decodeDocument('{invalid json'),
        throwsA(isA<ProjectSerializationException>()),
      );
      expect(
        () => SchemaMigrator.migrateToV6(['not', 'an', 'object']),
        throwsA(isA<SchemaMigrationException>()),
      );
      expect(
        () => SchemaMigrator.migrateToV6({'schemaVersion': 5, 'walls': 'bad'}),
        throwsA(isA<SchemaMigrationException>()),
      );
      expect(
        () => SchemaMigrator.migrateToV6({'schemaVersion': 5, 'walls': [], 'zones': ['bad']}),
        throwsA(isA<SchemaMigrationException>()),
      );
      expect(
        () => SchemaMigrator.migrateToV6({'schemaVersion': 5, 'wallHeight': -5, 'walls': []}),
        throwsA(isA<SchemaMigrationException>()),
      );
    });

    test('rejects malformed v6 entities directly in SchemaMigrator.migrateToV6', () {
      final validWall = {'sx': 0, 'sy': 0, 'ex': 100, 'ey': 0};
      expect(
        () => SchemaMigrator.migrateToV6({
          'schemaVersion': 6,
          'walls': [validWall],
          'openings': [
            {'px': 'not_a_number', 'py': 0},
          ],
        }),
        throwsA(isA<SchemaMigrationException>()),
      );
      expect(
        () => SchemaMigrator.migrateToV6({
          'schemaVersion': 6,
          'walls': [validWall],
          'electrical': [
            {'px': null, 'py': 10},
          ],
        }),
        throwsA(isA<SchemaMigrationException>()),
      );
      expect(
        () => SchemaMigrator.migrateToV6({
          'schemaVersion': 6,
          'walls': [validWall],
          'objects': [
            {'px': double.nan, 'py': 0},
          ],
        }),
        throwsA(isA<SchemaMigrationException>()),
      );
      expect(
        () => SchemaMigrator.migrateToV6({
          'schemaVersion': 6,
          'walls': [validWall],
          'dimensions': [
            {'sx': 0, 'sy': 0, 'ex': 'bad', 'ey': 0},
          ],
        }),
        throwsA(isA<SchemaMigrationException>()),
      );
      expect(
        () => SchemaMigrator.migrateToV6({
          'schemaVersion': 6,
          'walls': [validWall],
          'zones': [
            {'name': 'Z', 'color': 0xFF000000, 'poly': [['bad', 0]]},
          ],
        }),
        throwsA(isA<SchemaMigrationException>()),
      );
    });
  });

  group('ProjectSerializer & AutosaveService', () {
    test('ProjectSerializer v6 encode/decode round-trip preserves all relational IDs and legacy keys', () {
      final doc = ProjectDocument(wallHeightMeters: 2.95);
      final w = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20, status: RenovationStatus.newBuild);
      final op = WallOpening(
        type: OpeningType.window,
        subtypeName: 'Window',
        position: const Vec2(200, 0),
        widthMeters: 1.4,
        hostWallId: w.id,
        tAlongWall: 0.5,
      );
      final el = ElectricalItem(
        type: ElectricalType.switchItem,
        subType: 'switch_1',
        name: 'SW1',
        position: const Vec2(80, 18.5),
        hostWallId: w.id,
        tAlongWall: 0.2,
        sideSign: 1,
        circuitGroupId: 'circuit_1',
      );
      doc.walls.add(w);
      doc.openings.add(op);
      doc.electricalItems.add(el);
      doc.rebuildAutoZones();

      final raw = ProjectSerializer.encode(doc);
      final decodedMap = jsonDecode(raw) as Map<String, dynamic>;
      expect(decodedMap['schemaVersion'], 6);
      expect(decodedMap.containsKey('walls'), isTrue);
      expect((decodedMap['walls'] as List).single['layersA'], isA<List>());
      expect((decodedMap['walls'] as List).single['layersB'], isA<List>());

      final rt = ProjectSerializer.decodeDocument(raw);
      expect(rt.wallHeightMeters, closeTo(2.95, 1e-4));
      expect(rt.walls.single.id, w.id);
      expect(rt.walls.single.status, RenovationStatus.newBuild);
      expect(rt.openings.single.hostWallId, w.id);
      expect(rt.electricalItems.single.circuitGroupId, 'circuit_1');
    });

    test('AutosaveService debounces writes, flushes cleanly, and backs up legacy v5 on migration', () async {
      final storage = <String, String>{};
      var saveCalls = 0;
      final service = AutosaveService(
        debounceDuration: const Duration(milliseconds: 50),
        saveFn: (k, v) async {
          saveCalls++;
          storage[k] = v;
        },
        loadFn: (k) async => storage[k],
      );

      final doc = ProjectDocument();
      doc.walls.add(Wall(const Vec2(0, 0), const Vec2(300, 0)));

      service.scheduleSave(doc);
      service.scheduleSave(doc);
      expect(service.hasPendingSave, isTrue);
      expect(saveCalls, 0);

      await service.flush();
      expect(service.hasPendingSave, isFalse);
      // Writes both v5 & v6 keys in one flush
      expect(storage.containsKey(AutosaveService.primaryKeyV6), isTrue);
      expect(storage.containsKey(AutosaveService.legacyKeyV5), isTrue);

      // Simulate loading legacy-only v5 project
      final legacyOnly = <String, String>{
        AutosaveService.legacyKeyV5: jsonEncode({
          'schemaVersion': 5,
          'wallHeight': 2.7,
          'walls': [
            {'sx': 10, 'sy': 20, 'ex': 310, 'ey': 20, 'thick': 15},
          ],
        }),
      };
      final legacyService = AutosaveService(
        saveFn: (k, v) async => legacyOnly[k] = v,
        loadFn: (k) async => legacyOnly[k],
      );
      final loaded = await legacyService.loadProject();
      expect(loaded.migratedFromLegacy, isTrue);
      expect(loaded.sourceVersion, 5);
      expect(loaded.document?.walls.length, 1);
      expect(legacyOnly.containsKey(AutosaveService.legacyBackupKeyV5), isTrue);
      expect(legacyOnly.containsKey(AutosaveService.primaryKeyV6), isTrue);
      service.dispose();
    });
  });
}
