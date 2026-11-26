import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/app/app_controller.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/commands/wall_commands.dart';
import 'package:floor_plan/domain/models/dimension_line.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/snap_settings.dart';
import 'package:floor_plan/domain/models/tile_layout_config.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/engine/cad_2d/auto_pan_controller.dart';
import 'package:floor_plan/engine/cad_2d/cad_2d_canvas.dart';
import 'package:floor_plan/engine/cad_2d/cad_2d_painter.dart';
import 'package:floor_plan/engine/cad_2d/selection_hit_tester.dart';
import 'package:floor_plan/features/editor_ui/top_toolbar.dart';
import 'package:floor_plan/features/editor_ui/validation_panel.dart';
import 'package:floor_plan/main.dart';
import 'package:floor_plan/platform/platform_adapter_io.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Cad2D Render Caches & Painter', () {
    test('ui.Picture & CadDerivedGeometryCache stay warm across 50 pan/zoom repaints and invalidate on revision/theme/epoch', () {
      final ctrl = AppController();
      ctrl.docStore.execute(
        AddWallCommand(Wall(const Vec2(0, 0), const Vec2(400, 0))),
      );
      ctrl.docStore.execute(
        AddWallCommand(Wall(const Vec2(400, 0), const Vec2(400, 300))),
      );
      ctrl.docStore.execute(
        AddWallCommand(Wall(const Vec2(400, 300), const Vec2(0, 300))),
      );
      ctrl.docStore.execute(
        AddWallCommand(Wall(const Vec2(0, 300), const Vec2(0, 0))),
      );
      ctrl.docStore.document.zones.first.tileConfig = TileLayoutConfig(
        tileWidthMm: 600,
        tileHeightMm: 600,
      );
      ctrl.docStore.mutateAndBump();

      int assetEpoch = 1;
      final cache = Cad2DRenderCache();
      final painter = Cad2DPainter(
        documentStore: ctrl.docStore,
        viewportStore: ctrl.viewportStore,
        selectionStore: ctrl.selectionStore,
        uiChromeStore: ctrl.uiStore,
        assetListenable: ctrl.assetCatalog,
        resolveImage: (_) => null,
        assetEpochProvider: () => assetEpoch,
        renderCache: cache,
      );

      // Paint 50 frames while panning and zooming
      for (int i = 0; i < 50; i++) {
        ctrl.viewportStore.pan2DBy(const Offset(5, 3));
        ctrl.viewportStore.set2DTransform(
          offset: ctrl.viewportStore.canvasOffset,
          scale: 0.7 + (i % 5) * 0.1,
        );
        final rec = ui.PictureRecorder();
        final canvas = Canvas(rec);
        painter.paint(canvas, const Size(1280, 720));
        rec.endRecording().dispose();
      }

      expect(cache.staticPictureRecordCount, 1);
      expect(cache.derivedCache.recomputeCount, 1);
      expect(cache.derivedCache.tileCalculateCount, 1);

      // Invalidate on theme toggle
      ctrl.uiStore.toggleDarkTheme();
      {
        final rec = ui.PictureRecorder();
        painter.paint(Canvas(rec), const Size(1280, 720));
        rec.endRecording().dispose();
      }
      expect(cache.staticPictureRecordCount, 2);
      expect(cache.derivedCache.recomputeCount, 1);

      // Invalidate on assetEpoch change
      assetEpoch = 2;
      {
        final rec = ui.PictureRecorder();
        painter.paint(Canvas(rec), const Size(1280, 720));
        rec.endRecording().dispose();
      }
      expect(cache.staticPictureRecordCount, 3);

      // Invalidate derived + picture on document revision bump
      ctrl.docStore.execute(
        AddWallCommand(Wall(const Vec2(200, 0), const Vec2(200, 300))),
      );
      {
        final rec = ui.PictureRecorder();
        painter.paint(Canvas(rec), const Size(1280, 720));
        rec.endRecording().dispose();
      }
      expect(cache.staticPictureRecordCount, 4);
      expect(cache.derivedCache.recomputeCount, 2);

      // shouldRepaint checks references & store revisions accurately
      final sameFramePainterA = Cad2DPainter(
        documentStore: ctrl.docStore,
        viewportStore: ctrl.viewportStore,
        selectionStore: ctrl.selectionStore,
        uiChromeStore: ctrl.uiStore,
        assetListenable: ctrl.assetCatalog,
        resolveImage: (_) => null,
        assetEpochProvider: () => assetEpoch,
        renderCache: cache,
      );
      final sameFramePainterB = Cad2DPainter(
        documentStore: ctrl.docStore,
        viewportStore: ctrl.viewportStore,
        selectionStore: ctrl.selectionStore,
        uiChromeStore: ctrl.uiStore,
        assetListenable: ctrl.assetCatalog,
        resolveImage: (_) => null,
        assetEpochProvider: () => assetEpoch,
        renderCache: cache,
      );
      expect(sameFramePainterA.shouldRepaint(sameFramePainterB), isFalse);

      cache.dispose();
      ctrl.dispose();
    });

    test('CadTextPainterCache quantizes scale bucket and enforces LRU eviction without leaking', () {
      expect(CadTextPainterCache.quantizeScale(0.84), closeTo(0.85, 0.001));
      expect(CadTextPainterCache.quantizeScale(0.1), 0.5);
      expect(CadTextPainterCache.quantizeScale(5.0), 2.0);

      final textCache = CadTextPainterCache(maxEntries: 5);
      for (int i = 0; i < 8; i++) {
        textCache.getOrLayout(
          text: 'Wall $i',
          fontSize: 12.0,
          colorArgb: 0xFFFFFFFF,
        );
      }
      expect(textCache.length, 5);
      textCache.dispose();
      expect(textCache.length, 0);
    });

    test('mosaic tile zones (>2000 tiles) render via viewport culling without failing or exploding', () {
      final ctrl = AppController();
      final doc = ctrl.docStore.document;
      doc.zones.add(
        RoomZone(
          name: 'Большой зал',
          colorArgb: 0xFF34D399,
          polygon: const [
            Vec2(0, 0),
            Vec2(600, 0),
            Vec2(600, 600),
            Vec2(0, 600),
          ],
          tileConfig: TileLayoutConfig(
            tileWidthMm: 50,
            tileHeightMm: 50,
            jointWidthMm: 1.5,
            tileMaterial: TileMaterialType.mosaic,
            showTileNumbers: true,
          ),
        ),
      );
      ctrl.docStore.mutateAndBump();

      final cache = Cad2DRenderCache();
      final painter = Cad2DPainter(
        documentStore: ctrl.docStore,
        viewportStore: ctrl.viewportStore,
        selectionStore: ctrl.selectionStore,
        uiChromeStore: ctrl.uiStore,
        assetListenable: ctrl.assetCatalog,
        resolveImage: (_) => null,
        assetEpochProvider: () => 0,
        renderCache: cache,
      );

      final rec = ui.PictureRecorder();
      painter.paint(Canvas(rec), const Size(1280, 720));
      rec.endRecording().dispose();

      final report = cache.derivedCache.zoneTileReports[doc.zones.single.id]?.report;
      expect(report, isNotNull);
      expect(report!.totalCalculatedTiles, greaterThan(10000));

      cache.dispose();
      ctrl.dispose();
    });
  });

  group('SelectionHitTester & AutoPanController (Direct Unit Tests)', () {
    test('SelectionHitTester gates dimension badges by showDimensionsLayer (BUG-26)', () {
      final doc = ProjectDocument();
      final wall = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 15);
      final dim = CustomDimensionLine(
        const Vec2(0, 80),
        const Vec2(200, 80),
      );
      final socket = ElectricalItem(
        type: ElectricalType.socket,
        subType: 'socket_220',
        name: 'Розетка',
        position: const Vec2(100, 20),
        hostWallId: wall.id,
        tAlongWall: 0.25,
        sideSign: 1,
      );
      doc.walls.add(wall);
      doc.customDimensions.add(dim);
      doc.electricalItems.add(socket);

      final derived = CadDerivedGeometryCache()..ensureUpdated(doc, 1);

      // When showDimensionsLayer == true: midpoint hits wall dimension badge, dim hits CustomDimension
      doc.layerSettings.showDimensionsLayer = true;
      final wallMidHitOn = SelectionHitTester.hitTestTap(
        worldPos: const Offset(200, 0),
        canvasScale: 1.0,
        doc: doc,
        derivedCache: derived,
      );
      expect(wallMidHitOn, isA<HitWallDimensionBadge>());

      final dimHitOn = SelectionHitTester.hitTestTap(
        worldPos: const Offset(100, 80),
        canvasScale: 1.0,
        doc: doc,
        derivedCache: derived,
      );
      expect(dimHitOn, isA<HitCustomDimension>());

      // Socket badge center
      final base = derived.electricalWallBindingsBase[socket.id]!;
      final socketBadgeHitOn = SelectionHitTester.hitTestTap(
        worldPos: Offset(
          (base.wall.start.x + base.proj.x) / 2.0,
          base.proj.y + base.roomDir.y * (base.wall.halfSideACm + 8.5 + 18.0),
        ),
        canvasScale: 1.0,
        doc: doc,
        derivedCache: derived,
      );
      expect(socketBadgeHitOn, isA<HitElectricalDistanceBadge>());

      // When showDimensionsLayer == false: wall midpoint falls through to HitWallBody,
      // custom dimension & socket badge do NOT intercept taps
      doc.layerSettings.showDimensionsLayer = false;
      final wallMidHitOff = SelectionHitTester.hitTestTap(
        worldPos: const Offset(200, 0),
        canvasScale: 1.0,
        doc: doc,
        derivedCache: derived,
      );
      expect(wallMidHitOff, isA<HitWallBody>());

      final dimHitOff = SelectionHitTester.hitTestTap(
        worldPos: const Offset(100, 80),
        canvasScale: 1.0,
        doc: doc,
        derivedCache: derived,
      );
      expect(dimHitOff, isA<HitEmptyCanvas>());

      final socketBadgeHitOff = SelectionHitTester.hitTestTap(
        worldPos: Offset(
          (base.wall.start.x + base.proj.x) / 2.0,
          base.proj.y + base.roomDir.y * (base.wall.halfSideACm + 8.5 + 18.0),
        ),
        canvasScale: 1.0,
        doc: doc,
        derivedCache: derived,
      );
      expect(socketBadgeHitOff, isNot(isA<HitElectricalDistanceBadge>()));
    });

    test('SelectionHitTester.computeMarqueeSelection enforces directional LTR vs RTL rules', () {
      final doc = ProjectDocument();
      final wall = Wall(const Vec2(50, 50), const Vec2(250, 50), thicknessCm: 15);
      final opening = WallOpening(
        type: OpeningType.door,
        subtypeName: 'Дверь',
        position: const Vec2(150, 50),
        widthMeters: 0.80,
        heightMeters: 2.00,
        hostWallId: wall.id,
      );
      final obj = InteriorObject(
        category: 'Мебель',
        name: 'Стол',
        position: const Vec2(150, 150),
        widthMeters: 1.0,
        depthMeters: 0.6,
      );
      final elec = ElectricalItem(
        type: ElectricalType.socket,
        subType: 's1',
        name: 'Розетка',
        position: const Vec2(120, 120),
      );
      final dim = CustomDimensionLine(
        const Vec2(80, 180),
        const Vec2(200, 180),
      );
      doc.walls.add(wall);
      doc.openings.add(opening);
      doc.objects.add(obj);
      doc.electricalItems.add(elec);
      doc.customDimensions.add(dim);

      const marquee = Rect.fromLTRB(0, 0, 300, 250);

      // Left-to-Right selects ALL entity types
      final ltr = SelectionHitTester.computeMarqueeSelection(
        marqueeWorld: marquee,
        isLeftToRight: true,
        canvasScale: 1.0,
        doc: doc,
      );
      expect(ltr.wallIds, contains(wall.id));
      expect(ltr.openingIds, contains(opening.id));
      expect(ltr.objectIds, contains(obj.id));
      expect(ltr.electricalIds, contains(elec.id));
      expect(ltr.dimensionIds, contains(dim.id));

      // Right-to-Left selects ONLY furniture, electrical, and dimensions (NOT walls or openings)
      final rtl = SelectionHitTester.computeMarqueeSelection(
        marqueeWorld: marquee,
        isLeftToRight: false,
        canvasScale: 1.0,
        doc: doc,
      );
      expect(rtl.wallIds, isEmpty);
      expect(rtl.openingIds, isEmpty);
      expect(rtl.objectIds, contains(obj.id));
      expect(rtl.electricalIds, contains(elec.id));
      expect(rtl.dimensionIds, contains(dim.id));
    });

    test('AutoPanController computes edge margin pan deltas, no-ops at center, and cancels cleanly on stop/dispose', () async {
      final ctrl = AutoPanController();
      const vpSize = Size(1200, 800);

      expect(ctrl.computeDeltaForPosition(const Offset(600, 400), vpSize), Offset.zero);
      expect(ctrl.computeDeltaForPosition(const Offset(10, 400), Size.zero), Offset.zero);

      final leftDelta = ctrl.computeDeltaForPosition(const Offset(10, 400), vpSize);
      expect(leftDelta.dx, greaterThan(0));
      expect(leftDelta.dy, 0);

      final rightDelta = ctrl.computeDeltaForPosition(const Offset(1190, 400), vpSize);
      expect(rightDelta.dx, lessThan(0));
      expect(rightDelta.dy, 0);

      final topDelta = ctrl.computeDeltaForPosition(const Offset(600, 80), vpSize);
      expect(topDelta.dy, greaterThan(0));

      final bottomDelta = ctrl.computeDeltaForPosition(const Offset(600, 790), vpSize);
      expect(bottomDelta.dy, lessThan(0));

      int ticks = 0;
      Offset? lastDelta;
      ctrl.startOrUpdate(const Offset(10, 400), vpSize, (_, delta) {
        ticks++;
        lastDelta = delta;
      });
      expect(ctrl.isActive, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 55));
      expect(ticks, greaterThanOrEqualTo(1));
      expect(lastDelta, isNotNull);
      expect(lastDelta!.dx, greaterThan(0));

      ctrl.stop();
      expect(ctrl.isActive, isFalse);
      final ticksAfterStop = ticks;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(ticks, ticksAfterStop);

      ctrl.startOrUpdate(const Offset(10, 400), vpSize, (_, _) {});
      expect(ctrl.isActive, isTrue);
      ctrl.dispose();
      expect(ctrl.isActive, isFalse);
    });
  });

  group('BUG-26 Layer Visibility Repaint Widget Regression', () {
    setUpAll(() async {
      final fontLoader = FontLoader('NotoSans')
        ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
        ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
      await fontLoader.load();

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => null,
      );
    });

    tearDownAll(() {
      PlatformAdapterImpl.clearMemoryStorageForTest();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        null,
      );
    });

    setUp(() {
      isDarkThemeNotifier.value = true;
      PlatformAdapterImpl.storageDirOverrideForTest = null;
      PlatformAdapterImpl.clearMemoryStorageForTest();
    });

    Cad2DPainter findCurrentPainter(WidgetTester tester) {
      final cp = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(Cad2DCanvas),
          matching: find.byType(CustomPaint),
        ),
      );
      return cp.painter! as Cad2DPainter;
    }

    testWidgets(
      'toggling layer switches in Filter flyout triggers Cad2DPainter.shouldRepaint and invalidates static picture cache',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const FloorPlanApp());
        await tester.runAsync(() async {
          for (int i = 0; i < 160; i++) {
            if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump();
          }
        });
        await tester.pumpAndSettle();

        // Draw a wall so document content exists
        final g = await tester.startGesture(const Offset(450, 350));
        await tester.pump(const Duration(milliseconds: 20));
        await g.moveTo(const Offset(700, 350));
        await tester.pump(const Duration(milliseconds: 20));
        await g.up();
        await tester.pump();

        // Open Filter flyout
        await tester.tap(
          find.byTooltip('Фильтры и видимость слоёв (мебель, электрика, размеры)'),
        );
        await tester.pump();

        // 1. Toggle 'Размеры стен и выноски'
        final beforeDimPainter = findCurrentPainter(tester);
        final revBeforeDim = beforeDimPainter.documentStore.revision;
        await tester.tap(find.textContaining('Размеры стен и выноски'));
        await tester.pump();
        final afterDimPainter = findCurrentPainter(tester);
        expect(afterDimPainter.shouldRepaint(beforeDimPainter), isTrue);
        expect(afterDimPainter.documentStore.revision, greaterThan(revBeforeDim));

        // 2. Toggle 'Зоны и площади комнат' -> invalidates staticPictureRecordCount
        final staticRecordsBeforeZone =
            afterDimPainter.renderCache.staticPictureRecordCount;
        await tester.tap(find.textContaining('Зоны и площади комнат'));
        await tester.pump();
        final afterZonePainter = findCurrentPainter(tester);
        expect(afterZonePainter.shouldRepaint(afterDimPainter), isTrue);
        expect(
          afterZonePainter.renderCache.staticPictureRecordCount,
          greaterThan(staticRecordsBeforeZone),
        );

        // 3. Toggle 'Мебель и декор' -> invalidates staticPictureRecordCount
        final staticRecordsBeforeFurn =
            afterZonePainter.renderCache.staticPictureRecordCount;
        await tester.tap(find.textContaining('Мебель и декор'));
        await tester.pump();
        final afterFurnPainter = findCurrentPainter(tester);
        expect(afterFurnPainter.shouldRepaint(afterZonePainter), isTrue);
        expect(
          afterFurnPainter.renderCache.staticPictureRecordCount,
          greaterThan(staticRecordsBeforeFurn),
        );

        // 4. Toggle 'Координатная сетка CAD' -> triggers shouldRepaint via UiChromeStore + DocumentStore
        await tester.tap(find.textContaining('Координатная сетка CAD'));
        await tester.pump();
        final afterGridPainter = findCurrentPainter(tester);
        expect(afterGridPainter.shouldRepaint(afterFurnPainter), isTrue);

        await tester.runAsync(() async {
          await PlatformAdapterImpl.flushPendingSavesForTest();
        });
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('RenovationPhaseFilter 2D Painter Isolation (BUG-M5-9 & BUG-M5-10)', () {
    Future<int> countOpaquePixels(Cad2DPainter painter, Size size) async {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      painter.paint(canvas, size);
      final pic = rec.endRecording();
      final img = await pic.toImage(size.width.round(), size.height.round());
      final bytes = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      pic.dispose();
      img.dispose();
      final data = bytes!.buffer.asUint8List();
      int nonZeroAlpha = 0;
      for (int i = 3; i < data.length; i += 4) {
        if (data[i] != 0) nonZeroAlpha++;
      }
      return nonZeroAlpha;
    }

    test(
      'BUG-M5-9: demolished walls meeting at corner render 0 pixels (no orphan junction patch) in afterFinal and invalidate derivedCache on phase change',
      () async {
        final ctrl = AppController();
        ctrl.docStore.execute(
          AddWallCommand(
            Wall(
              const Vec2(50, 150),
              const Vec2(150, 150),
              thicknessCm: 16,
              status: RenovationStatus.demolish,
            ),
          ),
        );
        ctrl.docStore.execute(
          AddWallCommand(
            Wall(
              const Vec2(150, 150),
              const Vec2(150, 250),
              thicknessCm: 16,
              status: RenovationStatus.demolish,
            ),
          ),
        );
        ctrl.viewportStore.set2DTransform(offset: Offset.zero, scale: 1.0);
        ctrl.uiStore.showGrid = false;
        ctrl.setRenovationPhaseFilter(RenovationPhaseFilter.afterFinal);

        final cache = Cad2DRenderCache();
        final painterAfter = Cad2DPainter(
          documentStore: ctrl.docStore,
          viewportStore: ctrl.viewportStore,
          selectionStore: ctrl.selectionStore,
          uiChromeStore: ctrl.uiStore,
          assetListenable: ctrl.assetCatalog,
          resolveImage: (_) => null,
          assetEpochProvider: () => 0,
          renderCache: cache,
        );

        final pixelsAfter =
            await countOpaquePixels(painterAfter, const Size(300, 300));
        expect(pixelsAfter, 0);
        expect(cache.derivedCache.wallJunctionPatches, isEmpty);
        final recomputesBeforeToggle = cache.derivedCache.recomputeCount;

        // Switching to `all` must invalidate derivedCache and render the corner + junction patch
        ctrl.setRenovationPhaseFilter(RenovationPhaseFilter.all);
        final painterAll = Cad2DPainter(
          documentStore: ctrl.docStore,
          viewportStore: ctrl.viewportStore,
          selectionStore: ctrl.selectionStore,
          uiChromeStore: ctrl.uiStore,
          assetListenable: ctrl.assetCatalog,
          resolveImage: (_) => null,
          assetEpochProvider: () => 0,
          renderCache: cache,
        );
        final pixelsAll =
            await countOpaquePixels(painterAll, const Size(300, 300));
        expect(pixelsAll, greaterThan(0));
        expect(
          cache.derivedCache.recomputeCount,
          greaterThan(recomputesBeforeToggle),
        );
        expect(cache.derivedCache.wallJunctionPatches, isNotEmpty);

        cache.dispose();
        ctrl.dispose();
      },
    );

    test(
      'BUG-M5-10: demolished wall hosting an existing window renders 0 pixels in afterFinal (no orphan Pass 9 overlay or dimensions)',
      () async {
        final ctrl = AppController();
        final demoWall = Wall(
          const Vec2(40, 150),
          const Vec2(260, 150),
          thicknessCm: 16,
          status: RenovationStatus.demolish,
        );
        ctrl.docStore.execute(AddWallCommand(demoWall));
        ctrl.docStore.document.openings.add(
          WallOpening(
            type: OpeningType.window,
            subtypeName: 'Двухстворчатое',
            position: const Vec2(150, 150),
            widthMeters: 1.2,
            heightMeters: 1.4,
            sillHeightMeters: 0.9,
            hostWallId: demoWall.id,
            tAlongWall: 0.5,
            status: RenovationStatus.existing,
          ),
        );
        ctrl.docStore.document.layerSettings.showDimensionsLayer = true;
        ctrl.docStore.mutateAndBump();

        ctrl.viewportStore.set2DTransform(offset: Offset.zero, scale: 1.0);
        ctrl.uiStore.showGrid = false;
        ctrl.setRenovationPhaseFilter(RenovationPhaseFilter.afterFinal);

        final cache = Cad2DRenderCache();
        final painter = Cad2DPainter(
          documentStore: ctrl.docStore,
          viewportStore: ctrl.viewportStore,
          selectionStore: ctrl.selectionStore,
          uiChromeStore: ctrl.uiStore,
          assetListenable: ctrl.assetCatalog,
          resolveImage: (_) => null,
          assetEpochProvider: () => 0,
          renderCache: cache,
        );

        final pixels = await countOpaquePixels(painter, const Size(300, 300));
        expect(pixels, 0);

        cache.dispose();
        ctrl.dispose();
      },
    );

    test(
      'CadDerivedGeometryCache filters furniture clearances and electrical bindings by active RenovationPhaseFilter',
      () {
        final doc = ProjectDocument()
          ..renovationPhaseFilter = RenovationPhaseFilter.afterFinal;
        final demoWall = Wall(
          const Vec2(0, 100),
          const Vec2(400, 100),
          thicknessCm: 15,
          status: RenovationStatus.demolish,
        );
        final sofa = InteriorObject(
          category: 'Мебель',
          name: 'Диван',
          position: const Vec2(200, 200),
          widthMeters: 1.6,
          depthMeters: 0.8,
        );
        final socket = ElectricalItem(
          type: ElectricalType.socket,
          subType: 'socket_220',
          name: 'Розетка',
          position: const Vec2(180, 115),
          hostWallId: demoWall.id,
          tAlongWall: 0.45,
          sideSign: 1,
        );
        final light = ElectricalItem(
          type: ElectricalType.light,
          subType: 'spot',
          name: 'Спот',
          position: const Vec2(200, 180),
        );
        doc.walls.add(demoWall);
        doc.objects.add(sofa);
        doc.electricalItems.addAll([socket, light]);

        final derived = CadDerivedGeometryCache();
        derived.ensureUpdated(
          doc,
          1,
          phaseFilter: RenovationPhaseFilter.afterFinal,
        );
        expect(derived.furnitureClearances[sofa.id]?.topWallPt, isNull);
        expect(derived.electricalWallBindingsBase[socket.id], isNull);
        expect(derived.lightNearestWalls[light.id], isEmpty);

        // Switching to beforeExisting exposes the demolished wall
        derived.ensureUpdated(
          doc,
          1,
          phaseFilter: RenovationPhaseFilter.beforeExisting,
        );
        expect(derived.furnitureClearances[sofa.id]?.topWallPt, isNotNull);
        expect(derived.electricalWallBindingsBase[socket.id], isNotNull);
        expect(derived.lightNearestWalls[light.id], isNotEmpty);
      },
    );
  });

  group('RenovationPhaseFilter HitTest, Validation & Canvas Snapping (BUG-M5-12 & BUG-M5-13)', () {
    setUp(() {
      PlatformAdapterImpl.storageDirOverrideForTest = null;
      PlatformAdapterImpl.clearMemoryStorageForTest();
    });

    tearDown(() {
      PlatformAdapterImpl.clearMemoryStorageForTest();
    });

    test(
      'BUG-M5-12: computeMarqueeSelection skips existing openings hosted on phase-hidden walls and deleteSelection preserves them',
      () {
        final ctrl = AppController();
        addTearDown(ctrl.dispose);

        final demoWall = Wall(
          const Vec2(50, 150),
          const Vec2(250, 150),
          thicknessCm: 16,
          status: RenovationStatus.demolish,
        );
        final existingWinOnDemo = WallOpening(
          type: OpeningType.window,
          subtypeName: 'Окно',
          position: const Vec2(150, 150),
          widthMeters: 1.0,
          heightMeters: 1.4,
          sillHeightMeters: 0.9,
          hostWallId: demoWall.id,
          tAlongWall: 0.5,
          status: RenovationStatus.existing,
        );
        final newWall = Wall(
          const Vec2(50, 300),
          const Vec2(250, 300),
          thicknessCm: 16,
          status: RenovationStatus.newBuild,
        );
        final existingDoorOnNew = WallOpening(
          type: OpeningType.door,
          subtypeName: 'Дверь',
          position: const Vec2(150, 300),
          widthMeters: 0.8,
          heightMeters: 2.0,
          hostWallId: newWall.id,
          tAlongWall: 0.5,
          status: RenovationStatus.existing,
        );

        ctrl.docStore.replaceDocument(
          ProjectDocument(
            walls: [demoWall, newWall],
            openings: [existingWinOnDemo, existingDoorOnNew],
          ),
          clearHistory: true,
          persistNow: false,
        );

        // 1. afterFinal hides demoWall -> existingWinOnDemo must NOT be marquee-selected or deleted
        ctrl.setRenovationPhaseFilter(RenovationPhaseFilter.afterFinal);
        final resAfter = SelectionHitTester.computeMarqueeSelection(
          marqueeWorld: const Rect.fromLTRB(40, 100, 260, 200),
          isLeftToRight: true,
          canvasScale: 1.0,
          doc: ctrl.docStore.document,
          phaseFilter: ctrl.uiStore.renovationPhaseFilter,
        );
        expect(resAfter.wallIds, isEmpty);
        expect(resAfter.openingIds, isEmpty);

        ctrl.selectionStore.setMultiSelection(
          wallIds: resAfter.wallIds,
          openingIds: resAfter.openingIds,
        );
        ctrl.deleteSelection();
        expect(ctrl.docStore.document.openings, hasLength(2));

        // 2. beforeExisting hides newWall -> existingDoorOnNew must NOT be marquee-selected
        ctrl.setRenovationPhaseFilter(RenovationPhaseFilter.beforeExisting);
        final resBefore = SelectionHitTester.computeMarqueeSelection(
          marqueeWorld: const Rect.fromLTRB(40, 250, 260, 350),
          isLeftToRight: true,
          canvasScale: 1.0,
          doc: ctrl.docStore.document,
          phaseFilter: ctrl.uiStore.renovationPhaseFilter,
        );
        expect(resBefore.wallIds, isEmpty);
        expect(resBefore.openingIds, isEmpty);
      },
    );

    testWidgets(
      'BUG-M5-13: DocumentStore.computeValidationIssues matches CadDerivedGeometryCache across phases and updates ValidationPanel/TopToolbar',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final ctrl = AppController();
        addTearDown(ctrl.dispose);

        final demoWall = Wall(
          const Vec2(100, 100),
          const Vec2(300, 100),
          thicknessCm: 15,
          status: RenovationStatus.demolish,
        );
        final doorOnDemo = WallOpening(
          type: OpeningType.door,
          subtypeName: 'Дверь',
          position: const Vec2(200, 100),
          widthMeters: 0.9,
          heightMeters: 2.0,
          hostWallId: demoWall.id,
          tAlongWall: 0.5,
          status: RenovationStatus.existing,
        );
        final sofa = InteriorObject(
          category: 'Мебель',
          name: 'Диван',
          position: const Vec2(200, 130),
          widthMeters: 1.6,
          depthMeters: 0.6,
        );
        ctrl.docStore.replaceDocument(
          ProjectDocument(
            walls: [demoWall],
            openings: [doorOnDemo],
            objects: [sofa],
          ),
          clearHistory: true,
          persistNow: false,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  TopToolbar(controller: ctrl, onOpenTileStudio: () {}),
                  Expanded(
                    child: SingleChildScrollView(
                      child: ValidationPanel(controller: ctrl),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        final derived = CadDerivedGeometryCache();

        // Phase: all -> both report the door-furniture collision (1)
        derived.ensureUpdated(
          ctrl.docStore.document,
          ctrl.docStore.revision,
          phaseFilter: ctrl.uiStore.renovationPhaseFilter,
        );
        expect(
          ctrl.docStore
              .computeValidationIssues(
                phaseFilter: ctrl.uiStore.renovationPhaseFilter,
              )
              .map((e) => e.id)
              .toList(),
          equals(derived.validationIssues.map((e) => e.id).toList()),
        );
        expect(find.text('⚠ 1'), findsOneWidget);
        expect(find.text('Эргономика и ПУЭ (1)'), findsOneWidget);

        // Same-revision phase switch via uiStore invalidates _cachedValidationPhase
        ctrl.uiStore.setRenovationPhaseFilter(RenovationPhaseFilter.afterFinal);
        await tester.pump();
        derived.ensureUpdated(
          ctrl.docStore.document,
          ctrl.docStore.revision,
          phaseFilter: ctrl.uiStore.renovationPhaseFilter,
        );
        expect(
          ctrl.docStore.computeValidationIssues(
            phaseFilter: ctrl.uiStore.renovationPhaseFilter,
          ),
          isEmpty,
        );
        expect(derived.validationIssues, isEmpty);
        expect(find.text('✓ 0'), findsOneWidget);
        expect(find.text('Эргономика и ПУЭ (0)'), findsOneWidget);

        // Switching back to beforeExisting on same revision restores the issue
        ctrl.uiStore.setRenovationPhaseFilter(RenovationPhaseFilter.beforeExisting);
        await tester.pump();
        expect(
          ctrl.docStore.computeValidationIssues(
            phaseFilter: RenovationPhaseFilter.beforeExisting,
          ),
          hasLength(1),
        );
        expect(find.text('⚠ 1'), findsOneWidget);
      },
    );

    testWidgets(
      'Cad2DCanvas snapping, opening placement, and electrical placement/drag ignore phase-hidden walls under afterFinal',
      (tester) async {
        final ctrl = AppController();
        addTearDown(ctrl.dispose);

        final demoWall = Wall(
          const Vec2(100, 100),
          const Vec2(300, 100),
          thicknessCm: 16,
          status: RenovationStatus.demolish,
        );
        final freeSocket = ElectricalItem(
          type: ElectricalType.socket,
          subType: 'socket_220',
          name: 'Розетка',
          position: const Vec2(200, 220),
        );
        ctrl.docStore.replaceDocument(
          ProjectDocument(
            walls: [demoWall],
            electricalItems: [freeSocket],
            snapSettings: CadSnapSettings(
              snapToGrid: false,
              snapToEndpoints: true,
              snapToWallLines: true,
              snapToWallFaces: true,
              snapAlignmentLines: false,
              snapOrtho90: false,
            ),
          ),
          clearHistory: true,
          persistNow: false,
        );
        ctrl.viewportStore.set2DTransform(offset: Offset.zero, scale: 1.0);
        ctrl.setRenovationPhaseFilter(RenovationPhaseFilter.afterFinal);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 400,
                child: Cad2DCanvas(controller: ctrl),
              ),
            ),
          ),
        );
        await tester.pump();

        // 1. Electrical tap placement near hidden demoWall must NOT snap hostWallId to demoWall
        ctrl.uiStore.setSelectedTool(EditorTool.overview);
        ctrl.uiStore.setPendingElectricalPreset((
          type: ElectricalType.socket,
          subType: 'socket_220',
          name: 'Розетка 220В',
          defaultHeightMm: 300.0,
        ));
        await tester.tapAt(const Offset(180, 118));
        await tester.pump();
        expect(ctrl.docStore.document.electricalItems, hasLength(2));
        expect(ctrl.docStore.document.electricalItems.last.hostWallId, isNull);

        // 2. Dragging existing socket near hidden demoWall must NOT snap hostWallId to demoWall
        ctrl.uiStore.setSelectedTool(EditorTool.overview);
        await tester.dragFrom(const Offset(200, 220), const Offset(0, -102));
        await tester.pump();
        expect(freeSocket.hostWallId, isNull);

        // 3. Placing a door near hidden demoWall must NOT bind hostWallId to demoWall
        ctrl.uiStore.setPendingDoorPreset(
          (width: 0.8, height: 2.1, name: 'Дверь'),
          isCustom: false,
        );
        ctrl.uiStore.setSelectedTool(EditorTool.addDoor);
        await tester.tapAt(const Offset(150, 108));
        await tester.pump();
        expect(ctrl.docStore.document.openings, hasLength(1));
        expect(ctrl.docStore.document.openings.single.hostWallId, isNull);

        // 4. drawWall drag near hidden demoWall endpoint (100,100) must NOT snap start to (100,100)
        ctrl.uiStore.setSelectedTool(EditorTool.drawWall);
        await tester.dragFrom(const Offset(108, 108), const Offset(100, 0));
        await tester.pump();
        expect(ctrl.docStore.document.walls, hasLength(2));
        expect(ctrl.docStore.document.walls.last.start.x, closeTo(108.0, 0.5));
        expect(ctrl.docStore.document.walls.last.start.y, closeTo(108.0, 0.5));

        await tester.pump(const Duration(milliseconds: 400));
        await tester.runAsync(() => PlatformAdapterImpl.flushPendingSavesForTest());
      },
    );
  });
}
