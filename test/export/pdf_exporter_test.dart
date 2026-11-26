import 'dart:convert';
import 'dart:io' show zlib;
import 'dart:typed_data';

import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/domain/models/constructive_element.dart';
import 'package:floor_plan/domain/models/dimension_line.dart';
import 'package:floor_plan/domain/models/editor_enums.dart';
import 'package:floor_plan/domain/models/electrical_item.dart';
import 'package:floor_plan/domain/models/interior_object.dart';
import 'package:floor_plan/domain/models/project_document.dart';
import 'package:floor_plan/domain/models/room_zone.dart';
import 'package:floor_plan/domain/models/tile_layout_config.dart';
import 'package:floor_plan/domain/models/wall.dart';
import 'package:floor_plan/domain/models/wall_layer.dart';
import 'package:floor_plan/domain/models/wall_opening.dart';
import 'package:floor_plan/features/tile_studio/tile_calculator.dart';
import 'package:floor_plan/features/tile_studio/tile_elevation_builder.dart';
import 'package:floor_plan/services/export/pdf_exporter.dart';
import 'package:flutter_test/flutter_test.dart';

ProjectDocument _buildSampleProject({bool includeMosaicFloor = false}) {
  final doc = ProjectDocument();

  final w1 = Wall(
    const Vec2(0, 0),
    const Vec2(400, 0),
    thicknessCm: 20,
    status: RenovationStatus.existing,
    layersSideA: [
      WallLayer(id: 'l1', name: 'Штукатурка', thicknessMm: 15, enabled: true),
    ],
  );
  final w2 = Wall(
    const Vec2(400, 0),
    const Vec2(400, 300),
    thicknessCm: 20,
    status: RenovationStatus.existing,
    textureSideB: 'tiles/metro_white',
  );
  final w3 = Wall(
    const Vec2(400, 300),
    const Vec2(0, 300),
    thicknessCm: 20,
    status: RenovationStatus.demolish,
  );
  final w4 = Wall(
    const Vec2(0, 300),
    const Vec2(0, 0),
    thicknessCm: 20,
    status: RenovationStatus.newBuild,
    tileConfig: TileLayoutConfig(
      tileWidthMm: 300,
      tileHeightMm: 600,
      jointWidthMm: 2,
      pattern: TilePattern.brickHalf,
    ),
  );
  final wInner = Wall(
    const Vec2(200, 0),
    const Vec2(200, 300),
    thicknessCm: 10,
    status: RenovationStatus.newBuild,
  );

  doc.walls.addAll([w1, w2, w3, w4, wInner]);

  doc.openings.addAll([
    WallOpening(
      hostWallId: wInner.id,
      tAlongWall: 0.5,
      type: OpeningType.door,
      subtypeName: 'Распашная 80',
      position: const Vec2(200, 150),
      rotation: 1.5707963,
      widthMeters: 0.8,
      heightMeters: 2.1,
      status: RenovationStatus.newBuild,
    ),
    WallOpening(
      hostWallId: w1.id,
      tAlongWall: 0.25,
      type: OpeningType.window,
      subtypeName: 'Окно 120',
      position: const Vec2(100, 0),
      widthMeters: 1.2,
      heightMeters: 1.5,
      sillHeightMeters: 0.9,
      status: RenovationStatus.existing,
    ),
  ]);

  doc.objects.add(
    InteriorObject(
      category: 'Гостиная',
      name: 'Диван угловой',
      position: const Vec2(100, 180),
      widthMeters: 1.6,
      depthMeters: 0.9,
      heightMeters: 0.85,
    ),
  );

  doc.electricalItems.addAll([
    ElectricalItem(
      hostWallId: w1.id,
      tAlongWall: 0.7,
      sideSign: 1,
      name: 'Розетка 220В',
      type: ElectricalType.socket,
      subType: 'Двойная',
      position: const Vec2(280, 19),
      heightFromFloorMm: 300,
      groupLabel: 'Гр. 1',
    ),
    ElectricalItem(
      name: 'Люстра потолочная',
      type: ElectricalType.light,
      subType: 'Люстра',
      position: const Vec2(100, 150),
      heightFromFloorMm: 2700,
      groupLabel: 'Свет-1',
    ),
  ]);

  doc.customDimensions.add(
    CustomDimensionLine(
      const Vec2(0, -40),
      const Vec2(400, -40),
      offsetPx: 25,
    ),
  );

  final floorCfg = TileLayoutConfig(
    tileWidthMm: includeMosaicFloor ? 20.0 : 600.0,
    tileHeightMm: includeMosaicFloor ? 20.0 : 600.0,
    jointWidthMm: 2.0,
    pattern: TilePattern.straight,
  );

  doc.zones.addAll([
    RoomZone(
      id: 'zone_living',
      name: 'Гостиная',
      polygon: const [
        Vec2(10, 10),
        Vec2(195, 10),
        Vec2(195, 290),
        Vec2(10, 290),
      ],
      holes: const [
        [
          Vec2(40, 40),
          Vec2(70, 40),
          Vec2(70, 70),
          Vec2(40, 70),
        ],
      ],
      colorArgb: 0xFF38BDF8,
      tileConfig: floorCfg,
    ),
    RoomZone(
      id: 'zone_bath',
      name: 'Санузел',
      polygon: const [
        Vec2(205, 10),
        Vec2(390, 10),
        Vec2(390, 290),
        Vec2(205, 290),
      ],
      colorArgb: 0xFF10B981,
      wallTileConfig: TileLayoutConfig(
        tileWidthMm: 300,
        tileHeightMm: 600,
        jointWidthMm: 2,
      ),
    ),
  ]);

  return doc;
}

int _countPdfPages(Uint8List bytes) {
  final text = latin1.decode(bytes, allowInvalid: true);
  return RegExp(r'/Type\s*/Page\b(?!s)').allMatches(text).length;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PdfExporter (ГОСТ 21.1101 Multi-Page Vector PDF)', () {
    test(
      'exportProjectAlbumPdf produces multi-page vector PDF with Cyrillic support and >= 6 pages',
      () async {
        final doc = _buildSampleProject();
        final bytes = await PdfExporter.exportProjectAlbumPdf(
          doc,
          projectName: 'ЖК Тестовый, кв. 42',
          stage: 'РД',
          exportDate: DateTime(2026, 11, 26),
        );

        expect(bytes.length, greaterThan(10000));
        final header = ascii.decode(bytes.sublist(0, 8), allowInvalid: true);
        expect(header, startsWith('%PDF-1.'));
        final tail = latin1.decode(
          bytes.sublist(bytes.length - 64),
          allowInvalid: true,
        );
        expect(tail, contains('%%EOF'));

        // Pages: 1(Obmer) + 2(Demontazh/Montazh) + 3(Furniture) + 4(Electrics)
        // + 5(Floor Overview) + floor tile sheet + perimeter wall tile sheet
        // + w4 tile sheet + final estimate/wall schedule page >= 8 pages.
        final pageCount = _countPdfPages(bytes);
        expect(pageCount, greaterThanOrEqualTo(6));
      },
    );

    test(
      'exportTileLayoutPdf generates vector floor sheet and WallElevationGeometry sheet',
      () async {
        final doc = _buildSampleProject();
        final zone = doc.zones.first;
        final cfg = zone.tileConfig!;
        final floorReport = TileLayoutCalculator.calculate(
          zone.effectiveFloorPolygon,
          cfg,
          holes: zone.holes,
        );

        final floorBytes = await PdfExporter.exportTileLayoutPdf(
          zone: zone,
          config: cfg,
          report: floorReport,
          isWallLayout: false,
          projectName: 'План пола гостиной',
        );
        expect(_countPdfPages(floorBytes), equals(1));
        expect(ascii.decode(floorBytes.sublist(0, 5)), equals('%PDF-'));

        final wall = doc.walls[3];
        final wallCfg = wall.tileConfig!;
        final elev = TileElevationBuilder.buildForSingleWall(
          wall: wall,
          allWalls: doc.walls,
          allOpenings: doc.openings,
          wallHeightMeters: doc.wallHeightMeters,
          obstacles: [
            TileObstacle(
              label: 'Инсталляция',
              kind: WallObstacleKind.wcInstallation,
              xCm: 30,
              widthCm: 50,
              heightCm: 115,
            ),
          ],
        );
        final wallReport = TileLayoutCalculator.calculate(
          elev.boundaryPolygon,
          wallCfg,
          holes: elev.holes,
          outerCornersCount: elev.outerCornersCount,
        );
        final wallBytes = await PdfExporter.exportTileLayoutPdf(
          zone: zone,
          config: wallCfg,
          report: wallReport,
          isWallLayout: true,
          elevation: elev,
          projectName: 'Развёртка стены №4',
        );
        expect(_countPdfPages(wallBytes), equals(1));
        expect(ascii.decode(wallBytes.sublist(0, 5)), equals('%PDF-'));
      },
    );

    test(
      'mosaic >4000 tiles triggers safe vector cap fallback without throwing or blowing up PDF',
      () async {
        final doc = _buildSampleProject(includeMosaicFloor: true);
        final zone = RoomZone(
          id: 'mosaic_zone',
          name: 'Мозаика 3x3м',
          polygon: const [
            Vec2(0, 0),
            Vec2(300, 0),
            Vec2(300, 300),
            Vec2(0, 300),
          ],
          colorArgb: 0xFF38BDF8,
          tileConfig: doc.zones.first.tileConfig,
        );
        final cfg = zone.tileConfig!;
        final report = TileLayoutCalculator.calculate(
          zone.effectiveFloorPolygon,
          cfg,
        );
        expect(report.pieces.length, greaterThan(4000));

        final bytes = await PdfExporter.exportTileLayoutPdf(
          zone: zone,
          config: cfg,
          report: report,
          isWallLayout: false,
        );
        expect(_countPdfPages(bytes), equals(1));
        expect(bytes.length, lessThan(200000));
      },
    );

    test(
      'exportProjectAlbumPdf paginates >25 room zones cleanly across annex sheets without fixed-page overflow',
      () async {
        final doc = _buildSampleProject();
        doc.zones.clear();
        for (int i = 0; i < 30; i++) {
          final x0 = (i % 6) * 150.0 + 10.0;
          final y0 = (i ~/ 6) * 120.0 + 10.0;
          doc.zones.add(
            RoomZone(
              id: 'zone_$i',
              name: 'Помещение ${i + 1}',
              polygon: [
                Vec2(x0, y0),
                Vec2(x0 + 130.0, y0),
                Vec2(x0 + 130.0, y0 + 100.0),
                Vec2(x0, y0 + 100.0),
              ],
              colorArgb: 0xFF38BDF8,
            ),
          );
        }

        final bytes = await PdfExporter.exportProjectAlbumPdf(
          doc,
          projectName: 'Крупный объект (30 зон)',
          exportDate: DateTime(2026, 11, 26),
        );

        expect(ascii.decode(bytes.sublist(0, 5)), equals('%PDF-'));
        final tail = latin1.decode(
          bytes.sublist(bytes.length - 64),
          allowInvalid: true,
        );
        expect(tail, contains('%%EOF'));
        // 6 base sheets + 1 expl annex + 1 floor annex + 1 w4 tile sheet >= 9 pages
        expect(_countPdfPages(bytes), greaterThanOrEqualTo(9));
      },
    );

    test(
      'exportProjectAlbumPdf includes constructive elements in room perimeter elevations and respects renovationPhaseFilter',
      () async {
        final doc = _buildSampleProject()
          ..renovationPhaseFilter = RenovationPhaseFilter.afterFinal;
        // Column inside Санузел zone (205..390, 10..290)
        doc.constructiveElements.add(
          ConstructiveElement(
            kind: ConstructiveKind.columnRect,
            name: 'Колонна 40x40',
            position: const Vec2(300, 150),
            widthCm: 40,
            depthCm: 40,
          ),
        );

        final bathZone = doc.zones.last;
        final elev = TileElevationBuilder.buildForRoomPerimeter(
          zone: bathZone,
          allWalls: doc.walls,
          allOpenings: doc.openings,
          wallHeightMeters: doc.wallHeightMeters,
          constructives: doc.constructiveElements,
        );
        // 4 room walls + 4 outer column faces = 8 segments
        expect(elev.segments.length, greaterThan(4));

        final bytes = await PdfExporter.exportProjectAlbumPdf(
          doc,
          projectName: 'Альбом с конструктивом и фазой',
          exportDate: DateTime(2026, 11, 26),
        );
        expect(ascii.decode(bytes.sublist(0, 5)), equals('%PDF-'));
        expect(_countPdfPages(bytes), greaterThanOrEqualTo(8));
      },
    );

    test(
      'BUG-M5-11: furniture and electrical PDF sheets under afterFinal ignore hidden demolish interior wall',
      () async {
        List<String> extractDecompressedPageStreams(Uint8List pdfBytes) {
          final raw = latin1.decode(pdfBytes, allowInvalid: true);
          // 1. Parse `<id> 0 obj` compressed streams
          final objStreams = <int, String>{};
          final objHeaderRe = RegExp(r'(\d+)\s+0\s+obj\b');
          for (final m in objHeaderRe.allMatches(raw)) {
            final objId = int.parse(m.group(1)!);
            final endObj = raw.indexOf('endobj', m.end);
            if (endObj < 0) continue;
            final streamTag = raw.indexOf('stream\n', m.end);
            if (streamTag < 0 || streamTag > endObj) continue;
            final dataStart = streamTag + 'stream\n'.length;
            final endTag = raw.indexOf('\nendstream', dataStart);
            if (endTag < 0 || endTag > endObj) continue;
            final slice = pdfBytes.sublist(dataStart, endTag);
            try {
              final decoded = zlib.decode(slice);
              objStreams[objId] = latin1.decode(decoded, allowInvalid: true);
            } catch (_) {
              // Ignore non-zlib streams
            }
          }

          // 2. Resolve each `/Type /Page` -> `/Contents <id> 0 R` in page order
          final pageRe = RegExp(
            r'/Type\s*/Page\b(?!s)[\s\S]*?/Contents\s+(\d+)\s+0\s+R',
          );
          final pages = <String>[];
          for (final m in pageRe.allMatches(raw)) {
            final contentId = int.parse(m.group(1)!);
            pages.add(objStreams[contentId] ?? '');
          }
          return pages;
        }

        ProjectDocument buildDoc({required bool includeDemolishInteriorWall}) {
          final doc = ProjectDocument()
            ..renovationPhaseFilter = RenovationPhaseFilter.afterFinal;
          // Outer 4x3m existing room walls (fixed bounding box)
          doc.walls.addAll([
            Wall(const Vec2(0, 0), const Vec2(400, 0), thicknessCm: 20),
            Wall(const Vec2(400, 0), const Vec2(400, 300), thicknessCm: 20),
            Wall(const Vec2(400, 300), const Vec2(0, 300), thicknessCm: 20),
            Wall(const Vec2(0, 300), const Vec2(0, 0), thicknessCm: 20),
          ]);
          if (includeDemolishInteriorWall) {
            doc.walls.add(
              Wall(
                const Vec2(200, 20),
                const Vec2(200, 280),
                thicknessCm: 15,
                status: RenovationStatus.demolish,
              ),
            );
          }
          // Furniture strictly to the right of the demolish wall, far from outer walls
          doc.objects.add(
            InteriorObject(
              category: 'Гостиная',
              name: 'Стол',
              position: const Vec2(280, 150),
              widthMeters: 0.8,
              depthMeters: 0.8,
            ),
          );
          // Socket near the demolish interior wall (closer to x=200 than to outer walls)
          doc.electricalItems.add(
            ElectricalItem(
              type: ElectricalType.socket,
              subType: 'socket_220',
              name: 'Розетка 220В',
              position: const Vec2(215, 150),
              heightFromFloorMm: 300,
              groupLabel: 'Гр.1',
            ),
          );
          return doc;
        }

        final docWithDemo = buildDoc(includeDemolishInteriorWall: true);
        final docWithoutDemo = buildDoc(includeDemolishInteriorWall: false);

        final bytesWith = await PdfExporter.exportProjectAlbumPdf(
          docWithDemo,
          projectName: 'Тест фазы',
          exportDate: DateTime(2026, 11, 26),
        );
        final bytesWithout = await PdfExporter.exportProjectAlbumPdf(
          docWithoutDemo,
          projectName: 'Тест фазы',
          exportDate: DateTime(2026, 11, 26),
        );

        final streamsWith = extractDecompressedPageStreams(bytesWith);
        final streamsWithout = extractDecompressedPageStreams(bytesWithout);
        expect(streamsWith.length, greaterThanOrEqualTo(5));
        expect(streamsWith.length, equals(streamsWithout.length));

        // Page 1 (index 0): measured, Page 2 (index 1): renovation (differs),
        // Page 3 (index 2): furniture, Page 4 (index 3): electrical
        expect(streamsWith[0], equals(streamsWithout[0]));
        expect(streamsWith[1], isNot(equals(streamsWithout[1])));
        expect(streamsWith[2], equals(streamsWithout[2]));
        expect(streamsWith[3], equals(streamsWithout[3]));
      },
    );
  });
}
