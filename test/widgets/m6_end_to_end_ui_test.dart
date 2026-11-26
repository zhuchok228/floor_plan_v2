import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/app/app_controller.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/features/editor_ui/dialogs/kitchen_configurator_dialog.dart';
import 'package:floor_plan/features/editor_ui/dialogs/moodboard_dialog.dart';
import 'package:floor_plan/features/editor_ui/dialogs/snapshots_dialog.dart';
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
  });
}
