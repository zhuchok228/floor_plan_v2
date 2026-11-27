import 'dart:io';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/app/app_controller.dart';
import 'package:floor_plan/app/selection_store.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/commands/engineering_commands.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/engineering_item.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/engine/cad_2d/cad_2d_canvas.dart';
import 'package:floor_plan/features/editor_ui/dialogs/electrical_dialogs.dart';
import 'package:floor_plan/features/editor_ui/dialogs/kitchen_configurator_dialog.dart';
import 'package:floor_plan/features/editor_ui/dialogs/moodboard_dialog.dart';
import 'package:floor_plan/features/editor_ui/dialogs/snapshots_dialog.dart';
import 'package:floor_plan/features/editor_ui/inspector/property_inspector.dart';
import 'package:floor_plan/features/engineering/engineering_calculator.dart';
import 'package:floor_plan/main.dart';
import 'package:floor_plan/platform/platform_adapter.dart';
import 'package:floor_plan/platform/platform_adapter_io.dart';
import 'package:floor_plan/services/assets/asset_catalog_service.dart';
import 'package:floor_plan/services/assets/mesh_loader_service.dart';
import 'package:floor_plan/services/persistence/autosave_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory testRootDir;

  setUpAll(() async {
    final fontLoader = FontLoader('NotoSans')
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
    await fontLoader.load();

    testRootDir = Directory.systemTemp.createTempSync('floor_plan_m6_ui_');
    PlatformAdapterImpl.storageDirOverrideForTest = testRootDir;
  });

  tearDownAll(() {
    PlatformAdapterImpl.storageDirOverrideForTest = null;
    if (testRootDir.existsSync()) {
      testRootDir.deleteSync(recursive: true);
    }
  });

  setUp(() async {
    PlatformAdapterImpl.clearMemoryStorageForTest();
    await PlatformAdapter.saveLocalStorage(AutosaveService.primaryKeyV6, '');
    await PlatformAdapter.saveLocalStorage(AutosaveService.legacyKeyV5, '');
    await PlatformAdapter.saveLocalStorage('floor_plan_custom_blocks_v1', '');
  });

  group('Milestone M6 End-to-End UI Integration', () {
    testWidgets('Editor loads at 1280x720 with Engineering flyout, 3D Walkthrough, Compass, Sun slider & WebGL safe fallback', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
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

      // Verify BottomDock invariants: shortcuts_btn is first FAB & 'Привязки' visible inside 1280px
      final firstFab = tester.widget<FloatingActionButton>(
        find.byType(FloatingActionButton).first,
      );
      expect(firstFab.heroTag, 'shortcuts_btn');
      expect(find.text('Привязки'), findsOneWidget);
      expect(tester.getTopRight(find.text('Привязки')).dx, lessThan(1280.0));

      // Open 'Инженерка ▾' flyout
      expect(find.text('Инженерка ▾'), findsOneWidget);
      await tester.tap(find.text('Инженерка ▾'));
      await tester.pumpAndSettle();
      expect(find.text('Инженерка (ВК / Тёплый пол / ОВиК)'), findsOneWidget);

      // Open 'Электрика ▾' flyout & verify PRO 'Штробы и кабель' layer switch
      await tester.tap(find.text('Электрика ▾'));
      await tester.pumpAndSettle();
      expect(find.text('Штробы и кабель'), findsOneWidget);

      // Switch to 3D mode via bottom-left ViewCube toggle button ('3D')
      await tester.tap(find.byTooltip('Переключиться в 3D вид'));
      await tester.pumpAndSettle(const Duration(milliseconds: 800));

      // Verify 3D M6 HUD controls appear cleanly
      expect(find.byKey(const ValueKey('compass_widget')), findsOneWidget);
      expect(find.byKey(const ValueKey('walkthrough_toggle_chip')), findsOneWidget);
      expect(find.byKey(const ValueKey('sun_time_slider')), findsOneWidget);
      expect(find.byKey(const ValueKey('moodboard_open_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('add_bookmark_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('webgl_bridge_toggle_chip')), findsOneWidget);

      // Toggle Walk mode
      await tester.tap(find.byKey(const ValueKey('walkthrough_toggle_chip')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('walk_fwd_btn')), findsOneWidget);

      // Toggle WebGL bridge view (verifies headless fallback safety with 0 exceptions)
      await tester.tap(find.byKey(const ValueKey('webgl_bridge_toggle_chip')));
      await tester.pumpAndSettle();
      expect(find.textContaining('WebGL'), findsWidgets);

      // Save a camera bookmark
      await tester.tap(find.byKey(const ValueKey('add_bookmark_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Ракурс 1'), findsOneWidget);
    });

    testWidgets('Kitchen Configurator, Moodboard & Snapshots dialogs apply commands cleanly', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);
      ctrl.docStore.document.walls.addAll([
        Wall(const Vec2(0, 0), const Vec2(500, 0)),
        Wall(const Vec2(500, 0), const Vec2(500, 400)),
        Wall(const Vec2(500, 400), const Vec2(0, 400)),
        Wall(const Vec2(0, 400), const Vec2(0, 0)),
      ]);
      ctrl.docStore.document.rebuildAutoZones();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Column(
                children: [
                  TextButton(
                    onPressed: () => showKitchenConfiguratorDialog(ctx, ctrl),
                    child: const Text('Kitchen'),
                  ),
                  TextButton(
                    onPressed: () => showMoodboardDialog(ctx, ctrl),
                    child: const Text('Moodboard'),
                  ),
                  TextButton(
                    onPressed: () => showSnapshotsDialog(ctx, ctrl),
                    child: const Text('Snapshots'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Kitchen dialog -> insert modules + auto-sockets
      await tester.tap(find.text('Kitchen'));
      await tester.pumpAndSettle();
      expect(find.text('Умный конструктор кухни'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('apply_kitchen_btn')));
      await tester.pumpAndSettle();
      expect(ctrl.docStore.document.objects, isNotEmpty);
      expect(ctrl.docStore.document.electricalItems, isNotEmpty);

      // Moodboard dialog -> apply first moodboard ('scandi')
      await tester.tap(find.text('Moodboard'));
      await tester.pumpAndSettle();
      expect(find.text('Палитра стилей (Moodboards)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('moodboard_card_scandi')));
      await tester.pumpAndSettle();
      expect(ctrl.docStore.document.activeMoodboardId, 'scandi');

      // Snapshots dialog -> save variant
      await tester.tap(find.text('Snapshots'));
      await tester.pumpAndSettle();
      expect(find.text('Варианты планировки (Snapshots)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('save_snapshot_btn')));
      await tester.pumpAndSettle();
      expect(ctrl.docStore.document.snapshots.length, 1);
    });

    testWidgets('Rev #3 & #7: Bidirectional switch-light chip unlink clears both sides & dialog scrolls with 32 lights', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final ctrl = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(ctrl.dispose);

      final sw = ElectricalItem(
        id: 'sw_main',
        name: 'Выключатель 1',
        type: ElectricalType.switchItem,
        subType: 'switch_1',
        position: const Vec2(100, 100),
      );
      final ltOwned = ElectricalItem(
        id: 'lt_owned',
        name: 'Люстра Главная',
        type: ElectricalType.light,
        subType: 'chandelier',
        position: const Vec2(200, 200),
        linkedSwitchIds: ['sw_main'], // Light-owned link only!
      );
      ctrl.docStore.document.electricalItems.addAll([
        sw,
        ltOwned,
        for (int i = 0; i < 32; i++)
          ElectricalItem(
            id: 'lt_extra_$i',
            name: 'Спот $i',
            type: ElectricalType.light,
            subType: 'spot',
            position: Vec2(250.0 + i * 10.0, 200),
          ),
      ]);
      ctrl.selectionStore.selectSingle(SelectionEntityType.electrical, sw.id);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: PropertyInspector(
                    controller: ctrl,
                    onOpenEditWallDialog: (_) {},
                  ),
                ),
                Builder(
                  builder: (ctx) => TextButton(
                    onPressed: () =>
                        showElectricalItemConfigDialog(ctx, ctrl, sw),
                    child: const Text('OpenDialog'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Inspector shows ltOwned chip as selected; unchecking clears BOTH sides atomically
      final chipInInspector = find.widgetWithText(FilterChip, 'Люстра Главная');
      expect(chipInInspector, findsOneWidget);
      expect(tester.widget<FilterChip>(chipInInspector).selected, isTrue);

      await tester.tap(chipInInspector);
      await tester.pumpAndSettle();
      expect(ctrl.docStore.document.electricalItems[0].linkedSwitchIds, isEmpty);
      expect(ctrl.docStore.document.electricalItems[1].linkedSwitchIds, isEmpty);
      expect(tester.widget<FilterChip>(chipInInspector).selected, isFalse);

      // Undo restores the light-owned link
      ctrl.undo();
      await tester.pumpAndSettle();
      expect(
        ctrl.docStore.document.electricalItems[1].linkedSwitchIds,
        ['sw_main'],
      );

      // Open config dialog with 33 lights at 1280x720 -> zero overflow exceptions
      await tester.tap(find.text('OpenDialog'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final chipInDialog = find.widgetWithText(FilterChip, 'Люстра Главная').last;
      await tester.ensureVisible(chipInDialog);
      await tester.tap(chipInDialog);
      await tester.pumpAndSettle();
      expect(ctrl.docStore.document.electricalItems[0].linkedSwitchIds, isEmpty);
      expect(ctrl.docStore.document.electricalItems[1].linkedSwitchIds, isEmpty);
    });

    testWidgets('Rev #4 UI: EngineeringFlyout pipeCold/Hot, hover preview, Escape, tap select, slope edit & delete', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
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

      // Verify EngineeringFlyout exposes pipeCold & pipeHot
      await tester.tap(find.text('Инженерка ▾'));
      await tester.pumpAndSettle();
      final engScrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Труба ХВС (холодная вода)'),
        100.0,
        scrollable: engScrollable,
      );
      expect(find.text('Труба ХВС (холодная вода)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Труба ГВС (горячая вода)'),
        100.0,
        scrollable: engScrollable,
      );
      expect(find.text('Труба ГВС (горячая вода)'), findsOneWidget);

      // Start 2-click pipe placement ('Труба ХВС')
      await tester.tap(find.text('Труба ХВС (холодная вода)'));
      await tester.pumpAndSettle();

      final canvasFinder = find.byType(Cad2DCanvas);
      final cadWidget = tester.widget<Cad2DCanvas>(canvasFinder);
      final ctrl = cadWidget.controller;
      expect(ctrl.uiStore.pendingEngineeringPreset?.kind, EngineeringKind.pipeCold);

      // First click starts preview segment, hover updates previewEnd, Escape cancels
      await tester.tapAt(const Offset(400, 300));
      await tester.pumpAndSettle();
      expect(ctrl.viewportStore.previewStart, isNotNull);

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: const Offset(400, 300));
      await gesture.moveTo(const Offset(550, 300));
      await tester.pumpAndSettle();
      expect(ctrl.viewportStore.previewEnd!.dx, greaterThan(ctrl.viewportStore.previewStart!.dx));
      await gesture.removePointer();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(ctrl.uiStore.pendingEngineeringPreset, isNull);
      expect(ctrl.viewportStore.previewStart, isNull);

      // Place a bad-slope Ø50 drain pipe and HeatedFloorZone, then select, edit slope & delete
      ctrl.docStore.execute(
        AddEngineeringItemCommand(
          EngineeringItem(
            id: 'drain_bad',
            system: EngineeringSystem.plumbing,
            kind: EngineeringKind.pipeDrain50,
            name: 'Слив Ø50',
            position: const Vec2(200, 200),
            endPosition: const Vec2(350, 200),
            diameterMm: 50,
            slopeCmPerM: 0.8,
          ),
        ),
      );
      ctrl.docStore.execute(
        AddHeatedFloorZoneCommand(
          HeatedFloorZone(
            id: 'hf_test',
            zoneId: 'z_test',
            name: 'Контур ванной',
            polygon: const [
              Vec2(100, 300),
              Vec2(250, 300),
              Vec2(250, 420),
              Vec2(100, 420),
            ],
            netAreaSqM: 1.8,
            wattagePerSqM: 150,
            totalWatts: 270,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        EngineeringCalculator.validateEngineering(ctrl.docStore.document)
            .any((i) => i.code == 'vk_drain_slope'),
        isTrue,
      );

      final canvasOrigin = tester.getTopLeft(canvasFinder);
      Offset toGlobalScreen(Offset world) =>
          canvasOrigin +
          ctrl.viewportStore.canvasOffset +
          world * ctrl.viewportStore.canvasScale;

      final pipeScreenMid = toGlobalScreen(const Offset(275, 200));
      await tester.tapAt(pipeScreenMid);
      await tester.pumpAndSettle();
      expect(ctrl.selectionStore.primaryEngineeringId, 'drain_bad');
      expect(find.byKey(const ValueKey('eng_inspector_slope')), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('eng_inspector_slope')),
        '2.5',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        ctrl.docStore.document.engineeringItems
            .firstWhere((e) => e.id == 'drain_bad')
            .slopeCmPerM,
        closeTo(2.5, 0.01),
      );
      expect(
        EngineeringCalculator.validateEngineering(ctrl.docStore.document)
            .any((i) => i.code == 'vk_drain_slope'),
        isFalse,
      );

      // Delete via Inspector Delete button, Undo restores, then Delete key removes
      await tester.tap(find.byKey(const ValueKey('eng_inspector_delete_btn')));
      await tester.pumpAndSettle();
      expect(ctrl.docStore.document.engineeringItems, isEmpty);

      ctrl.undo();
      await tester.pumpAndSettle();
      expect(ctrl.docStore.document.engineeringItems.length, 1);

      await tester.tapAt(pipeScreenMid);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(ctrl.docStore.document.engineeringItems, isEmpty);

      // Select & delete HeatedFloorZone via Inspector
      final hfScreenCenter = toGlobalScreen(const Offset(175, 360));
      await tester.tapAt(hfScreenCenter);
      await tester.pumpAndSettle();
      expect(ctrl.selectionStore.primaryHeatedFloorId, 'hf_test');
      await tester.tap(find.byKey(const ValueKey('hf_inspector_delete_btn')));
      await tester.pumpAndSettle();
      expect(ctrl.docStore.document.heatedFloorZones, isEmpty);
      await tester.pump(const Duration(milliseconds: 500));
    });
  });
}
