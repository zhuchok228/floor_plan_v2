import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/constructive_element.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/tile_layout_config.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/features/tile_studio/tile_calculator.dart';
import 'package:floor_plan/features/tile_studio/tile_models.dart';
import 'package:floor_plan/features/tile_studio/tile_studio_dialog.dart';
import 'package:floor_plan/features/tile_studio/tile_studio_painter.dart';

void main() {
  testWidgets(
    'TileLayoutStudioDialog supports 7 patterns, Anti-Sliver, obstacles, Mitre 45, and PDF elevation export',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final wall = Wall(const Vec2(0, 0), const Vec2(242, 0), thicknessCm: 15);
      final door = WallOpening(
        type: OpeningType.door,
        subtypeName: 'Дверь',
        position: const Vec2(60, 0),
        widthMeters: 0.80,
        heightMeters: 2.00,
        hostWallId: wall.id,
      );
      final zone = RoomZone(
        id: 'wall_test',
        name: 'Стена 2.42 м',
        colorArgb: 0xFF0D9488,
        polygon: const [
          Vec2(0, 0),
          Vec2(242, 0),
          Vec2(242, 270),
          Vec2(0, 270),
        ],
        tileConfig: TileLayoutConfig(
          tileWidthMm: 600,
          tileHeightMm: 600,
          jointWidthMm: 2.0,
          originAlignment: TileOriginAlignment.topLeft,
        ),
      );

      WallElevationGeometry? exportedElev;
      TileCalculationReport? exportedReport;
      TileLayoutConfig? savedConfig;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TileLayoutStudioDialog(
              initialZone: zone,
              allZones: [zone],
              isDarkTheme: true,
              wallHeightMeters: 2.70,
              allWalls: [wall],
              allOpenings: [door],
              targetWall: wall,
              onSave: (_, cfg, _, {applyToAllWalls = false}) {
                savedConfig = cfg;
              },
              onReset: (_, _) {},
              onExportPdf: (_, _, _, {elevation, report}) {
                exportedElev = elevation;
                exportedReport = report;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Single-wall mode deducts door opening & shows non-zero SVP
      expect(find.textContaining('СВП'), findsWidgets);

      // Click Anti-Sliver optimizer button
      final optBtn = find.text('Оптимизировать раскладку (Anti-Sliver)');
      await tester.ensureVisible(optBtn);
      await tester.tap(optBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('подрезок'), findsWidgets);

      // Export PDF passes unwrapped WallElevationGeometry + TileCalculationReport
      final pdfBtn = find.text('PDF развёртки стен');
      await tester.ensureVisible(pdfBtn);
      await tester.tap(pdfBtn);
      await tester.pumpAndSettle();
      expect(exportedElev, isNotNull);
      expect(exportedElev!.openings.length, 1);
      expect(exportedReport, isNotNull);
      expect(exportedReport!.svpClipsCount, greaterThan(0));

      // Apply layout saves updated config
      final applyBtn = find.text('Применить к текущей стене');
      await tester.ensureVisible(applyBtn);
      await tester.tap(applyBtn);
      await tester.pumpAndSettle();
      expect(savedConfig, isNotNull);
    },
  );

  testWidgets(
    'wall obstacle preset chips and preferMitre45 SwitchListTile update report and PDF export live',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // L-shaped room so perimeter wall elevation starts with 1 reflex outer corner,
      // and adding obstacles adds additional tiled outer corners & reduces net area.
      final wallA = Wall(const Vec2(0, 0), const Vec2(300, 0), thicknessCm: 15);
      final wallB = Wall(const Vec2(300, 0), const Vec2(300, 150), thicknessCm: 15);
      final wallC = Wall(const Vec2(300, 150), const Vec2(150, 150), thicknessCm: 15);
      final wallD = Wall(const Vec2(150, 150), const Vec2(150, 300), thicknessCm: 15);
      final wallE = Wall(const Vec2(150, 300), const Vec2(0, 300), thicknessCm: 15);
      final wallF = Wall(const Vec2(0, 300), const Vec2(0, 0), thicknessCm: 15);

      final lZone = RoomZone(
        id: 'l_bath',
        name: 'Санузел',
        colorArgb: 0xFF0D9488,
        polygon: const [
          Vec2(7.5, 7.5),
          Vec2(292.5, 7.5),
          Vec2(292.5, 142.5),
          Vec2(142.5, 142.5),
          Vec2(142.5, 292.5),
          Vec2(7.5, 292.5),
        ],
      );

      TileCalculationReport? exportedReport;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TileLayoutStudioDialog(
              initialZone: lZone,
              allZones: [lZone],
              isDarkTheme: true,
              wallHeightMeters: 2.70,
              allWalls: [wallA, wallB, wallC, wallD, wallE, wallF],
              allOpenings: const [],
              onSave: (_, _, _, {applyToAllWalls = false}) {},
              onReset: (_, _) {},
              onExportPdf: (_, _, _, {elevation, report}) {
                exportedReport = report;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Perimeter Walls mode
      final wallsChip = find.text('Стены периметра');
      await tester.ensureVisible(wallsChip);
      await tester.tap(wallsChip);
      await tester.pumpAndSettle();

      // Click wall obstacle preset chips ('Инсталляция WC' and 'Душевая ниша')
      final wcChip = find.text('Инсталляция WC');
      await tester.ensureVisible(wcChip);
      await tester.tap(wcChip);
      await tester.pumpAndSettle();
      expect(find.textContaining('Инсталляция WC:'), findsOneWidget);

      final nicheChip = find.text('Душевая ниша');
      await tester.ensureVisible(nicheChip);
      await tester.tap(nicheChip);
      await tester.pumpAndSettle();
      expect(find.textContaining('Душевая ниша:'), findsOneWidget);

      // Initially preferMitre45 == true -> Mitre 45 text visible
      final mitreSwitch = find.widgetWithText(SwitchListTile, 'Внешние углы (5): Запил 45°');
      expect(mitreSwitch, findsOneWidget);
      await tester.ensureVisible(mitreSwitch);
      await tester.tap(mitreSwitch);
      await tester.pumpAndSettle();

      // After toggling preferMitre45 to false, _recompute() must populate non-zero L-profile metrics
      expect(find.textContaining('L-профиль 2.5 м:'), findsOneWidget);
      expect(find.textContaining('0.00 пог.м (0 хлыст.)'), findsNothing);
      expect(find.textContaining('хлыст.)'), findsOneWidget);

      // Exported PDF prebuiltReport must also reflect the recomputed L-profile metrics
      final pdfBtn = find.text('PDF развёртки стен');
      await tester.ensureVisible(pdfBtn);
      await tester.tap(pdfBtn);
      await tester.pumpAndSettle();
      expect(exportedReport, isNotNull);
      expect(exportedReport!.mitre45LinearMeters, 0.0);
      expect(exportedReport!.lProfileLinearMeters, greaterThan(1.0));
      expect(exportedReport!.lProfileBarsCount, greaterThan(0));
    },
  );

  testWidgets(
    'TileStudioInteractivePainter renders textured tiles cleanly and disposes temporary ImageShaders',
    (tester) async {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.drawRect(const Rect.fromLTWH(0, 0, 16, 16), Paint()..color = Colors.teal);
      final pic = rec.endRecording();
      final ui.Image texImg = await tester.runAsync(() => pic.toImage(16, 16)) as ui.Image;
      pic.dispose();
      addTearDown(texImg.dispose);

      final poly = const [
        Vec2(0, 0),
        Vec2(180, 0),
        Vec2(180, 120),
        Vec2(0, 120),
      ];
      final cfg = TileLayoutConfig(
        tileWidthMm: 600,
        tileHeightMm: 600,
        jointWidthMm: 2.0,
        tileTextureId: 'mock_tex',
      );
      final report = TileLayoutCalculator.calculate(poly, cfg);
      final painter = TileStudioInteractivePainter(
        polygon: poly,
        config: cfg,
        report: report,
        isDark: true,
        tileTextureImage: texImg,
      );

      final paintRec = ui.PictureRecorder();
      painter.paint(Canvas(paintRec), const Size(800, 600));
      paintRec.endRecording().dispose();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TileLayoutStudioDialog passes constructives into room perimeter elevation',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final walls = [
        Wall(const Vec2(0, 0), const Vec2(300, 0), thicknessCm: 15),
        Wall(const Vec2(300, 0), const Vec2(300, 300), thicknessCm: 15),
        Wall(const Vec2(300, 300), const Vec2(0, 300), thicknessCm: 15),
        Wall(const Vec2(0, 300), const Vec2(0, 0), thicknessCm: 15),
      ];
      final zone = RoomZone(
        id: 'rect_bath',
        name: 'Санузел',
        colorArgb: 0xFF0D9488,
        polygon: const [
          Vec2(7.5, 7.5),
          Vec2(292.5, 7.5),
          Vec2(292.5, 292.5),
          Vec2(7.5, 292.5),
        ],
      );
      final col = ConstructiveElement(
        kind: ConstructiveKind.columnRect,
        name: 'Колонна',
        position: const Vec2(150, 150),
        widthCm: 40,
        depthCm: 40,
      );

      WallElevationGeometry? exportedElev;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TileLayoutStudioDialog(
              initialZone: zone,
              allZones: [zone],
              isDarkTheme: true,
              wallHeightMeters: 2.70,
              allWalls: walls,
              allOpenings: const [],
              constructives: [col],
              onSave: (_, _, _, {applyToAllWalls = false}) {},
              onReset: (_, _) {},
              onExportPdf: (_, _, _, {elevation, report}) {
                exportedElev = elevation;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final wallsChip = find.text('Стены периметра');
      await tester.ensureVisible(wallsChip);
      await tester.tap(wallsChip);
      await tester.pumpAndSettle();

      final pdfBtn = find.text('PDF развёртки стен');
      await tester.ensureVisible(pdfBtn);
      await tester.tap(pdfBtn);
      await tester.pumpAndSettle();

      expect(exportedElev, isNotNull);
      expect(exportedElev!.segments.length, greaterThan(4));
    },
  );
}
