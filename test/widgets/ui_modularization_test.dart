import 'dart:io';

import 'package:floor_plan/app/app_controller.dart';
import 'package:floor_plan/app/shortcut_router.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/commands/wall_commands.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/features/editor_ui/dialogs/edit_interior_object_dialog.dart';
import 'package:floor_plan/features/editor_ui/top_toolbar.dart';
import 'package:floor_plan/features/editor_ui/utils/cad_ui_helpers.dart';
import 'package:floor_plan/features/estimate/estimate_calculator.dart';
import 'package:floor_plan/features/estimate/estimate_panel.dart';
import 'package:floor_plan/platform/platform_adapter_io.dart';
import 'package:floor_plan/services/assets/asset_catalog_service.dart';
import 'package:floor_plan/services/assets/mesh_loader_service.dart';
import 'package:floor_plan/services/export/pdf_exporter.dart';
import 'package:floor_plan/services/persistence/project_serializer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('M4 Modularization, Pure-Dart Isolation & M3 Caveats', () {
    setUp(() {
      PlatformAdapterImpl.storageDirOverrideForTest = null;
      PlatformAdapterImpl.savePathOverrideForTest = null;
      PlatformAdapterImpl.jsonPickerOverrideForTest = null;
      PlatformAdapterImpl.clearMemoryStorageForTest();
    });

    tearDown(() {
      PlatformAdapterImpl.savePathOverrideForTest = null;
      PlatformAdapterImpl.jsonPickerOverrideForTest = null;
      PlatformAdapterImpl.clearMemoryStorageForTest();
    });

    test('lib/main.dart is thin bootstrap (< 100 lines) & pure-Dart modules isolate UI imports', () {
      final mainLines = File('lib/main.dart').readAsLinesSync();
      expect(mainLines.length, lessThan(100));

      final pureDartPaths = <File>[
        ...Directory('lib/core')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart')),
        ...Directory('lib/domain')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart')),
        File('lib/features/tile_studio/tile_models.dart'),
        File('lib/features/tile_studio/tile_calculator.dart'),
        File('lib/features/tile_studio/tile_elevation_builder.dart'),
        File('lib/features/electrical_pro/electrical_pro_calculator.dart'),
        File('lib/features/engineering/engineering_calculator.dart'),
        File('lib/features/kitchen_builder/kitchen_generator.dart'),
        File('lib/features/estimate/estimate_calculator.dart'),
        File('lib/features/estimate/snapshot_comparison.dart'),
        File('lib/services/export/csv_exporter.dart'),
        File('lib/services/export/dxf_exporter.dart'),
        File('lib/services/export/svg_exporter.dart'),
        File('lib/services/export/html_viewer_exporter.dart'),
        File('lib/engine/render_3d/webgl_scene_html_builder.dart'),
      ];

      for (final file in pureDartPaths) {
        final content = file.readAsStringSync();
        expect(
          content,
          isNot(contains('package:flutter/material.dart')),
          reason: '${file.path} must stay pure-Dart (no flutter/material.dart)',
        );
        expect(
          content,
          isNot(contains("import 'dart:ui'")),
          reason: '${file.path} must stay pure-Dart (no dart:ui)',
        );
      }
    });

    test('M3 Caveat #1: AppController.undo() and redo() resync uiStore.showGrid with snapSettings', () async {
      final controller = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(controller.dispose);

      if (controller.docStore.document.snapSettings.snapToGrid) {
        controller.toggleGrid();
      }
      expect(controller.docStore.document.snapSettings.snapToGrid, isFalse);
      expect(controller.uiStore.showGrid, isFalse);

      // Import a document that has snapToGrid = true
      final imported = ProjectDocument();
      imported.snapSettings.snapToGrid = true;
      imported.walls.add(Wall(const Vec2(0, 0), const Vec2(300, 0)));
      PlatformAdapterImpl.jsonPickerOverrideForTest =
          () async => ProjectSerializer.encode(imported);

      final ok = await controller.importJsonFile();
      expect(ok, isTrue);
      expect(controller.docStore.document.snapSettings.snapToGrid, isTrue);
      expect(controller.uiStore.showGrid, isTrue);

      // Undo reverts document AND resyncs uiStore.showGrid back to false
      controller.undo();
      expect(controller.docStore.document.snapSettings.snapToGrid, isFalse);
      expect(controller.uiStore.showGrid, isFalse);

      // Redo reapplies document AND resyncs uiStore.showGrid back to true
      controller.redo();
      expect(controller.docStore.document.snapSettings.snapToGrid, isTrue);
      expect(controller.uiStore.showGrid, isTrue);
    });

    testWidgets(
      'M3 Caveat #2: EditInteriorObjectDialog clamps negative wall-distance input >= 0.0',
      (tester) async {
        final controller = AppController(
          assetCatalog: AssetCatalogService(),
          meshLoader: MeshLoaderService(),
        );
        addTearDown(controller.dispose);

        controller.docStore.execute(
          AddRoomBoxCommand.fromInteriorRect(
            const Rect2(0, 0, 400, 300),
            thicknessCm: 20,
          ),
        );
        final obj = InteriorObject(
          category: 'Мебель',
          name: 'Тумба',
          position: const Vec2(200, 150),
          widthMeters: 1.0,
          depthMeters: 0.6,
        );
        controller.docStore.document.objects.add(obj);
        controller.docStore.mutateAndBump();

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () =>
                        showEditInteriorObjectDialog(context, controller, 0),
                    child: const Text('Открыть'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Открыть'));
        await tester.pumpAndSettle();

        final leftField = find.widgetWithText(TextField, 'От стены слева (м)');
        expect(leftField, findsOneWidget);
        await tester.enterText(leftField, '-0.75');
        await tester.pump();

        await tester.tap(find.text('Сохранить'));
        await tester.pumpAndSettle();

        final updated = controller.docStore.document.objects.first;
        final dists =
            computeFurnitureWallDistances(updated, controller.docStore.document.walls);
        expect(dists.leftDistM, isNotNull);
        expect(dists.leftDistM!, closeTo(0.0, 1e-3));

        PlatformAdapterImpl.clearMemoryStorageForTest();
        await tester.pump(const Duration(milliseconds: 400));
      },
    );

    testWidgets(
      'TopToolbar export menu dispatches PDF, DXF, and SVG exports via PlatformAdapter',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = AppController(
          assetCatalog: AssetCatalogService(),
          meshLoader: MeshLoaderService(),
        );
        addTearDown(controller.dispose);
        controller.docStore.execute(
          AddRoomBoxCommand.fromInteriorRect(
            const Rect2(0, 0, 400, 300),
            thicknessCm: 20,
          ),
        );

        final requestedExports = <String>[];
        PlatformAdapterImpl.savePathOverrideForTest = (filename) async {
          requestedExports.add(filename);
          return null;
        };

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TopToolbar(
                controller: controller,
                onOpenTileStudio: () {},
              ),
            ),
          ),
        );

        await tester.runAsync(PdfExporter.loadDefaultFonts);

        // PDF button
        final pdfBtn = find.byTooltip('Экспорт проекта в векторный PDF');
        await tester.ensureVisible(pdfBtn);
        await tester.tap(pdfBtn);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 250)),
        );
        await tester.pump();
        expect(requestedExports, contains('Plan_Kvartiry_PRO.pdf'));

        // DXF button
        final dxfBtn = find.byTooltip('Экспорт в AutoCAD DXF (.dxf)');
        await tester.ensureVisible(dxfBtn);
        await tester.tap(dxfBtn);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expect(requestedExports, contains('floor_plan.dxf'));

        // SVG button
        final svgBtn = find.byTooltip('Экспорт в векторный SVG (.svg)');
        await tester.ensureVisible(svgBtn);
        await tester.tap(svgBtn);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expect(requestedExports, contains('floor_plan.svg'));

        PlatformAdapterImpl.clearMemoryStorageForTest();
        await tester.pump(const Duration(milliseconds: 400));
      },
    );

    testWidgets(
      'EstimateSpecificationModal displays wall/floor quantities and triggers PDF button',
      (tester) async {
        final doc = ProjectDocument();
        doc.walls.add(Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20));
        final report = EstimateCalculator.calculate(doc);
        bool pdfPressed = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showEstimateSpecificationModal(
                      context,
                      report: report,
                      isDarkTheme: true,
                      onExportPdf: () => pdfPressed = true,
                    ),
                    child: const Text('Смета'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Смета'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Сводная спецификация и ведомость объёмов'),
          findsOneWidget,
        );
        expect(find.textContaining('Экспорт PDF (ГОСТ)'), findsOneWidget);
        await tester.tap(find.textContaining('Экспорт PDF (ГОСТ)'));
        await tester.pumpAndSettle();
        expect(pdfPressed, isTrue);
      },
    );

    testWidgets('ShortcutRouter honors tool hotkeys (1..6, R) and blocks behind modal', (tester) async {
      final controller = AppController(
        assetCatalog: AssetCatalogService(),
        meshLoader: MeshLoaderService(),
      );
      addTearDown(controller.dispose);

      bool toggled3D = false;
      final router = ShortcutRouter(
        controller: controller,
        onToggle3DMode: () => toggled3D = !toggled3D,
        onClearEscape: () {},
      );

      final handledWhenHidden = router.handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.space,
          logicalKey: LogicalKeyboardKey.space,
          timeStamp: Duration.zero,
        ),
        isCurrentRoute: false,
        mounted: true,
      );
      expect(handledWhenHidden, isFalse);
      expect(toggled3D, isFalse);

      final handledTool2 = router.handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.digit2,
          logicalKey: LogicalKeyboardKey.digit2,
          timeStamp: Duration.zero,
        ),
        isCurrentRoute: true,
        mounted: true,
      );
      expect(handledTool2, isTrue);
      expect(controller.uiStore.selectedTool, equals(EditorTool.drawWall));

      final handledSpace = router.handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.space,
          logicalKey: LogicalKeyboardKey.space,
          timeStamp: Duration.zero,
        ),
        isCurrentRoute: true,
        mounted: true,
      );
      expect(handledSpace, isTrue);
      expect(toggled3D, isTrue);
    });
  });
}
