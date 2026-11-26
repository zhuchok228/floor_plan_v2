import 'dart:io';
import 'dart:ui' show Offset, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/app/viewport_store.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/commands/document_commands.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/domain/presets/style_moodboards.dart';
import 'package:floor_plan/engine/render_3d/camera_3d.dart';
import 'package:floor_plan/engine/render_3d/mesh_3d.dart' show Vec3;
import 'package:floor_plan/engine/render_3d/scene_builder_3d.dart';
import 'package:floor_plan/engine/render_3d/webgl_scene_html_builder.dart';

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
      expect(html.contains('https://'), isFalse);
      expect(html.contains('http://'), isFalse);
    });
  });
}
