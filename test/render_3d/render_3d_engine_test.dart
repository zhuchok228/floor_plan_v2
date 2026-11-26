import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:floor_plan/app/document_store.dart';
import 'package:floor_plan/app/selection_store.dart';
import 'package:floor_plan/app/ui_chrome_store.dart';
import 'package:floor_plan/app/viewport_store.dart';
import 'package:floor_plan/core/geometry/electrical_snap.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/tile_layout_config.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_layer.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/engine/render_3d/camera_3d.dart';
import 'package:floor_plan/engine/render_3d/isometric_3d_painter.dart';
import 'package:floor_plan/engine/render_3d/mesh_3d.dart';
import 'package:floor_plan/engine/render_3d/scene_3d_hit_tester.dart';
import 'package:floor_plan/engine/render_3d/scene_builder_3d.dart';
import 'package:floor_plan/engine/render_3d/view_cube_3d.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ProjectDocument _build3DTestDoc() {
  final doc = ProjectDocument();
  final w1 = Wall(
    const Vec2(0, 0),
    const Vec2(400, 0),
    thicknessCm: 20,
    layersSideA: [
      WallLayer(id: 'la', name: 'Штукатурка', thicknessMm: 20, enabled: true),
    ],
    layersSideB: [
      WallLayer(id: 'lb', name: 'Плитка', thicknessMm: 10, enabled: true),
    ],
  );
  final w2 = Wall(
    const Vec2(400, 0),
    const Vec2(400, 300),
    thicknessCm: 20,
  );
  final w3 = Wall(
    const Vec2(400, 300),
    const Vec2(0, 300),
    thicknessCm: 20,
  );
  final w4 = Wall(
    const Vec2(0, 300),
    const Vec2(0, 0),
    thicknessCm: 20,
  );
  doc.walls.addAll([w1, w2, w3, w4]);

  doc.openings.add(
    WallOpening(
      hostWallId: w2.id,
      tAlongWall: 0.5,
      type: OpeningType.door,
      subtypeName: 'Дверь 90',
      position: const Vec2(400, 150),
      rotation: math.pi / 2,
      widthMeters: 0.9,
      heightMeters: 2.1,
    ),
  );

  doc.objects.add(
    InteriorObject(
      category: 'Стеллаж',
      name: 'Стеллаж',
      position: const Vec2(120, 150),
      widthMeters: 1.0,
      depthMeters: 0.5,
      heightMeters: 1.8,
      model3dPath: 'assets/models/test_rack.obj',
    ),
  );

  doc.electricalItems.add(
    ElectricalItem(
      hostWallId: w1.id,
      tAlongWall: 0.5,
      sideSign: 1,
      name: 'Розетка',
      type: ElectricalType.socket,
      subType: 'Одинарная',
      position: const Vec2(200, 21),
      heightFromFloorMm: 900,
    ),
  );

  doc.zones.add(
    RoomZone(
      id: 'z1',
      name: 'Комната',
      polygon: const [
        Vec2(12, 12),
        Vec2(388, 12),
        Vec2(388, 288),
        Vec2(12, 288),
      ],
      holes: const [
        [
          Vec2(260, 180),
          Vec2(310, 180),
          Vec2(310, 230),
          Vec2(260, 230),
        ],
      ],
      colorArgb: 0xFF38BDF8,
      tileConfig: TileLayoutConfig(
        tileWidthMm: 600,
        tileHeightMm: 600,
        jointWidthMm: 2,
      ),
    ),
  );

  return doc;
}

Parsed3DMesh _buildSyntheticBoxMesh() {
  return Parsed3DMesh(
    vertices: const [
      Vec3(-0.5, -0.5, 0.0),
      Vec3(0.5, -0.5, 0.0),
      Vec3(0.5, 0.5, 0.0),
      Vec3(-0.5, -0.5, 1.0),
      Vec3(0.5, -0.5, 1.0),
      Vec3(0.5, 0.5, 1.0),
    ],
    faces: const [
      (0, 1, 2),
      (3, 4, 5),
      (0, 1, 4),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase-1 3D Engine (BUG-28 Overhaul)', () {
    test(
      'selected wall highlight renders on top (avgDepth + 0.05) and retains sourceWall on base faces',
      () {
        final doc = _build3DTestDoc();
        final selectedWall = doc.walls.first; // Has Side A + Side B layers (23cm total)
        final bounds = Camera3D.computeSceneBounds(doc);
        final pivot = Offset(
          (bounds.minX + bounds.maxX) * 0.5,
          (bounds.minY + bounds.maxY) * 0.5,
        );
        final camera = Camera3D.fromViewport(
          size: const Size(1280, 720),
          yaw: -0.65,
          pitch: 0.72,
          zoom: 1.0,
          pan: Offset.zero,
          pivot: pivot,
        );
        final cache = Scene3DCache()..ensureUpdated(doc, 1);

        final scene = Scene3DBuilder.buildScene(
          doc: doc,
          camera: camera,
          cache: cache,
          wallViewMode: WallViewMode3D.fullWalls,
          effectiveDocWallHeightM: 2.7,
          selectedWall: selectedWall,
          selectedWallSide: 1,
          selectedObjectId: null,
          selectedOpeningId: null,
          selectedElectricalId: null,
          resolveImage: (_) => null,
          resolveMesh: (_) => _buildSyntheticBoxMesh(),
        );

        final selectedBaseFaces = scene.faces
            .where((f) => f.sourceWall?.id == selectedWall.id && !f.isSelectionHighlight)
            .toList();
        final highlightFaces =
            scene.faces.where((f) => f.isSelectionHighlight).toList();

        expect(selectedBaseFaces, isNotEmpty);
        expect(highlightFaces, isNotEmpty);

        // Every yellow selection highlight must have sourceWall kept and depth >= max base depth
        final maxBaseDepth =
            selectedBaseFaces.map((f) => f.depth).reduce(math.max);
        final maxHighlightDepth =
            highlightFaces.map((f) => f.depth).reduce(math.max);
        expect(maxHighlightDepth, greaterThan(maxBaseDepth));
        expect(
          highlightFaces.every((f) => f.sourceWall?.id == selectedWall.id),
          isTrue,
        );

        // Mesh item uses ui.Vertices batching
        expect(scene.meshes, hasLength(1));
        expect(scene.meshes.first.vertices, isA<ui.Vertices>());
      },
    );

    test(
      'buildMergedWallSpans cleanly merges overlapping and stacked wall openings',
      () {
        final wall = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 15);
        final op1 = WallOpening(
          hostWallId: wall.id,
          tAlongWall: 0.4,
          type: OpeningType.window,
          subtypeName: 'Окно 1',
          position: const Vec2(160, 0),
          widthMeters: 1.0,
          heightMeters: 1.4,
          sillHeightMeters: 0.9,
        );
        final op2 = WallOpening(
          hostWallId: wall.id,
          tAlongWall: 0.5,
          type: OpeningType.window,
          subtypeName: 'Окно 2 (пересечение)',
          position: const Vec2(200, 0),
          widthMeters: 1.0,
          heightMeters: 1.4,
          sillHeightMeters: 0.9,
        );

        final spans = Scene3DBuilder.buildMergedWallSpans(wall, [op1, op2], 270.0);
        expect(spans, isNotEmpty);
        for (final s in spans) {
          expect(s.eDist, greaterThan(s.sDist));
          expect(s.zTop, greaterThan(s.zBottom));
        }
        // Merged horizontal cutout [110..250]: no vertical span crosses inside z=[90..230] there
        final middleBottom = spans.where(
          (s) => s.sDist >= 109.0 && s.eDist <= 251.0 && s.zTop <= 91.0,
        );
        final middleTop = spans.where(
          (s) => s.sDist >= 109.0 && s.eDist <= 251.0 && s.zBottom >= 229.0,
        );
        final middleVoidConflict = spans.where(
          (s) =>
              s.sDist >= 111.0 &&
              s.eDist <= 249.0 &&
              s.zBottom < 229.0 &&
              s.zTop > 91.0,
        );
        expect(middleBottom, isNotEmpty);
        expect(middleTop, isNotEmpty);
        expect(middleVoidConflict, isEmpty);
      },
    );

    test(
      'Isometric3DPlanPainter caches TileCalculationReport across 20 camera frames and uses drawVertices',
      () {
        final doc = _build3DTestDoc();
        final docStore = DocumentStore()..replaceDocument(doc);
        final vpStore = ViewportStore();
        final selStore = SelectionStore();
        final uiStore = UiChromeStore();
        final sceneCache = Scene3DCache();
        final boxMesh = _buildSyntheticBoxMesh();

        final painter = Isometric3DPlanPainter(
          docStore: docStore,
          viewportStore: vpStore,
          selectionStore: selStore,
          uiStore: uiStore,
          wallRiseAnimation: const AlwaysStoppedAnimation(1.0),
          sceneCache: sceneCache,
          resolveImage: (_) => null,
          resolveMesh: (_) => boxMesh,
          repaintListenable: Listenable.merge([docStore, vpStore, selStore, uiStore]),
        );

        for (int i = 0; i < 20; i++) {
          vpStore.orbit3DBy(const Offset(6.0, 2.0));
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          painter.paint(canvas, const Size(1280, 720));
          final pic = recorder.endRecording();
          pic.dispose();
        }

        // TileCalculationReport computed ONCE during ensureUpdated, zero times on 19 orbit repaints!
        expect(sceneCache.tileCalculateCount, equals(1));
        expect(sceneCache.floorTileReports['z1'], isNotNull);

        sceneCache.dispose();
        docStore.dispose();
        vpStore.dispose();
        selStore.dispose();
        uiStore.dispose();
      },
    );

    test(
      'Scene3DHitTester picks electrical, opening, furniture, selected wall re-tap, and zone purely',
      () {
        final doc = _build3DTestDoc();
        final bounds = Camera3D.computeSceneBounds(doc);
        final pivot = Offset(
          (bounds.minX + bounds.maxX) * 0.5,
          (bounds.minY + bounds.maxY) * 0.5,
        );
        final camera = Camera3D.fromViewport(
          size: const Size(1280, 720),
          yaw: -0.65,
          pitch: 0.72,
          zoom: 1.0,
          pan: Offset.zero,
          pivot: pivot,
        );

        // 1. Tap center of furniture object (120, 150, z=90cm)
        final objPt = camera.project(const Vec3(120, 150, 90)).$1;
        final objHit = Scene3DHitTester.hitTest(
          objPt,
          doc: doc,
          camera: camera,
          wallViewMode: WallViewMode3D.fullWalls,
          effectiveDocWallHeightM: 2.7,
        );
        expect(objHit, isNotNull);
        expect(objHit!.type, equals(HitEntity3DType.interiorObject));
        expect(objHit.id, equals(doc.objects.first.id));

        // 2. Tap on frontmost wall (w3 mid-height) -> hits w3 with valid sideSign
        final wallPt = camera.project(const Vec3(200, 300, 135)).$1;
        final wallHit = Scene3DHitTester.hitTest(
          wallPt,
          doc: doc,
          camera: camera,
          wallViewMode: WallViewMode3D.fullWalls,
          effectiveDocWallHeightM: 2.7,
        );
        expect(wallHit, isNotNull);
        expect(wallHit!.type, equals(HitEntity3DType.wall));
        expect(wallHit.id, equals(doc.walls[2].id));

        // 3. Tap electrical item center -> hits electrical item directly
        final elecPt = camera.project(const Vec3(200, 21, 90)).$1;
        final elecHit = Scene3DHitTester.hitTest(
          elecPt,
          doc: doc,
          camera: camera,
          wallViewMode: WallViewMode3D.fullWalls,
          effectiveDocWallHeightM: 2.7,
        );
        expect(elecHit, isNotNull);
        expect(elecHit!.type, equals(HitEntity3DType.electrical));
        expect(elecHit.id, equals(doc.electricalItems.first.id));

        // 4. Tap floor center in lowWalls mode so tall front wall doesn't occlude floor -> hits room zone
        final zonePt = camera.project(const Vec3(220, 120, 0)).$1;
        final zoneHit = Scene3DHitTester.hitTest(
          zonePt,
          doc: doc,
          camera: camera,
          wallViewMode: WallViewMode3D.lowWalls,
          effectiveDocWallHeightM: 2.7,
        );
        expect(zoneHit, isNotNull);
        expect(zoneHit!.type, equals(HitEntity3DType.zone));
        expect(zoneHit.id, equals('z1'));
      },
    );

    testWidgets(
      'CadViewCubeButton preserves tooltips and snaps 3D camera presets smoothly',
      (tester) async {
        final vpStore = ViewportStore();
        addTearDown(vpStore.dispose);
        bool is3D = false;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) => MaterialApp(
              home: Scaffold(
                body: Center(
                  child: CadViewCubeButton(
                    is3DMode: is3D,
                    isDarkTheme: true,
                    viewportStore: vpStore,
                    onToggle3D: () => setState(() => is3D = !is3D),
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.byTooltip('Переключиться в 3D вид'), findsOneWidget);
        await tester.tap(find.byTooltip('Переключиться в 3D вид'));
        await tester.pump();

        expect(is3D, isTrue);
        expect(find.byTooltip('Вернуться в 2D чертёж'), findsOneWidget);

        await tester.tap(find.text('Сверху'));
        await tester.pumpAndSettle();
        final topAngles = Camera3D.presetAngles(ViewCubePreset.top);
        expect(vpStore.cameraPitch, closeTo(topAngles.pitch, 1e-3));
        expect(vpStore.cameraYaw, closeTo(topAngles.yaw, 1e-3));

        await tester.tap(find.text('Справа'));
        await tester.pumpAndSettle();
        final rightAngles = Camera3D.presetAngles(ViewCubePreset.right);
        expect(vpStore.cameraPitch, closeTo(rightAngles.pitch, 1e-3));
        expect(vpStore.cameraYaw, closeTo(rightAngles.yaw, 1e-3));
      },
    );

    test(
      'BUG-M4-1 regression: selected L-corner highlight renders after base wall face in scene.items',
      () {
        final doc = ProjectDocument();
        final w1 = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 30);
        final w2 = Wall(const Vec2(0, 0), const Vec2(0, -400), thicknessCm: 30);
        doc.walls.addAll([w1, w2]);

        final camera = Camera3D.fromViewport(
          size: const Size(1280, 720),
          yaw: -0.65,
          pitch: 0.72,
          zoom: 1.0,
          pan: Offset.zero,
          pivot: const Offset(200, -100),
        );
        final cache = Scene3DCache()..ensureUpdated(doc, 1);

        final scene = Scene3DBuilder.buildScene(
          doc: doc,
          camera: camera,
          cache: cache,
          wallViewMode: WallViewMode3D.fullWalls,
          effectiveDocWallHeightM: 2.7,
          selectedWall: w1,
          selectedWallSide: 1,
          selectedObjectId: null,
          selectedOpeningId: null,
          selectedElectricalId: null,
          resolveImage: (_) => null,
          resolveMesh: (_) => null,
        );

        final baseIdx = scene.items.indexWhere(
          (it) =>
              it is FaceRenderItem3D &&
              it.face.sourceWall?.id == w1.id &&
              !it.face.isSelectionHighlight,
        );
        final hiIdx = scene.items.indexWhere(
          (it) =>
              it is FaceRenderItem3D &&
              it.face.sourceWall?.id == w1.id &&
              it.face.isSelectionHighlight,
        );

        expect(baseIdx, greaterThanOrEqualTo(0));
        expect(hiIdx, greaterThan(baseIdx));
        final baseFace = (scene.items[baseIdx] as FaceRenderItem3D).face;
        final hiFace = (scene.items[hiIdx] as FaceRenderItem3D).face;
        expect(hiFace.depth, greaterThan(baseFace.depth));
      },
    );

    test(
      'BUG-M4-2 regression: Scene3DHitTester picks wall-mounted socket at 3D mountPos on zoom=2.5 and thickened walls',
      () {
        final doc = ProjectDocument();
        final w = Wall(const Vec2(0, 0), const Vec2(600, 0), thicknessCm: 15);
        doc.walls.add(w);

        final snap = ElectricalSnap.snapElectricalToWall(
          const Vec2(300, 20),
          false,
          [w.toGeo()],
        );
        expect(snap.wall?.id, equals(w.id));

        final socket = ElectricalItem(
          hostWallId: snap.wall!.id,
          tAlongWall: snap.tAlongWall,
          sideSign: snap.sideSign,
          name: 'Розетка',
          type: ElectricalType.socket,
          subType: 'Одинарная',
          position: snap.pos,
          rotationDeg: snap.angleDeg,
          heightFromFloorMm: 300,
        );
        doc.electricalItems.add(socket);

        final camera = Camera3D.fromViewport(
          size: const Size(1280, 720),
          yaw: 0.0,
          pitch: 0.72,
          zoom: 2.5,
          pan: Offset.zero,
          pivot: const Offset(300, 0),
        );

        // 1. Tap exact center of rendered 3D socket box at zoom=2.5: (300, 7.5 + 1.5, 30 + 4.5)
        final renderedCenter = camera.project(const Vec3(300, 9.0, 34.5)).$1;
        final hit1 = Scene3DHitTester.hitTest(
          renderedCenter,
          doc: doc,
          camera: camera,
          wallViewMode: WallViewMode3D.fullWalls,
          effectiveDocWallHeightM: 2.7,
        );
        expect(hit1, isNotNull);
        expect(hit1!.type, equals(HitEntity3DType.electrical));
        expect(hit1.id, equals(socket.id));

        // 2. Thicken wall without re-projecting item.position -> rendered 3D box moves to y = 20 + 1.5 = 21.5
        w.thicknessCm = 40.0;
        final thickenedCenter = camera.project(const Vec3(300, 21.5, 34.5)).$1;
        final hit2 = Scene3DHitTester.hitTest(
          thickenedCenter,
          doc: doc,
          camera: camera,
          wallViewMode: WallViewMode3D.fullWalls,
          effectiveDocWallHeightM: 2.7,
        );
        expect(hit2, isNotNull);
        expect(hit2!.type, equals(HitEntity3DType.electrical));
        expect(hit2.id, equals(socket.id));
      },
    );

    test(
      'grazing-angle 3D opening hit test picks opening cleanly without eclipsing foreground socket',
      () {
        final doc = ProjectDocument();
        final w = Wall(const Vec2(0, 0), const Vec2(500, 0), thicknessCm: 20);
        doc.walls.add(w);
        final win = WallOpening(
          hostWallId: w.id,
          tAlongWall: 0.5,
          type: OpeningType.window,
          subtypeName: 'Окно 120',
          position: const Vec2(250, 0),
          widthMeters: 1.2,
          heightMeters: 1.4,
          sillHeightMeters: 0.9,
        );
        doc.openings.add(win);
        final socket = ElectricalItem(
          hostWallId: w.id,
          tAlongWall: 0.2,
          sideSign: 1,
          name: 'Розетка',
          type: ElectricalType.socket,
          subType: 'Одинарная',
          position: const Vec2(100, 18.5),
          heightFromFloorMm: 300,
        );
        doc.electricalItems.add(socket);

        final camera = Camera3D.fromViewport(
          size: const Size(1280, 720),
          yaw: 1.22,
          pitch: 0.55,
          zoom: 1.2,
          pan: Offset.zero,
          pivot: const Offset(250, 0),
        );

        // Tap near the left outer edge of the window on Side A (x=196, y=10, z=160)
        final winEdgePt = camera.project(const Vec3(196, 10, 160)).$1;
        final winHit = Scene3DHitTester.hitTest(
          winEdgePt,
          doc: doc,
          camera: camera,
          wallViewMode: WallViewMode3D.fullWalls,
          effectiveDocWallHeightM: 2.7,
        );
        expect(winHit, isNotNull);
        expect(winHit!.type, equals(HitEntity3DType.opening));
        expect(winHit.id, equals(win.id));

        // Foreground socket still beats host wall at grazing angle
        final sockPt = camera.project(const Vec3(100, 11.5, 34.5)).$1;
        final sockHit = Scene3DHitTester.hitTest(
          sockPt,
          doc: doc,
          camera: camera,
          wallViewMode: WallViewMode3D.fullWalls,
          effectiveDocWallHeightM: 2.7,
        );
        expect(sockHit, isNotNull);
        expect(sockHit!.type, equals(HitEntity3DType.electrical));
        expect(sockHit.id, equals(socket.id));
      },
    );

    test(
      'BUG-M5-14: Scene3DCache, Isometric3DPlanPainter, and Scene3DHitTester honor RenovationPhaseFilter for deductions, electrical bindings, and openings',
      () {
        final doc = ProjectDocument();
        final extWall = Wall(
          const Vec2(200, 100),
          const Vec2(400, 100),
          thicknessCm: 20,
          status: RenovationStatus.existing,
        );
        final demoWall = Wall(
          const Vec2(200, 100),
          const Vec2(200, 300),
          thicknessCm: 20,
          status: RenovationStatus.demolish,
        );
        final demoWinOnExt = WallOpening(
          hostWallId: extWall.id,
          tAlongWall: 0.5,
          type: OpeningType.window,
          subtypeName: 'Окно демонтаж',
          position: const Vec2(300, 100),
          widthMeters: 1.0,
          heightMeters: 1.4,
          sillHeightMeters: 0.9,
          status: RenovationStatus.demolish,
        );
        final socketOnDemo = ElectricalItem(
          hostWallId: demoWall.id,
          tAlongWall: 0.5,
          sideSign: 1,
          name: 'Розетка',
          type: ElectricalType.socket,
          subType: 'socket_220',
          position: const Vec2(218.5, 200),
          heightFromFloorMm: 300,
        );
        doc.walls.addAll([extWall, demoWall]);
        doc.openings.add(demoWinOnExt);
        doc.electricalItems.add(socketOnDemo);

        final docStore = DocumentStore()..replaceDocument(doc, persistNow: false);
        final vpStore = ViewportStore();
        final selStore = SelectionStore();
        final uiStore = UiChromeStore();
        final sceneCache = Scene3DCache();
        addTearDown(() {
          sceneCache.dispose();
          docStore.dispose();
          vpStore.dispose();
          selStore.dispose();
          uiStore.dispose();
        });

        final painter = Isometric3DPlanPainter(
          docStore: docStore,
          viewportStore: vpStore,
          selectionStore: selStore,
          uiStore: uiStore,
          wallRiseAnimation: const AlwaysStoppedAnimation(1.0),
          sceneCache: sceneCache,
          resolveImage: (_) => null,
          resolveMesh: (_) => null,
          repaintListenable:
              Listenable.merge([docStore, vpStore, selStore, uiStore]),
        );

        // 1. Initial phase (all): extWall has 10cm start deduction, 1.9m clearLen, socket binds to demoWall
        uiStore.setRenovationPhaseFilter(RenovationPhaseFilter.all);
        {
          final rec = ui.PictureRecorder();
          painter.paint(Canvas(rec), const Size(1280, 720));
          rec.endRecording().dispose();
        }
        expect(sceneCache.wallDeductionsById[extWall.id], equals((10.0, 0.0)));
        expect(sceneCache.wallClearLengthMById[extWall.id], closeTo(1.9, 1e-3));
        expect(
          sceneCache.electricalBindings[socketOnDemo.id]?.wall.id,
          equals(demoWall.id),
        );

        // 2. Switch uiStore to afterFinal on SAME docRevision: cache invalidates & drops demoWall
        uiStore.setRenovationPhaseFilter(RenovationPhaseFilter.afterFinal);
        {
          final rec = ui.PictureRecorder();
          painter.paint(Canvas(rec), const Size(1280, 720));
          rec.endRecording().dispose();
        }
        expect(sceneCache.wallDeductionsById[extWall.id], equals((0.0, 0.0)));
        expect(sceneCache.wallClearLengthMById[extWall.id], closeTo(2.0, 1e-3));
        expect(sceneCache.wallDeductionsById.containsKey(demoWall.id), isFalse);
        expect(
          sceneCache.electricalBindings[socketOnDemo.id]?.wall.id,
          isNot(demoWall.id),
        );

        // 3. Scene3DHitTester must NOT pick demolish window on existing wall in afterFinal (hits solid wall instead)
        final bounds = Camera3D.computeSceneBounds(doc);
        final camera = Camera3D.fromViewport(
          size: const Size(1280, 720),
          yaw: 0.0,
          pitch: 0.65,
          zoom: 1.2,
          pan: Offset.zero,
          pivot: Offset(
            (bounds.minX + bounds.maxX) * 0.5,
            (bounds.minY + bounds.maxY) * 0.5,
          ),
        );
        final winTapPt = camera.project(const Vec3(300, 110, 160)).$1;
        final hitAfter = Scene3DHitTester.hitTest(
          winTapPt,
          doc: doc,
          camera: camera,
          wallViewMode: WallViewMode3D.fullWalls,
          effectiveDocWallHeightM: 2.7,
          phaseFilter: RenovationPhaseFilter.afterFinal,
        );
        expect(hitAfter, isNotNull);
        expect(hitAfter!.type, equals(HitEntity3DType.wall));
        expect(hitAfter.id, equals(extWall.id));

        final hitBefore = Scene3DHitTester.hitTest(
          winTapPt,
          doc: doc,
          camera: camera,
          wallViewMode: WallViewMode3D.fullWalls,
          effectiveDocWallHeightM: 2.7,
          phaseFilter: RenovationPhaseFilter.beforeExisting,
        );
        expect(hitBefore, isNotNull);
        expect(hitBefore!.type, equals(HitEntity3DType.opening));
        expect(hitBefore.id, equals(demoWinOnExt.id));
      },
    );
  });
}
