import 'dart:convert';
import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/app/selection_store.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/commands/block_commands.dart';
import 'package:floor_plan/domain/commands/document_commands.dart';
import 'package:floor_plan/domain/commands/engineering_commands.dart';
import 'package:floor_plan/domain/models/custom_block.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/engineering_item.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/engine/cad_2d/cad_2d_painter.dart' show CadDerivedGeometryCache;
import 'package:floor_plan/engine/cad_2d/selection_hit_tester.dart';
import 'package:floor_plan/engine/render_3d/camera_3d.dart';
import 'package:floor_plan/engine/render_3d/scene_3d_hit_tester.dart';
import 'package:floor_plan/engine/render_3d/scene_builder_3d.dart';
import 'package:floor_plan/features/engineering/engineering_calculator.dart';
import 'package:floor_plan/features/estimate/snapshot_comparison.dart';
import 'package:floor_plan/features/kitchen_builder/kitchen_generator.dart';
import 'package:floor_plan/services/export/dxf_exporter.dart';
import 'package:floor_plan/services/export/svg_exporter.dart';
import 'package:floor_plan/services/persistence/project_serializer.dart';

void main() {
  group('Creator #13 & ADV-4 — Engineering, Kitchen, Blocks, Snapshots, Unhosted Openings', () {
    test('Heated floor 15 cm inset & fixed furniture deduction @ 150 W/m2', () {
      final zone = RoomZone(
        id: 'bath_1',
        name: 'Санузел',
        colorArgb: 0xFF06B6D4,
        polygon: const [
          Vec2(0, 0),
          Vec2(200, 0),
          Vec2(200, 200),
          Vec2(0, 200),
        ],
      );
      final objects = [
        InteriorObject(
          category: 'Сантехника',
          name: 'Ванна акриловая 170×75',
          position: const Vec2(100, 100),
          widthMeters: 1.70,
          depthMeters: 0.75,
          heightMeters: 0.60,
        ),
        InteriorObject(
          category: 'Мебель',
          name: 'Пуф декоративный',
          position: const Vec2(60, 150),
          widthMeters: 0.40,
          depthMeters: 0.40,
          heightMeters: 0.45,
        ),
      ];

      final hf = EngineeringCalculator.buildHeatedFloorZone(zone, objects);
      // 200x200 cm inset by 15 cm each side -> 170x170 cm = 2.89 m2 minus bath (1.7*0.75=1.275 m2) = 1.615 -> 1.62 m2
      expect(hf.netAreaSqM, closeTo(1.62, 0.05));
      expect(hf.totalWatts, closeTo(hf.netAreaSqM * 150.0, 5.0));
      expect(hf.thermostatPosition, isNotNull);
    });

    test('VK drain Ø50 slope check flags out-of-range slope and passes 2.5 cm/m', () {
      final doc = ProjectDocument();
      doc.engineeringItems.addAll([
        EngineeringItem(
          id: 'bad_drain',
          system: EngineeringSystem.plumbing,
          kind: EngineeringKind.pipeDrain50,
          name: 'Слив Ø50 плохой',
          position: const Vec2(0, 0),
          endPosition: const Vec2(150, 0),
          diameterMm: 50,
          slopeCmPerM: 0.8,
        ),
        EngineeringItem(
          id: 'ok_drain',
          system: EngineeringSystem.plumbing,
          kind: EngineeringKind.pipeDrain50,
          name: 'Слив Ø50 норма',
          position: const Vec2(0, 50),
          endPosition: const Vec2(150, 50),
          diameterMm: 50,
          slopeCmPerM: 2.5,
        ),
      ]);

      final issues = EngineeringCalculator.validateEngineering(doc);
      expect(issues.length, 1);
      expect(issues.single.code, 'vk_drain_slope');
      expect(issues.single.entityIds, ['bad_drain']);

      final cmd = AddEngineeringItemCommand(
        EngineeringItem(
          system: EngineeringSystem.hvac,
          kind: EngineeringKind.radiator,
          name: 'Радиатор 1200 Вт',
          position: const Vec2(200, 10),
          powerWatts: 1200,
        ),
      );
      cmd.execute(doc);
      final report = EngineeringCalculator.calculateReport(doc);
      expect(report.drain50Meters, closeTo(3.0, 0.01));
      expect(report.radiatorsCount, 1);
      expect(report.radiatorsTotalWatts, 1200);
      cmd.undo(doc);
      expect(doc.engineeringItems.length, 2);
    });

    test('KitchenGenerator produces Linear/L/U, Work Triangle, 600mm backsplash & sockets', () {
      final wall = Wall(const Vec2(0, 0), const Vec2(450, 0));
      final lShape = KitchenGenerator.generate(
        layout: KitchenLayoutType.lShape,
        originWorld: const Vec2(20, 10),
        moduleWidthMm: 600,
        totalLengthM: 3.0,
        wingLengthM: 1.8,
        walls: [wall],
      );
      expect(lShape.objects.length, greaterThanOrEqualTo(5));
      expect(lShape.electricalItems.length, greaterThanOrEqualTo(3));
      expect(
        lShape.electricalItems.any((e) => e.circuitGroupId == 'ГР-4'),
        isTrue,
      );
      expect(
        lShape.backsplashAreaSqM,
        closeTo(lShape.totalRunLengthM * 0.60, 0.02),
      );
      expect(lShape.workTriangle.totalPerimeterM, greaterThan(2.0));

      final uShape = KitchenGenerator.generate(
        layout: KitchenLayoutType.uShape,
        originWorld: const Vec2(20, 10),
        moduleWidthMm: 450,
        totalLengthM: 2.7,
        wingLengthM: 1.5,
      );
      expect(uShape.objects.length, greaterThan(lShape.objects.length - 1));
    });

    test('CustomBlock save/insert/undo and ProjectSnapshot compare/restore', () {
      final doc = ProjectDocument();
      doc.walls.addAll([
        Wall(const Vec2(0, 0), const Vec2(400, 0)),
        Wall(const Vec2(400, 0), const Vec2(400, 300)),
        Wall(const Vec2(400, 300), const Vec2(0, 300)),
        Wall(const Vec2(0, 300), const Vec2(0, 0)),
      ]);
      doc.rebuildAutoZones();

      final block = CustomBlock(
        name: 'Обеденная группа',
        objects: [
          InteriorObject(
            category: 'Столы',
            name: 'Стол 120×80',
            position: Vec2.zero,
            widthMeters: 1.2,
            depthMeters: 0.8,
            heightMeters: 0.75,
          ),
        ],
        electricalItems: [
          ElectricalItem(
            name: 'Люстра над столом',
            type: ElectricalType.light,
            subType: 'chandelier',
            position: Vec2.zero,
          ),
        ],
      );

      final saveBlockCmd = SaveCustomBlockCommand(block);
      saveBlockCmd.execute(doc);
      expect(doc.customBlocks.length, 1);

      final insertCmd = InsertCustomBlockCommand(
        block: block,
        targetCenter: const Vec2(200, 150),
      );
      insertCmd.execute(doc);
      expect(doc.objects.length, 1);
      expect(doc.objects.single.position.x, closeTo(200, 0.01));
      expect(doc.electricalItems.length, 1);

      final snapA = SnapshotMetrics.createSnapshot(doc, name: 'Вариант А');
      doc.objects.add(
        InteriorObject(
          category: 'Хранение',
          name: 'Шкаф 200×60',
          position: const Vec2(100, 60),
          widthMeters: 2.0,
          depthMeters: 0.6,
          heightMeters: 2.2,
        ),
      );
      final snapB = SnapshotMetrics.createSnapshot(doc, name: 'Вариант Б');
      expect(snapB.storageVolumeCuM, greaterThan(snapA.storageVolumeCuM));
      expect(snapB.budgetOptimalRub, greaterThanOrEqualTo(snapA.budgetOptimalRub));

      doc.snapshots.addAll([snapA, snapB]);
      final encoded = ProjectSerializer.encode(doc);
      final decoded = ProjectSerializer.decodeDocument(encoded);
      expect(decoded.customBlocks.length, 1);
      expect(decoded.snapshots.length, 2);

      final restoreCmd = RestoreProjectSnapshotCommand(
        targetDocument: ProjectSerializer.decodeDocument(
          jsonEncode(snapA.documentJson),
        ),
        snapshotName: snapA.name,
      );
      restoreCmd.execute(doc);
      expect(doc.objects.length, 1);
      expect(doc.snapshots.length, 2); // snapshots preserved across restore!
      restoreCmd.undo(doc);
      expect(doc.objects.length, 2);

      insertCmd.undo(doc);
      expect(doc.objects.length, 1);
    });

    test('ADV-4: resolveOpeningHostWall geometric fallback works across hit test, DXF, SVG', () {
      final doc = ProjectDocument();
      final wall = Wall(const Vec2(0, 0), const Vec2(400, 0));
      doc.walls.add(wall);
      final unhostedDoor = WallOpening(
        type: OpeningType.door,
        subtypeName: 'door_single',
        position: const Vec2(200, 3), // 3 cm from axis, hostWallId omitted
        widthMeters: 0.9,
        rotation: 0,
        hostWallId: null,
      );
      doc.openings.add(unhostedDoor);

      final resolved = doc.resolveOpeningHostWall(unhostedDoor);
      expect(resolved?.id, wall.id);

      final cache = CadDerivedGeometryCache();
      cache.ensureUpdated(doc, 1);
      final hit = SelectionHitTester.hitTestTap(
        worldPos: const Offset(200, 3),
        canvasScale: 1.0,
        doc: doc,
        derivedCache: cache,
      );
      expect(hit, isA<HitOpening>());
      expect((hit as HitOpening).opening.id, unhostedDoor.id);

      final dxf = DxfExporter.export(doc);
      expect(dxf, contains('A-DOOR'));
      final svg = SvgExporter.exportPlan(doc);
      expect(svg, contains('<svg'));
    });

    test('CHAL-M6-05 & Rev #5: 10 cm demolish wall + 12 cm offset unhosted opening hides consistently across 2D, 3D, DXF & SVG', () {
      final doc = ProjectDocument(
        renovationPhaseFilter: RenovationPhaseFilter.afterFinal,
      );
      final wDemo = Wall(
        const Vec2(0, 0),
        const Vec2(400, 0),
        thicknessCm: 10.0,
        status: RenovationStatus.demolish,
      );
      final op = WallOpening(
        type: OpeningType.door,
        subtypeName: 'door_single',
        position: const Vec2(200, 12), // 12 cm from centerline (<= max(15, 10))
        widthMeters: 0.9,
        hostWallId: null,
      );
      doc.walls.add(wDemo);
      doc.openings.add(op);

      expect(doc.resolveOpeningHostWall(op)?.id, wDemo.id);

      final cache2d = CadDerivedGeometryCache();
      cache2d.ensureUpdated(
        doc,
        1,
        phaseFilter: RenovationPhaseFilter.afterFinal,
      );
      expect(cache2d.openingBindings[op.id]?.hostWall?.id, wDemo.id);

      final hit2d = SelectionHitTester.hitTestTap(
        worldPos: const Offset(200, 12),
        canvasScale: 1.0,
        doc: doc,
        derivedCache: cache2d,
        phaseFilter: RenovationPhaseFilter.afterFinal,
      );
      expect(hit2d, isA<HitEmptyCanvas>());

      final cam = Camera3D.fromViewport(
        size: const Size(1280, 720),
        yaw: -0.65,
        pitch: 0.72,
        zoom: 1.0,
        pan: Offset.zero,
        pivot: const Offset(200, 0),
      );
      final cache3d = Scene3DCache();
      addTearDown(cache3d.dispose);
      final scene3d = Scene3DBuilder.buildScene(
        doc: doc,
        camera: cam,
        cache: cache3d,
        wallViewMode: WallViewMode3D.fullWalls,
        effectiveDocWallHeightM: 2.7,
        selectedWall: null,
        selectedWallSide: null,
        selectedObjectId: null,
        selectedOpeningId: null,
        selectedElectricalId: null,
        resolveImage: (_) => null,
        resolveMesh: (_) => null,
        phaseFilter: RenovationPhaseFilter.afterFinal,
      );
      expect(scene3d.faces, isEmpty);

      final hit3d = Scene3DHitTester.hitTest(
        const Offset(640, 400),
        doc: doc,
        camera: cam,
        wallViewMode: WallViewMode3D.fullWalls,
        effectiveDocWallHeightM: 2.7,
        phaseFilter: RenovationPhaseFilter.afterFinal,
      );
      expect(hit3d, isNull);

      final dxf = DxfExporter.export(doc);
      final dxfEntities = dxf.split('ENTITIES').last;
      expect(dxfEntities.contains('A-DOOR'), isFalse);
      final svg = SvgExporter.exportPlan(doc);
      expect(svg.contains('#92400e'), isFalse);
    });

    test('Rev #4 Unit: EngineeringItem & HeatedFloorZone hit-testing, marquee, SelectionStore & UpdateHeatedFloorZoneCommand', () {
      final doc = ProjectDocument();
      final drainPipe = EngineeringItem(
        id: 'pipe_1',
        system: EngineeringSystem.plumbing,
        kind: EngineeringKind.pipeDrain50,
        name: 'Слив Ø50',
        position: const Vec2(50, 50),
        endPosition: const Vec2(200, 50),
        diameterMm: 50,
        slopeCmPerM: 1.0,
      );
      final rad = EngineeringItem(
        id: 'rad_1',
        system: EngineeringSystem.hvac,
        kind: EngineeringKind.radiator,
        name: 'Радиатор',
        position: const Vec2(300, 120),
        powerWatts: 1000,
      );
      final hf = HeatedFloorZone(
        id: 'hf_1',
        zoneId: 'z_1',
        name: 'Тёплый пол',
        polygon: const [
          Vec2(100, 150),
          Vec2(250, 150),
          Vec2(250, 280),
          Vec2(100, 280),
        ],
        netAreaSqM: 1.95,
        wattagePerSqM: 150.0,
        totalWatts: 293.0,
      );
      doc.engineeringItems.addAll([drainPipe, rad]);
      doc.heatedFloorZones.add(hf);

      final cache = CadDerivedGeometryCache();
      cache.ensureUpdated(doc, 1);

      expect(
        SelectionHitTester.hitTestTap(
          worldPos: const Offset(120, 52),
          canvasScale: 1.0,
          doc: doc,
          derivedCache: cache,
        ),
        isA<HitEngineeringItem>(),
      );
      expect(
        SelectionHitTester.hitTestTap(
          worldPos: const Offset(305, 120),
          canvasScale: 1.0,
          doc: doc,
          derivedCache: cache,
        ),
        isA<HitEngineeringItem>(),
      );
      expect(
        SelectionHitTester.hitTestTap(
          worldPos: const Offset(175, 210),
          canvasScale: 1.0,
          doc: doc,
          derivedCache: cache,
        ),
        isA<HitHeatedFloorZone>(),
      );

      // Layer visibility gates hit-testing
      doc.layerSettings.showPlumbingLayer = false;
      expect(
        SelectionHitTester.hitTestTap(
          worldPos: const Offset(120, 52),
          canvasScale: 1.0,
          doc: doc,
          derivedCache: cache,
        ),
        isA<HitEmptyCanvas>(),
      );
      doc.layerSettings.showPlumbingLayer = true;

      final marquee = SelectionHitTester.computeMarqueeSelection(
        marqueeWorld: const Rect.fromLTRB(40, 40, 350, 300),
        isLeftToRight: true,
        canvasScale: 1.0,
        doc: doc,
      );
      expect(marquee.engineeringIds, {'pipe_1', 'rad_1'});
      expect(marquee.heatedFloorIds, {'hf_1'});

      final sel = SelectionStore();
      sel.selectSingle(SelectionEntityType.engineering, 'pipe_1');
      expect(sel.primaryEngineeringId, 'pipe_1');

      final updHf = UpdateHeatedFloorZoneCommand(
        zoneId: 'hf_1',
        name: 'Пол ванной',
        wattagePerSqM: 200.0,
      );
      updHf.execute(doc);
      expect(doc.heatedFloorZones.single.name, 'Пол ванной');
      expect(doc.heatedFloorZones.single.totalWatts, 390.0);
      updHf.undo(doc);
      expect(doc.heatedFloorZones.single.wattagePerSqM, 150.0);

      final clearCmd = ClearProjectCommand();
      clearCmd.execute(doc);
      sel.pruneMissing(doc);
      expect(sel.hasAnySelection, isFalse);
      clearCmd.undo(doc);
      expect(doc.engineeringItems.length, 2);
      expect(doc.heatedFloorZones.length, 1);
    });
  });
}
