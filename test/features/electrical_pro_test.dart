import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/commands/electrical_commands.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/snap_settings.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/features/electrical_pro/electrical_pro_calculator.dart';
import 'package:floor_plan/features/estimate/estimate_calculator.dart';
import 'package:floor_plan/services/persistence/project_serializer.dart';
import 'package:floor_plan/services/persistence/schema_migrator.dart';

void main() {
  group('Creator #11 — Electrical PRO', () {
    test('Circuit presets cover ГР-1..ГР-4 and infer group codes accurately', () {
      expect(kElectricalCircuitPresets.length, 4);
      expect(
        kElectricalCircuitPresets.map((p) => p.code),
        containsAll(['ГР-1', 'ГР-2', 'ГР-3', 'ГР-4']),
      );

      final light = ElectricalItem(
        name: 'Люстра',
        type: ElectricalType.light,
        subType: 'chandelier',
        position: const Vec2(200, 200),
      );
      final ip44 = ElectricalItem(
        name: 'Розетка ванной',
        type: ElectricalType.socket,
        subType: 'socket_ip44',
        position: const Vec2(100, 100),
      );
      final hob = ElectricalItem(
        name: 'Силовая 32А',
        type: ElectricalType.socket,
        subType: 'socket_power',
        position: const Vec2(300, 100),
      );
      final custom = ElectricalItem(
        name: 'Розетка',
        type: ElectricalType.socket,
        subType: 'socket_single',
        position: const Vec2(50, 50),
        circuitGroupId: 'ГР-3',
      );

      expect(ElectricalProCalculator.inferCircuitGroupCode(light), 'ГР-1');
      expect(ElectricalProCalculator.inferCircuitGroupCode(ip44), 'ГР-3');
      expect(ElectricalProCalculator.inferCircuitGroupCode(hob), 'ГР-4');
      expect(ElectricalProCalculator.inferCircuitGroupCode(custom), 'ГР-3');
    });

    test('Orthogonal cable routing, +15% reserve, chasing, multi-gang backboxes & DIN schedule', () {
      final doc = ProjectDocument(wallHeightMeters: 2.8);
      doc.walls.add(Wall(const Vec2(0, 0), const Vec2(500, 0)));
      // Explicit panel at origin (0, 0)
      doc.objects.add(
        InteriorObject(
          category: 'Электрика',
          name: 'Электрощиток 24 мод.',
          position: const Vec2(0, 0),
          widthMeters: 0.4,
          depthMeters: 0.12,
          heightMeters: 0.4,
        ),
      );

      // 2 adjacent sockets at 7.1 cm pitch -> 1x 2-gang frame, 2 backboxes
      doc.electricalItems.addAll([
        ElectricalItem(
          id: 'sw1',
          name: 'Выключатель 1',
          type: ElectricalType.switchItem,
          subType: 'switch_1',
          position: const Vec2(100, 0),
          heightFromFloorMm: 900,
          circuitGroupId: 'ГР-1',
          linkedSwitchIds: ['lt1'],
        ),
        ElectricalItem(
          id: 'lt1',
          name: 'Люстра гостиная',
          type: ElectricalType.light,
          subType: 'chandelier',
          position: const Vec2(250, 200),
          heightFromFloorMm: 2800,
          circuitGroupId: 'ГР-1',
          linkedSwitchIds: ['sw1'],
        ),
        ElectricalItem(
          id: 'sk1',
          name: 'Розетка ТВ 1',
          type: ElectricalType.socket,
          subType: 'socket_single',
          position: const Vec2(200, 0),
          heightFromFloorMm: 300,
          circuitGroupId: 'ГР-2',
        ),
        ElectricalItem(
          id: 'sk2',
          name: 'Розетка ТВ 2',
          type: ElectricalType.socket,
          subType: 'socket_single',
          position: const Vec2(207.1, 0),
          heightFromFloorMm: 300,
          circuitGroupId: 'ГР-2',
        ),
        ElectricalItem(
          id: 'sk_hob',
          name: 'Варочная 32А',
          type: ElectricalType.socket,
          subType: 'socket_power',
          position: const Vec2(400, 0),
          heightFromFloorMm: 100,
          circuitGroupId: 'ГР-4',
        ),
      ]);

      final report = ElectricalProCalculator.calculate(doc);
      expect(report.hasExplicitPanel, isTrue);
      expect(report.routes.length, 5);
      expect(report.cable3x15M, greaterThan(0));
      expect(report.cable3x25M, greaterThan(0));
      expect(report.cable3x6M, greaterThan(0));
      expect(report.chasingMeters, greaterThan(0));
      expect(report.backboxes.totalBackboxes, 4); // 1 switch + 3 sockets (light has 0)
      expect(report.backboxes.frames2Gang, 1);
      expect(report.backboxes.frames1Gang, 2); // sw1 and sk_hob
      expect(report.dinPanel.usedModules, greaterThan(0));
      expect(
        [18, 24, 36].contains(report.dinPanel.enclosureModules),
        isTrue,
      );

      // Verify bidirectional switch-light resolvers
      final linkedLights = ElectricalProCalculator.resolveLinkedLightsForSwitch(
        doc,
        doc.electricalItems.firstWhere((e) => e.id == 'sw1'),
      );
      expect(linkedLights.map((l) => l.id), ['lt1']);
      final linkedSwitches =
          ElectricalProCalculator.resolveLinkedSwitchesForLight(
        doc,
        doc.electricalItems.firstWhere((e) => e.id == 'lt1'),
      );
      expect(linkedSwitches.map((s) => s.id), ['sw1']);

      // Estimate BOM integration
      final est = EstimateCalculator.calculate(doc);
      final titles = est.bomLines.map((l) => '${l.name} ${l.note}').join('\n');
      expect(titles, contains('ВВГнг-LS 3×1.5'));
      expect(titles, contains('ВВГнг-LS 3×2.5'));
      expect(titles, contains('ВВГнг-LS 3×6'));
      expect(titles, contains('Штробление стен'));
      expect(titles, contains('Подрозетники'));
      expect(titles, contains('DIN'));
    });

    test('UpdateElectricalCommand + SchemaMigrator + ProjectSerializer round-trip', () {
      final doc = ProjectDocument(
        layerSettings: LayerVisibilitySettings(
          showCableRouting: true,
          showSwitchLinks: false,
        ),
      );
      final sw = ElectricalItem(
        id: 'sw_a',
        name: 'Выкл',
        type: ElectricalType.switchItem,
        subType: 'switch_1',
        position: const Vec2(10, 10),
      );
      doc.electricalItems.add(sw);

      final cmd = UpdateElectricalCommand(
        itemId: 'sw_a',
        circuitGroupId: 'ГР-1',
        linkedSwitchIds: ['lt_b'],
      );
      cmd.execute(doc);
      expect(doc.electricalItems.single.circuitGroupId, 'ГР-1');
      expect(doc.electricalItems.single.linkedSwitchIds, ['lt_b']);

      final encoded = ProjectSerializer.encode(doc);
      final mig = SchemaMigrator.migrateToV6(jsonDecode(encoded));
      expect(mig.v6Json['settings'], isA<Map<String, dynamic>>());
      final decoded = ProjectSerializer.decodeDocument(encoded);
      expect(decoded.electricalItems.single.circuitGroupId, 'ГР-1');
      expect(decoded.electricalItems.single.linkedSwitchIds, ['lt_b']);
      expect(decoded.layerSettings.showCableRouting, isTrue);
      expect(decoded.layerSettings.showSwitchLinks, isFalse);

      cmd.undo(doc);
      expect(doc.electricalItems.single.circuitGroupId, isNull);
      expect(doc.electricalItems.single.linkedSwitchIds, isEmpty);
    });

    test('CHAL-M6-03: Opposite-side unlinked sockets compute geometric sideSign and stay separate', () {
      final doc = ProjectDocument();
      // 45° rotated wall
      doc.walls.add(Wall(const Vec2(0, 0), const Vec2(400, 400)));
      final invSqrt2 = 1.0 / math.sqrt2;
      final dir = Vec2(invSqrt2, invSqrt2);
      final norm = Vec2(-invSqrt2, invSqrt2);

      // 6 unlinked sockets on +norm side (default sideSign: 1)
      for (int i = 0; i < 6; i++) {
        final pos = dir * (40.0 + i * 7.1) + norm * 16.0;
        doc.electricalItems.add(
          ElectricalItem(
            id: 'side_a_$i',
            name: 'Розетка А$i',
            type: ElectricalType.socket,
            subType: 'socket_single',
            position: pos,
            hostWallId: null,
          ),
        );
      }
      // 1 unlinked socket on -norm side (also default sideSign: 1!)
      doc.electricalItems.add(
        ElectricalItem(
          id: 'side_b_0',
          name: 'Розетка Б0',
          type: ElectricalType.socket,
          subType: 'socket_single',
          position: dir * 40.0 - norm * 16.0,
          hostWallId: null,
        ),
      );

      final report = ElectricalProCalculator.calculate(doc);
      expect(report.backboxes.totalBackboxes, 7);
      expect(report.backboxes.frames5Gang, 1);
      expect(report.backboxes.frames1Gang, 2);
      expect(report.backboxes.frames2Gang, 0);
    });

    test('CHAL-M6-04: Custom circuitGroupId values are preserved & reach 24 and 36 DIN enclosures', () {
      final doc24 = ProjectDocument();
      doc24.walls.add(Wall(const Vec2(0, 0), const Vec2(500, 0)));
      for (int i = 11; i <= 26; i++) {
        doc24.electricalItems.add(
          ElectricalItem(
            id: 'sk_$i',
            name: 'Розетка $i',
            type: ElectricalType.socket,
            subType: 'socket_single',
            position: Vec2(20.0 + (i - 11) * 20.0, 0),
            circuitGroupId: 'ГР-$i',
          ),
        );
      }
      final rep24 = ElectricalProCalculator.calculate(doc24);
      expect(rep24.dinPanel.usedModules, greaterThan(16));
      expect(rep24.dinPanel.usedModules, lessThanOrEqualTo(22));
      expect(rep24.dinPanel.enclosureModules, 24);

      final doc36 = ProjectDocument();
      doc36.walls.add(Wall(const Vec2(0, 0), const Vec2(600, 0)));
      for (int i = 11; i <= 34; i++) {
        doc36.electricalItems.add(
          ElectricalItem(
            id: 'sk36_$i',
            name: 'Розетка $i',
            type: ElectricalType.socket,
            subType: 'socket_single',
            position: Vec2(20.0 + (i - 11) * 20.0, 0),
            circuitGroupId: 'ГР-$i',
          ),
        );
      }
      final rep36 = ElectricalProCalculator.calculate(doc36);
      expect(rep36.dinPanel.usedModules, greaterThan(22));
      expect(rep36.dinPanel.enclosureModules, 36);
    });
  });
}
