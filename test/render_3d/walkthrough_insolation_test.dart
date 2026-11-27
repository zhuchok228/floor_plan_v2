import 'dart:io';
import 'dart:ui' show Offset, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/app/app_controller.dart';
import 'package:floor_plan/app/viewport_store.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/commands/document_commands.dart';
import 'package:floor_plan/domain/models/constructive_element.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/domain/presets/style_moodboards.dart';
import 'package:floor_plan/engine/render_3d/camera_3d.dart';
import 'package:floor_plan/engine/render_3d/mesh_3d.dart' show Parsed3DMesh, Vec3;
import 'package:floor_plan/engine/render_3d/scene_3d_hit_tester.dart';
import 'package:floor_plan/engine/render_3d/scene_builder_3d.dart';
import 'package:floor_plan/engine/render_3d/webgl_scene_html_builder.dart';
import 'package:floor_plan/services/assets/asset_catalog_service.dart';
import 'package:floor_plan/services/assets/mesh_loader_service.dart';

void main() {
  group('Creator #12 — 3D Walkthrough, Compass Insolation, Lights, Moodboards & WebGL Builder', () {
    test('Camera3D walkthrough uses FOV 60, eye height 165/110 cm & clips near-plane geometry cleanly', () {
      final camStand = Camera3D.walkthrough(
        size: const Size(1280, 720),
        eyePosCm: const Vec3(0, 0, 165),
        yaw: 0,
        pitch: 0,
      );
      expect(camStand.mode, CameraMode3D.walkthrough);
      expect(camStand.fovDeg, 60.0);

      // Quad extending behind camera (x from -50 to +200 cm, since yaw=0 looks along +X)
      final clipped = camStand.projectClippedPolygon([
        const Vec3(-50, -40, 0),
        const Vec3(200, -40, 0),
        const Vec3(200, 40, 200),
        const Vec3(-50, 40, 200),
      ]);
      expect(clipped, isNotNull);
      expect(clipped!.length, greaterThanOrEqualTo(3));
      for (final p in clipped) {
        expect(p.$1.dx.isFinite, isTrue);
        expect(p.$1.dy.isFinite, isTrue);
      }
    });

    test('ViewportStore walkthrough collision blocks solid wall but allows walking through WallOpening door', () {
      final doc = ProjectDocument();
      final wall = Wall(const Vec2(200, 0), const Vec2(200, 400));
      doc.walls.add(wall);
      doc.openings.add(
        WallOpening(
          type: OpeningType.door,
          subtypeName: 'door_single',
          position: const Vec2(200, 200),
          widthMeters: 1.0,
          rotation: 90,
          hostWallId: wall.id,
        ),
      );

      final vp = ViewportStore();
      vp.enterWalkthrough(doc);
      expect(vp.cameraMode3D, CameraMode3D.walkthrough);
      expect(vp.walkthroughEyeCm.z, 165.0);

      vp.toggleWalkthroughSitting();
      expect(vp.walkthroughEyeCm.z, 110.0);
      vp.toggleWalkthroughSitting();
      expect(vp.walkthroughEyeCm.z, 165.0);

      // Position near solid portion (y = 50) facing +X toward wall at x = 200
      vp.walkthroughEyeCm = const Vec3(175, 50, 165);
      vp.walkthroughYaw = 0.0;
      vp.moveWalkthrough(60.0, 0.0, doc);
      expect(vp.walkthroughEyeCm.x, lessThan(200.0)); // blocked by wall!

      // Position at doorway (y = 200) facing +X -> passes right through!
      vp.walkthroughEyeCm = const Vec3(175, 200, 165);
      vp.moveWalkthrough(60.0, 0.0, doc);
      expect(vp.walkthroughEyeCm.x, greaterThan(205.0));

      // Bookmarks save & apply round-trip
      final bm = vp.createBookmarkSnapshot('У входа');
      expect(bm.isWalkthrough, isTrue);
      vp.exitWalkthrough();
      expect(vp.cameraMode3D, CameraMode3D.orbit);
      vp.applyCameraBookmark(bm);
      expect(vp.cameraMode3D, CameraMode3D.walkthrough);
      expect(vp.walkthroughEyeCm.x, closeTo(bm.fpPosX, 0.01));
    });

    test('StyleMoodboards use verified textures and ApplyMoodboardCommand is undoable', () {
      expect(kStyleMoodboards.length, greaterThanOrEqualTo(6));
      for (final mb in kStyleMoodboards) {
        expect(File(mb.floorTextureId).existsSync(), isTrue, reason: mb.floorTextureId);
        expect(File(mb.wallTextureId).existsSync(), isTrue, reason: mb.wallTextureId);
        expect(File(mb.accentWallTextureId).existsSync(), isTrue, reason: mb.accentWallTextureId);
        expect(File(mb.wetZoneTileTextureId).existsSync(), isTrue, reason: mb.wetZoneTileTextureId);
        expect(File(mb.furnitureTextureId).existsSync(), isTrue, reason: mb.furnitureTextureId);
      }

      final doc = ProjectDocument();
      doc.walls.addAll([
        Wall(const Vec2(0, 0), const Vec2(300, 0)),
        Wall(const Vec2(300, 0), const Vec2(300, 300)),
        Wall(const Vec2(300, 300), const Vec2(0, 300)),
        Wall(const Vec2(0, 300), const Vec2(0, 0)),
      ]);
      doc.zones.add(
        RoomZone(
          name: 'Гостиная',
          colorArgb: 0xFF3B82F6,
          polygon: const [
            Vec2(0, 0),
            Vec2(300, 0),
            Vec2(300, 300),
            Vec2(0, 300),
          ],
        ),
      );

      final cmd = ApplyMoodboardCommand(kStyleMoodboards.first);
      cmd.execute(doc);
      expect(doc.activeMoodboardId, kStyleMoodboards.first.id);
      expect(doc.zones.single.textureId, kStyleMoodboards.first.floorTextureId);

      cmd.undo(doc);
      expect(doc.activeMoodboardId, isNull);
      expect(doc.zones.single.textureId, isNull);
    });

    test('Insolation time/north angle, evening lights & offline WebGL HTML builder', () {
      final doc = ProjectDocument(northAngleDeg: 45.0, sunTimeHours: 21.0);
      doc.walls.add(Wall(const Vec2(0, 0), const Vec2(400, 0)));
      doc.openings.add(
        WallOpening(
          type: OpeningType.window,
          subtypeName: 'window_double',
          position: const Vec2(200, 0),
          widthMeters: 1.5,
          hostWallId: doc.walls.single.id,
        ),
      );
      doc.electricalItems.add(
        ElectricalItem(
          id: 'lt_main',
          name: 'Люстра',
          type: ElectricalType.light,
          subType: 'chandelier',
          position: const Vec2(200, 200),
          circuitGroupId: 'ГР-1',
        ),
      );

      final cache = Scene3DCache();
      addTearDown(cache.dispose);
      final scene = Scene3DBuilder.buildScene(
        doc: doc,
        camera: Camera3D.fromViewport(
          size: const Size(1280, 720),
          yaw: -0.65,
          pitch: 0.72,
          zoom: 1.0,
          pan: Offset.zero,
          pivot: const Offset(200, 100),
        ),
        cache: cache,
        wallViewMode: WallViewMode3D.fullWalls,
        effectiveDocWallHeightM: doc.wallHeightMeters,
        selectedWall: null,
        selectedWallSide: null,
        selectedObjectId: null,
        selectedOpeningId: null,
        selectedElectricalId: null,
        resolveImage: (_) => null,
        resolveMesh: (_) => null,
      );
      expect(scene.faces, isNotEmpty);

      final html = WebGlSceneHtmlBuilder.buildHtml(
        doc,
        yaw: -0.65,
        pitch: 0.72,
        zoom: 1.0,
        isWalkthrough: false,
      );
      expect(html, contains('<!DOCTYPE html>'));
      expect(html, contains('<canvas'));
      expect(html, contains('getContext(\'webgl'));
      expect(html.contains("getContext('2d')"), isFalse);
      expect(html, contains('"isWalkthrough":false'));
      expect(html, contains('"openings":'));
      expect(html.contains('https://'), isFalse);
      expect(html.contains('http://'), isFalse);
    });

    test('CHAL-M6-01 & Rev #2: 3D clickable switch toggles linked and unlinked group lights OFF and ON', () {
      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      final doc = ctrl.docStore.document;
      doc.sunTimeHours = 22.0;
      final sw1 = ElectricalItem(
        id: 'sw-1',
        name: 'Выкл 1',
        type: ElectricalType.switchItem,
        subType: 'switch_1',
        position: const Vec2(100, 0),
        circuitGroupId: 'ГР-1',
        linkedSwitchIds: ['lt-1'],
      );
      final lt1 = ElectricalItem(
        id: 'lt-1',
        name: 'Свет 1',
        type: ElectricalType.light,
        subType: 'chandelier',
        position: const Vec2(200, 150),
        circuitGroupId: 'ГР-1',
        linkedSwitchIds: ['sw-1'],
      );
      doc.electricalItems.addAll([sw1, lt1]);

      final cache = Scene3DCache();
      addTearDown(cache.dispose);
      int countEveningHalos() {
        final scene = Scene3DBuilder.buildScene(
          doc: doc,
          camera: Camera3D.fromViewport(
            size: const Size(1280, 720),
            yaw: -0.65,
            pitch: 0.72,
            zoom: 1.0,
            pan: Offset.zero,
            pivot: const Offset(150, 100),
          ),
          cache: cache,
          wallViewMode: WallViewMode3D.fullWalls,
          effectiveDocWallHeightM: doc.wallHeightMeters,
          selectedWall: null,
          selectedWallSide: null,
          selectedObjectId: null,
          selectedOpeningId: null,
          selectedElectricalId: null,
          resolveImage: (_) => null,
          resolveMesh: (_) => null,
        );
        return scene.faces.where((f) => f.depth == -9000.0).length;
      }

      expect(countEveningHalos(), 1);
      ctrl.toggle3DLightForSwitch(sw1);
      expect(doc.lightGroupFilterActive, isTrue);
      expect(doc.activeLightGroupIds, isEmpty);
      expect(countEveningHalos(), 0);

      ctrl.toggle3DLightForSwitch(sw1);
      expect(doc.activeLightGroupIds, {'lt-1'});
      expect(countEveningHalos(), 1);

      // Unlinked switch controlling 2 'ГР-1' lights without affecting 'ГР-2'
      final swGroup = ElectricalItem(
        id: 'sw-grp',
        name: 'Выкл группы',
        type: ElectricalType.switchItem,
        subType: 'switch_1',
        position: const Vec2(150, 0),
        circuitGroupId: 'ГР-1',
      );
      final lt1b = ElectricalItem(
        id: 'lt-1b',
        name: 'Свет 1б',
        type: ElectricalType.light,
        subType: 'spot',
        position: const Vec2(250, 150),
        circuitGroupId: 'ГР-1',
      );
      final lt2 = ElectricalItem(
        id: 'lt-2',
        name: 'Свет ГР-2',
        type: ElectricalType.light,
        subType: 'spot',
        position: const Vec2(300, 150),
        circuitGroupId: 'ГР-2',
      );
      doc.electricalItems.addAll([swGroup, lt1b, lt2]);
      doc.lightGroupFilterActive = false;
      doc.activeLightGroupIds.clear();
      expect(countEveningHalos(), 3);

      ctrl.toggle3DLightForSwitch(swGroup);
      expect(doc.activeLightGroupIds, {'lt-2'});
      expect(countEveningHalos(), 1);

      ctrl.toggle3DLightForSwitch(swGroup);
      expect(doc.activeLightGroupIds, {'lt-1', 'lt-1b', 'lt-2'});
      expect(countEveningHalos(), 3);
    });

    test('CHAL-M6-02: Walkthrough collision honors RenovationPhaseFilter for walls and doors', () {
      final doc = ProjectDocument(
        renovationPhaseFilter: RenovationPhaseFilter.beforeExisting,
      );
      final wExisting = Wall(
        const Vec2(200, 0),
        const Vec2(200, 400),
        status: RenovationStatus.existing,
      );
      final dNewBuild = WallOpening(
        type: OpeningType.door,
        subtypeName: 'door_single',
        position: const Vec2(200, 200),
        widthMeters: 1.0,
        rotation: 90,
        hostWallId: wExisting.id,
        status: RenovationStatus.newBuild,
      );
      final wDemo = Wall(
        const Vec2(300, 0),
        const Vec2(300, 400),
        status: RenovationStatus.demolish,
      );
      final wNew = Wall(
        const Vec2(350, 0),
        const Vec2(350, 400),
        status: RenovationStatus.newBuild,
      );
      doc.walls.addAll([wExisting, wDemo, wNew]);
      doc.openings.add(dNewBuild);

      final vp = ViewportStore();
      vp.enterWalkthrough(doc);
      vp.walkthroughYaw = 0.0;

      // In beforeExisting: demolish wall is visible -> blocks!
      vp.walkthroughEyeCm = const Vec3(260, 200, 165);
      vp.moveWalkthrough(75.0, 0.0, doc);
      expect(vp.walkthroughEyeCm.x, lessThan(300.0));

      // In beforeExisting: newBuild wall is hidden -> pass-through!
      vp.walkthroughEyeCm = const Vec3(320, 200, 165);
      vp.moveWalkthrough(70.0, 0.0, doc);
      expect(vp.walkthroughEyeCm.x, greaterThan(350.0));

      // In beforeExisting: newBuild door on existing wall is hidden -> solid wall blocks!
      vp.walkthroughEyeCm = const Vec3(170, 200, 165);
      vp.moveWalkthrough(60.0, 0.0, doc);
      expect(vp.walkthroughEyeCm.x, lessThan(200.0));

      // In afterFinal: demolish wall allows pass-through, newBuild wall blocks!
      doc.renovationPhaseFilter = RenovationPhaseFilter.afterFinal;
      vp.walkthroughEyeCm = const Vec3(260, 200, 165);
      vp.moveWalkthrough(70.0, 0.0, doc);
      expect(vp.walkthroughEyeCm.x, greaterThan(300.0));

      vp.walkthroughEyeCm = const Vec3(320, 200, 165);
      vp.moveWalkthrough(70.0, 0.0, doc);
      expect(vp.walkthroughEyeCm.x, lessThan(350.0));
    });

    test('Rev Finding 1: Bundled offline Three.js WebGL bridge contains real WebGLRenderer & zero getContext(2d)', () {
      final threeFile = File('assets/web3d/three.min.js');
      expect(threeFile.existsSync(), isTrue);
      expect(File('pubspec.yaml').readAsStringSync(), contains('assets/web3d/'));

      final doc = ProjectDocument(northAngleDeg: 30, sunTimeHours: 21.0);
      doc.walls.add(Wall(const Vec2(0, 0), const Vec2(400, 0)));
      doc.openings.add(
        WallOpening(
          type: OpeningType.door,
          subtypeName: 'door_single',
          position: const Vec2(150, 0),
          widthMeters: 0.9,
          hostWallId: doc.walls.single.id,
        ),
      );
      doc.objects.add(
        InteriorObject(
          category: 'Мебель',
          name: 'Диван',
          position: const Vec2(200, 200),
          widthMeters: 2.0,
          depthMeters: 0.9,
          heightMeters: 0.8,
          rotationDeg: 45.0,
        ),
      );

      final threeHtml = WebGlSceneHtmlBuilder.buildHtml(
        doc,
        yaw: 0.25,
        pitch: 0.05,
        zoom: 1.0,
        isWalkthrough: true,
        walkthroughEyeCm: const Vec3(100, 120, 165),
        threeJsSource: threeFile.readAsStringSync(),
      );
      expect(threeHtml, contains('THREE.WebGLRenderer'));
      expect(threeHtml, contains('THREE.PerspectiveCamera'));
      expect(threeHtml, contains('"rotDeg":45.0'));
      expect(threeHtml, contains('"isWalkthrough":true'));
      expect(threeHtml, contains('"openings":['));
      expect(threeHtml.contains("getContext('2d')"), isFalse);
      expect(threeHtml.contains('<script src='), isFalse);
    });

    test('Rev Finding 6: Walkthrough near-plane clipping guards arc walls, columns & OBJ meshes', () {
      final doc = ProjectDocument();
      doc.walls.add(
        Wall(
          const Vec2(100, 0),
          const Vec2(100, 300),
          bulgeFactor: 0.3,
        ),
      );
      doc.constructiveElements.add(
        ConstructiveElement(
          kind: ConstructiveKind.columnCircle,
          position: const Vec2(100, 150),
          widthCm: 40,
          depthCm: 40,
        ),
      );
      doc.zones.add(
        RoomZone(
          name: 'Холл',
          colorArgb: 0xFF38BDF8,
          polygon: const [
            Vec2(0, 0),
            Vec2(300, 0),
            Vec2(300, 300),
            Vec2(0, 300),
          ],
        ),
      );
      doc.objects.add(
        InteriorObject(
          category: 'Мебель',
          name: 'Стеллаж',
          position: const Vec2(102, 100),
          widthMeters: 1.2,
          depthMeters: 0.5,
          heightMeters: 2.0,
          model3dPath: 'assets/models/bedroom/Factoria_stellazh_1s_3ddd.obj',
        ),
      );

      final unitBoxMesh = Parsed3DMesh(
        vertices: const [
          Vec3(-0.5, -0.5, 0),
          Vec3(0.5, -0.5, 0),
          Vec3(0.5, 0.5, 0),
          Vec3(-0.5, 0.5, 0),
          Vec3(0, 0, 1),
        ],
        faces: const [
          (0, 1, 4),
          (1, 2, 4),
          (2, 3, 4),
          (3, 0, 4),
        ],
      );

      final cam = Camera3D.walkthrough(
        size: const Size(1280, 720),
        eyePosCm: const Vec3(99, 100, 165),
        yaw: 0.0,
        pitch: 0.0,
      );
      final cache = Scene3DCache();
      addTearDown(cache.dispose);
      final scene = Scene3DBuilder.buildScene(
        doc: doc,
        camera: cam,
        cache: cache,
        wallViewMode: WallViewMode3D.fullWalls,
        effectiveDocWallHeightM: 2.7,
        selectedWall: null,
        selectedWallSide: null,
        selectedObjectId: null,
        selectedOpeningId: null,
        selectedElectricalId: null,
        resolveImage: (_) => null,
        resolveMesh: (_) => unitBoxMesh,
      );
      expect(scene.faces, isNotEmpty);
      for (final f in scene.faces) {
        for (final pt in f.screenPoints) {
          expect(pt.dx.isFinite, isTrue);
          expect(pt.dy.isFinite, isTrue);
        }
      }

      final hit = Scene3DHitTester.hitTest(
        const Offset(640, 360),
        doc: doc,
        camera: cam,
        wallViewMode: WallViewMode3D.fullWalls,
        effectiveDocWallHeightM: 2.7,
      );
      expect(hit, isA<HitResult3D?>());
    });
  });
}
