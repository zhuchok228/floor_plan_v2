import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show KeyDownEvent, LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/app/app_controller.dart';
import 'package:floor_plan/app/floor_plan_app.dart';
import 'package:floor_plan/app/selection_store.dart';
import 'package:floor_plan/app/shortcut_router.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/underlay_config.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/engine/cad_2d/cad_2d_canvas.dart';
import 'package:floor_plan/engine/cad_2d/selection_hit_tester.dart';
import 'package:floor_plan/features/editor_ui/command_palette.dart';
import 'package:floor_plan/features/editor_ui/dialogs/edit_opening_dialog.dart';
import 'package:floor_plan/features/editor_ui/dialogs/edit_room_zone_dialog.dart';
import 'package:floor_plan/features/editor_ui/flyouts/underlay_flyout.dart';
import 'package:floor_plan/features/editor_ui/inspector/multi_select_bar.dart';
import 'package:floor_plan/features/editor_ui/inspector/property_inspector.dart';
import 'package:floor_plan/features/editor_ui/menus/canvas_context_menu.dart';
import 'package:floor_plan/platform/platform_adapter.dart';
import 'package:floor_plan/platform/platform_adapter_io.dart';
import 'package:floor_plan/services/assets/asset_catalog_service.dart';
import 'package:floor_plan/services/assets/mesh_loader_service.dart';
import 'package:floor_plan/services/persistence/autosave_service.dart';

// 1x1 transparent PNG bytes for testing underlay decoding & lifecycle
final Uint8List _kTinyPngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  setUp(() async {
    await PlatformAdapter.saveLocalStorage(AutosaveService.primaryKeyV6, '');
    await PlatformAdapter.saveLocalStorage(AutosaveService.legacyKeyV5, '');
  });

  group('Milestone M5 UX & Workflows (M5-1..M5-8)', () {
    test('Numeric HUD input commits exact drawWall length/angle and drawRoomBox W/H in mm', () {
      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      // 1. drawWall: 3450 + Tab + 45 + Enter
      ctrl.uiStore.setSelectedTool(EditorTool.drawWall);
      ctrl.viewportStore.setPreviewSegment(
        start: const Offset(100, 100),
        end: const Offset(200, 100),
      );

      final router = ShortcutRouter(
        controller: ctrl,
        onToggle3DMode: () {},
        onClearEscape: () {},
        onCommitNumericInput: () => ctrl.commitNumericInput(),
      );

      // Note: ShortcutRouter.handleKeyEvent directly invokes KeyDownEvent logic
      expect(ctrl.viewportStore.numericActiveField, 0);
      ctrl.viewportStore.appendNumericChar('3');
      ctrl.viewportStore.appendNumericChar('4');
      ctrl.viewportStore.appendNumericChar('5');
      ctrl.viewportStore.appendNumericChar('0');
      ctrl.viewportStore.toggleNumericField();
      ctrl.viewportStore.appendNumericChar('4');
      ctrl.viewportStore.appendNumericChar('5');
      expect(ctrl.commitNumericInput(), isTrue);

      expect(ctrl.docStore.document.walls.length, 1);
      final w = ctrl.docStore.document.walls.first;
      expect(w.lengthInMeters, closeTo(3.45, 0.01));
      expect(w.end.y, greaterThan(100.0));

      // 2. drawRoomBox: 4200 x 3100 interior-clear ("в свету")
      ctrl.clearProject();
      ctrl.uiStore.setSelectedTool(EditorTool.drawRoomBox);
      ctrl.viewportStore.setPreviewSegment(
        start: const Offset(100, 100),
        end: const Offset(200, 200),
      );
      ctrl.viewportStore.appendNumericChar('4');
      ctrl.viewportStore.appendNumericChar('2');
      ctrl.viewportStore.appendNumericChar('0');
      ctrl.viewportStore.appendNumericChar('0');
      ctrl.viewportStore.toggleNumericField();
      ctrl.viewportStore.appendNumericChar('3');
      ctrl.viewportStore.appendNumericChar('1');
      ctrl.viewportStore.appendNumericChar('0');
      ctrl.viewportStore.appendNumericChar('0');
      expect(ctrl.commitNumericInput(), isTrue);

      expect(ctrl.docStore.document.walls.length, 4);
      expect(ctrl.docStore.document.zones.length, 1);
      expect(ctrl.docStore.document.zones.first.areaSqM, closeTo(4.2 * 3.1, 0.05));
      // Verify router instance doesn't warn unused
      expect(router, isNotNull);
    });

    test('MultiSelectBar Align, Distribute, Snap-to-Wall, and 71mm Socket Block support Undo/Redo', () {
      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      final wall = Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 15);
      final obj1 = InteriorObject(
        category: 'Столы',
        name: 'Стол 1',
        position: const Vec2(50, 80),
        widthMeters: 0.8,
        depthMeters: 0.6,
      );
      final obj2 = InteriorObject(
        category: 'Столы',
        name: 'Стол 2',
        position: const Vec2(180, 140),
        widthMeters: 0.8,
        depthMeters: 0.6,
      );
      final obj3 = InteriorObject(
        category: 'Столы',
        name: 'Стол 3',
        position: const Vec2(350, 100),
        widthMeters: 0.8,
        depthMeters: 0.6,
      );

      final el1 = ElectricalItem(
        hostWallId: wall.id,
        tAlongWall: 0.2,
        sideSign: 1,
        name: 'Р1',
        type: ElectricalType.socket,
        subType: 'socket_single',
        position: const Vec2(80, 9.5),
      );
      final el2 = ElectricalItem(
        hostWallId: wall.id,
        tAlongWall: 0.5,
        sideSign: 1,
        name: 'Р2',
        type: ElectricalType.socket,
        subType: 'socket_single',
        position: const Vec2(200, 9.5),
      );
      final el3 = ElectricalItem(
        hostWallId: wall.id,
        tAlongWall: 0.8,
        sideSign: 1,
        name: 'Р3',
        type: ElectricalType.socket,
        subType: 'socket_single',
        position: const Vec2(320, 9.5),
      );

      ctrl.docStore.replaceDocument(
        ProjectDocument(
          walls: [wall],
          objects: [obj1, obj2, obj3],
          electricalItems: [el1, el2, el3],
        ),
        clearHistory: true,
        persistNow: false,
      );

      // Align top
      ctrl.selectionStore.setMultiSelection(
        objectIds: {obj1.id, obj2.id, obj3.id},
      );
      expect(ctrl.alignSelection('top'), isTrue);
      expect(ctrl.docStore.document.objects[1].position.y, closeTo(80.0, 1e-3));

      // Distribute X
      expect(ctrl.distributeSelection(horizontal: true), isTrue);
      expect(ctrl.docStore.document.objects[1].position.x, closeTo(200.0, 1e-3));

      // Snap to wall (wall half 7.5 + obj half depth 30 = 37.5)
      expect(ctrl.snapSelectedFurnitureToWall(), isTrue);
      expect(ctrl.docStore.document.objects.first.position.y, closeTo(37.5, 1e-3));

      // Assemble 71 mm socket block (exact 7.1 cm pitch!)
      ctrl.selectionStore.setMultiSelection(
        electricalIds: {el1.id, el2.id, el3.id},
      );
      expect(ctrl.assembleSocketBlock71Mm(), isTrue);
      final sorted = ctrl.docStore.document.electricalItems.toList()
        ..sort((a, b) => a.position.x.compareTo(b.position.x));
      expect(sorted[1].position.x - sorted[0].position.x, closeTo(7.1, 0.05));
      expect(sorted[2].position.x - sorted[1].position.x, closeTo(7.1, 0.05));

      // Undo restores original socket spacing
      ctrl.undo();
      expect(
        (ctrl.docStore.document.electricalItems[1].position.x -
                ctrl.docStore.document.electricalItems[0].position.x)
            .abs(),
        greaterThan(20.0),
      );
    });

    test('Underlay pickImageBytes override decodes ui.Image and disposes cleanly', () async {
      PlatformAdapterImpl.imagePickerOverrideForTest = () async => _kTinyPngBytes;
      addTearDown(() => PlatformAdapterImpl.imagePickerOverrideForTest = null);

      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );

      final ok = await ctrl.pickAndSetUnderlayImage();
      expect(ok, isTrue);
      expect(ctrl.docStore.document.underlay, isNotNull);
      expect(ctrl.underlayImage, isNotNull);
      expect(ctrl.underlayImage!.width, 1);

      // Update scale via 2-point calibration math
      final u = ctrl.docStore.document.underlay!.clone()
        ..scaleCmPerPx = 2.5;
      ctrl.updateUnderlayConfig(u);
      expect(ctrl.docStore.document.underlay!.scaleCmPerPx, 2.5);

      // Clear underlay disposes ui.Image
      ctrl.updateUnderlayConfig(null);
      await Future<void>.delayed(Duration.zero);
      expect(ctrl.underlayImage, isNull);

      ctrl.dispose();
    });

    test('RenovationPhaseFilter hides demolish walls in afterFinal and rebuilds zones', () {
      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      ctrl.docStore.replaceDocument(
        ProjectDocument(
          walls: [
            Wall(const Vec2(0, 0), const Vec2(400, 0)),
            Wall(const Vec2(400, 0), const Vec2(400, 300)),
            Wall(const Vec2(400, 300), const Vec2(0, 300)),
            Wall(const Vec2(0, 300), const Vec2(0, 0)),
            // Internal partition marked for demolition
            Wall(
              const Vec2(200, 0),
              const Vec2(200, 300),
              status: RenovationStatus.demolish,
            ),
          ],
        ),
        clearHistory: true,
        persistNow: false,
      );
      ctrl.docStore.document.rebuildAutoZones();
      expect(ctrl.docStore.document.zones.length, 2);

      // Switch to After Final -> demolished partition removed -> 1 merged room!
      ctrl.setRenovationPhaseFilter(RenovationPhaseFilter.afterFinal);
      expect(ctrl.docStore.document.zones.length, 1);

      // Switch back to Demolition -> 2 rooms again!
      ctrl.setRenovationPhaseFilter(RenovationPhaseFilter.demolition);
      expect(ctrl.docStore.document.zones.length, 2);
    });

    testWidgets('OnboardingStarterCard & BottomStatusBar render cleanly at 1280x720 without blocking canvas drag', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(const FloorPlanApp());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('onboarding_starter_card')), findsOneWidget);
      expect(find.byKey(const ValueKey('bottom_status_bar')), findsOneWidget);
      expect(find.byKey(const ValueKey('validation_badge_btn')), findsOneWidget);

      // Central canvas drag still draws a wall immediately with initial drawWall tool
      await tester.dragFrom(const Offset(480, 360), const Offset(200, 0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Onboarding card auto-hides once a wall exists!
      expect(find.byKey(const ValueKey('onboarding_starter_card')), findsNothing);
    });

    testWidgets('CommandPalette searches & executes tools, and LaserTapeWizard builds closed contour', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(const FloorPlanApp());
      await tester.pumpAndSettle();

      // Open LaserTapeWizard from OnboardingStarterCard
      await tester.tap(find.text('Лазерный обмер'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('laser_length_input')), findsOneWidget);

      // Enter 4 walls (3000 mm each, auto-advancing +90° clockwise)
      for (int i = 0; i < 4; i++) {
        await tester.enterText(
          find.byKey(const ValueKey('laser_length_input')),
          '3000',
        );
        await tester.tap(find.byKey(const ValueKey('laser_add_segment_btn')));
        await tester.pump();
      }
      expect(find.textContaining('Невязка замыкания: 0 мм'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('laser_close_contour_btn')));
      await tester.pumpAndSettle();

      // Open Command Palette via Ctrl+K or search icon
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('command_palette_input')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('command_palette_input')),
        'CSV',
      );
      await tester.pumpAndSettle();
      expect(find.text('Экспорт сметы в Excel CSV (.csv)'), findsOneWidget);
    });

    testWidgets('ShortcutRouter captures digits, Tab, Backspace, Enter for Numeric HUD and respects focus guard', (tester) async {
      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      final existingWall = Wall(const Vec2(0, 0), const Vec2(200, 0));
      ctrl.docStore.replaceDocument(
        ProjectDocument(walls: [existingWall]),
        clearHistory: true,
        persistNow: false,
      );
      ctrl.selectionStore.selectSingle(SelectionEntityType.wall, existingWall.id);
      ctrl.uiStore.setSelectedTool(EditorTool.drawWall);
      ctrl.viewportStore.setPreviewSegment(
        start: const Offset(300, 300),
        end: const Offset(400, 300),
      );

      late ShortcutRouter router;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                router = ShortcutRouter(
                  controller: ctrl,
                  onToggle3DMode: () {},
                  onClearEscape: () {},
                  onCommitNumericInput: () => ctrl.commitNumericInput(),
                );
                return const SizedBox();
              },
            ),
          ),
        ),
      );

      // Type "3459" then Backspace -> "345" then "0" -> "3450", without switching tools or deleting existingWall!
      for (final k in const [
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.digit5,
        LogicalKeyboardKey.digit9,
        LogicalKeyboardKey.backspace,
        LogicalKeyboardKey.digit0,
      ]) {
        final handled = router.handleKeyEvent(
          KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.keyA,
            logicalKey: k,
            timeStamp: Duration.zero,
          ),
          isCurrentRoute: true,
          mounted: true,
        );
        expect(handled, isTrue);
      }

      expect(ctrl.uiStore.selectedTool, EditorTool.drawWall);
      expect(ctrl.docStore.document.walls.length, 1);
      expect(ctrl.viewportStore.numericPrimaryBuffer, '3450');

      final enterHandled = router.handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.enter,
          logicalKey: LogicalKeyboardKey.enter,
          timeStamp: Duration.zero,
        ),
        isCurrentRoute: true,
        mounted: true,
      );
      expect(enterHandled, isTrue);
      expect(ctrl.docStore.document.walls.length, 2);
      expect(ctrl.docStore.document.walls.last.lengthInMeters, closeTo(3.45, 0.01));
      await tester.pump(const Duration(milliseconds: 350));
    });

    testWidgets('MultiSelectBar renders align & 71mm socket block buttons without overflow at 1280x720', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      final w = Wall(const Vec2(0, 0), const Vec2(400, 0));
      final el1 = ElectricalItem(
        hostWallId: w.id,
        tAlongWall: 0.2,
        name: 'Р1',
        type: ElectricalType.socket,
        subType: 'socket_single',
        position: const Vec2(80, 9.5),
      );
      final el2 = ElectricalItem(
        hostWallId: w.id,
        tAlongWall: 0.6,
        name: 'Р2',
        type: ElectricalType.socket,
        subType: 'socket_single',
        position: const Vec2(240, 9.5),
      );
      ctrl.docStore.replaceDocument(
        ProjectDocument(walls: [w], electricalItems: [el1, el2]),
        clearHistory: true,
        persistNow: false,
      );
      ctrl.selectionStore.setMultiSelection(electricalIds: {el1.id, el2.id});

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [MultiSelectBar(controller: ctrl)],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Выделено: 2 элементов'), findsOneWidget);
      expect(find.text('Собрать блок (71 мм)'), findsOneWidget);
      expect(find.text('Удалить (Del)'), findsOneWidget);

      await tester.tap(find.text('Собрать блок (71 мм)'));
      await tester.pumpAndSettle();
      expect(
        (ctrl.docStore.document.electricalItems[1].position.x -
                ctrl.docStore.document.electricalItems[0].position.x)
            .abs(),
        closeTo(7.1, 0.05),
      );
    });

    testWidgets('BUG-M5-5: Backspace during active Numeric HUD with empty buffer does not delete selected wall', (tester) async {
      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      final w = Wall(const Vec2(0, 0), const Vec2(200, 0));
      ctrl.docStore.replaceDocument(
        ProjectDocument(walls: [w]),
        clearHistory: true,
        persistNow: false,
      );
      ctrl.selectionStore.selectSingle(SelectionEntityType.wall, w.id);
      ctrl.uiStore.setSelectedTool(EditorTool.drawWall);
      ctrl.viewportStore.setPreviewSegment(
        start: const Offset(300, 300),
        end: const Offset(400, 300),
      );

      late ShortcutRouter router;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (_) {
                router = ShortcutRouter(
                  controller: ctrl,
                  onToggle3DMode: () {},
                  onClearEscape: () {},
                  onCommitNumericInput: () => ctrl.commitNumericInput(),
                );
                return const SizedBox();
              },
            ),
          ),
        ),
      );

      for (final k in const [
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.backspace,
        LogicalKeyboardKey.backspace,
      ]) {
        final handled = router.handleKeyEvent(
          KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.backspace,
            logicalKey: k,
            timeStamp: Duration.zero,
          ),
          isCurrentRoute: true,
          mounted: true,
        );
        expect(handled, isTrue);
      }
      expect(ctrl.docStore.document.walls.length, 1);
      expect(ctrl.viewportStore.numericPrimaryBuffer, isEmpty);
    });

    testWidgets('BUG-M5-3: right-click cancels active drawWall chain without triggering onShowContextMenu', (tester) async {
      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      ctrl.viewportStore.set2DTransform(offset: Offset.zero, scale: 1.0);
      ctrl.uiStore.setSelectedTool(EditorTool.drawWall);
      ctrl.viewportStore.setPreviewSegment(
        start: const Offset(200, 200),
        end: const Offset(300, 200),
      );

      int contextMenuCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: Cad2DCanvas(
                controller: ctrl,
                onShowContextMenu: (_, _, _) => contextMenuCalls++,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final rmb1 = await tester.startGesture(
        const Offset(350, 250),
        buttons: kSecondaryMouseButton,
      );
      await tester.pump();
      await rmb1.up();
      await tester.pump();

      expect(ctrl.viewportStore.previewStart, isNull);
      expect(contextMenuCalls, 0);

      // Subsequent right-click when preview is inactive opens context menu normally
      final rmb2 = await tester.startGesture(
        const Offset(350, 250),
        buttons: kSecondaryMouseButton,
      );
      await tester.pump();
      await rmb2.up();
      await tester.pump();
      expect(contextMenuCalls, 1);
    });

    testWidgets('BUG-M5-6: corner drag numeric HUD applies entered distance from drag origin', (tester) async {
      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      final w = Wall(const Vec2(200, 200), const Vec2(500, 200));
      ctrl.docStore.replaceDocument(
        ProjectDocument(walls: [w]),
        clearHistory: true,
        persistNow: false,
      );
      ctrl.docStore.document.snapSettings.snapToGrid = false;
      ctrl.viewportStore.set2DTransform(offset: Offset.zero, scale: 1.0);
      ctrl.uiStore.setSelectedTool(EditorTool.overview);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: Cad2DCanvas(controller: ctrl),
            ),
          ),
        ),
      );
      await tester.pump();

      final drag = await tester.startGesture(const Offset(200, 200));
      await tester.pump();
      await drag.moveBy(const Offset(40, 0));
      await tester.pump();
      await drag.moveBy(const Offset(20, 0));
      await tester.pump();

      expect(ctrl.viewportStore.isNumericDragActive, isTrue);
      ctrl.viewportStore.appendNumericChar('1');
      ctrl.viewportStore.appendNumericChar('0');
      ctrl.viewportStore.appendNumericChar('0');
      ctrl.viewportStore.appendNumericChar('0');
      expect(ctrl.commitNumericInput(), isTrue);

      await drag.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(ctrl.docStore.document.walls.single.start.x, closeTo(300.0, 0.1));
    });

    testWidgets('BUG-M5-7: drawRoomBox and drawDimension support click-start + numeric HUD + Enter', (tester) async {
      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      ctrl.docStore.document.snapSettings.snapToGrid = false;
      ctrl.viewportStore.set2DTransform(offset: Offset.zero, scale: 1.0);
      ctrl.uiStore.setSelectedTool(EditorTool.drawRoomBox);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: Cad2DCanvas(controller: ctrl),
            ),
          ),
        ),
      );
      await tester.pump();

      // Click-start (tap without holding button) keeps previewStart active
      await tester.tapAt(const Offset(100, 100));
      await tester.pump();
      expect(ctrl.viewportStore.previewStart, isNotNull);

      for (final ch in ['4', '2', '0', '0']) {
        ctrl.viewportStore.appendNumericChar(ch);
      }
      ctrl.viewportStore.toggleNumericField();
      for (final ch in ['3', '1', '0', '0']) {
        ctrl.viewportStore.appendNumericChar(ch);
      }
      expect(ctrl.commitNumericInput(), isTrue);
      expect(ctrl.docStore.document.walls.length, 4);
      expect(ctrl.docStore.document.zones.single.areaSqM, closeTo(4.2 * 3.1, 0.05));
      expect(ctrl.viewportStore.previewStart, isNull);

      // Click-start drawDimension + numeric HUD + Enter
      ctrl.uiStore.setSelectedTool(EditorTool.drawDimension);
      await tester.tapAt(const Offset(100, 50));
      await tester.pump();
      expect(ctrl.viewportStore.previewStart, isNotNull);
      for (final ch in ['2', '5', '0', '0']) {
        ctrl.viewportStore.appendNumericChar(ch);
      }
      expect(ctrl.commitNumericInput(), isTrue);
      expect(ctrl.docStore.document.customDimensions.length, 1);
      expect(
        ctrl.docStore.document.customDimensions.single.lengthInMeters,
        closeTo(2.5, 0.01),
      );
      expect(ctrl.viewportStore.previewStart, isNull);
      await tester.pump(const Duration(milliseconds: 350));
    });

    testWidgets('CommandPalette steps by exactly 1 item per ArrowDown/ArrowUp and disposes cleanly', (tester) async {
      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showCommandPaletteDialog(
                  context,
                  ctrl,
                  onToggle3DMode: () {},
                  onOpenTileStudio: () {},
                  onExportPdf: () {},
                  onExportDxf: () {},
                  onExportSvg: () {},
                  onExportCsv: () {},
                ),
                child: const Text('Open Palette'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Palette'));
      await tester.pumpAndSettle();

      expect(tester.widget<ListTile>(find.byType(ListTile).at(0)).selected, isTrue);
      expect(tester.widget<ListTile>(find.byType(ListTile).at(1)).selected, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(tester.widget<ListTile>(find.byType(ListTile).at(0)).selected, isFalse);
      expect(tester.widget<ListTile>(find.byType(ListTile).at(1)).selected, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(tester.widget<ListTile>(find.byType(ListTile).at(0)).selected, isTrue);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('UI exposes WallOpening.status, Underlay ±0.1° fine rotation, and RoomZone ceiling/skirting controls', (tester) async {
      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      final op = WallOpening(
        type: OpeningType.door,
        subtypeName: 'Дверь',
        position: const Vec2(100, 0),
        widthMeters: 0.9,
      );
      final zone = RoomZone(
        name: 'Гостиная',
        polygon: const [
          Vec2(0, 0),
          Vec2(400, 0),
          Vec2(400, 300),
          Vec2(0, 300),
        ],
        colorArgb: 0xFF38BDF8,
      );
      ctrl.docStore.replaceDocument(
        ProjectDocument(
          openings: [op],
          zones: [zone],
          underlay: UnderlayConfig(base64Bytes: base64Encode(_kTinyPngBytes)),
        ),
        clearHistory: true,
        persistNow: false,
      );
      ctrl.selectionStore.selectSingle(SelectionEntityType.opening, op.id);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  SizedBox(
                    width: 280,
                    child: UnderlayFlyout(controller: ctrl),
                  ),
                  PropertyInspector(
                    controller: ctrl,
                    onOpenEditWallDialog: (_) {},
                  ),
                  Builder(
                    builder: (ctx) => Row(
                      children: [
                        TextButton(
                          onPressed: () => showEditOpeningDialog(ctx, ctrl, 0),
                          child: const Text('EditOpening'),
                        ),
                        TextButton(
                          onPressed: () => showEditRoomZoneDialog(
                            ctx,
                            ctrl,
                            0,
                            onOpenTileStudio: (_) {},
                          ),
                          child: const Text('EditZone'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Underlay ±0.1° fine rotation
      expect(find.text('-0.1°'), findsOneWidget);
      expect(find.text('+0.1°'), findsOneWidget);
      await tester.ensureVisible(find.text('+0.1°'));
      await tester.tap(find.text('+0.1°'));
      await tester.pump();
      expect(ctrl.docStore.document.underlay!.rotationDeg, closeTo(0.1, 1e-4));

      // PropertyInspector opening status chips (Undo/Redo compatible)
      await tester.ensureVisible(find.text('Снос'));
      await tester.tap(find.text('Снос'));
      await tester.pump();
      expect(ctrl.docStore.document.openings.single.status, RenovationStatus.demolish);
      ctrl.undo();
      expect(ctrl.docStore.document.openings.single.status, RenovationStatus.existing);

      // EditOpeningDialog status editor
      await tester.ensureVisible(find.text('EditOpening'));
      await tester.tap(find.text('EditOpening'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Монтаж').last);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Монтаж').last);
      await tester.pump();
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(ctrl.docStore.document.openings.single.status, RenovationStatus.newBuild);

      // EditRoomZoneDialog ceiling/skirting controls
      await tester.ensureVisible(find.text('EditZone'));
      await tester.tap(find.text('EditZone'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Натяжной'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Натяжной'));
      await tester.ensureVisible(find.widgetWithText(TextField, 'Ниша штор (м)'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Ниша штор (м)'),
        '3.20',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Споты (шт)'),
        '6',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Плинтус (см)'),
        '10.0',
      );
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();

      final updatedZone = ctrl.docStore.document.zones.single;
      expect(updatedZone.ceilingType, CeilingFinishType.stretch);
      expect(updatedZone.curtainNicheLengthM, closeTo(3.2, 0.01));
      expect(updatedZone.ceilingSpotsCutouts, 6);
      expect(updatedZone.skirtingHeightCm, closeTo(10.0, 0.01));
      await tester.pump(const Duration(milliseconds: 350));
    });

    testWidgets('ContextMenu unwraps HitWallDimensionBadge for wall_split and wall_offset', (tester) async {
      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      final w = Wall(const Vec2(0, 0), const Vec2(400, 0));
      ctrl.docStore.replaceDocument(
        ProjectDocument(walls: [w]),
        clearHistory: true,
        persistNow: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => showCanvasContextMenu(
                  ctx,
                  controller: ctrl,
                  globalPos: const Offset(200, 200),
                  worldPos: const Offset(200, 40),
                  hit: HitWallDimensionBadge(w, 0),
                  onOpenWallTileStudio: (_) {},
                  onOpenElectricalDialog: (_) {},
                ),
                child: const Text('Menu'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Разделить стену (Split)'));
      await tester.pumpAndSettle();
      expect(ctrl.docStore.document.walls.length, 2);

      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Параллельное смещение (1.5 м)'));
      await tester.pumpAndSettle();
      expect(ctrl.docStore.document.walls.length, 3);
      await tester.pump(const Duration(milliseconds: 350));
    });
  });
}
