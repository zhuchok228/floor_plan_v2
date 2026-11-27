import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/geometry/clearance_ops.dart';
import '../../core/geometry/electrical_snap.dart';
import '../../core/geometry/geo_dtos.dart';
import '../../core/geometry/topology_ops.dart';
import '../../core/geometry/vec2.dart';
import '../../core/geometry/wall_deductions.dart';
import '../../core/units/unit_formatter.dart';
import '../../domain/models/constructive_element.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/project_document.dart';
import '../../domain/models/room_zone.dart';
import '../../domain/models/tile_layout_config.dart';
import '../assets/catalog_metadata.dart';
import '../../features/electrical_pro/electrical_pro_calculator.dart';
import '../../features/estimate/estimate_calculator.dart';
import '../../features/tile_studio/tile_calculator.dart';
import '../../features/tile_studio/tile_elevation_builder.dart';
import '../../features/tile_studio/tile_models.dart';

class PdfFontBundle {
  final pw.Font regular;
  final pw.Font bold;

  const PdfFontBundle({
    required this.regular,
    required this.bold,
  });

  factory PdfFontBundle.fromByteData({
    required ByteData regularBytes,
    required ByteData boldBytes,
  }) {
    return PdfFontBundle(
      regular: pw.Font.ttf(regularBytes),
      bold: pw.Font.ttf(boldBytes),
    );
  }
}

class _TileSheetSpec {
  final String title;
  final String subtitle;
  final RoomZone zone;
  final TileLayoutConfig config;
  final TileCalculationReport report;
  final bool isWallLayout;
  final WallElevationGeometry? elevation;

  const _TileSheetSpec({
    required this.title,
    required this.subtitle,
    required this.zone,
    required this.config,
    required this.report,
    required this.isWallLayout,
    this.elevation,
  });
}

/// Native multi-page vector PDF exporter (ГОСТ 21.1101) via `package:pdf`.
abstract final class PdfExporter {
  static Future<PdfFontBundle>? _cachedFontsFuture;

  static Future<PdfFontBundle> loadDefaultFonts() {
    return _cachedFontsFuture ??= _loadDefaultFontsImpl();
  }

  static Future<PdfFontBundle> _loadDefaultFontsImpl() async {
    final reg = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
    final bold = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    return PdfFontBundle.fromByteData(
      regularBytes: reg,
      boldBytes: bold,
    );
  }

  static Future<Uint8List> exportProjectAlbumPdf(
    ProjectDocument doc, {
    String projectName = 'Квартира / Объект',
    String stage = 'РД',
    Map<String, String> textureLabels = const {},
    PdfFontBundle? fonts,
    DateTime? exportDate,
    bool includeCoverPage = false,
  }) async {
    final resolvedFonts = fonts ?? await loadDefaultFonts();
    final dateStr = _formatDate(exportDate ?? DateTime.now());
    final pdf = pw.Document(
      title: 'Рабочий проект: $projectName',
      author: 'floor_plan_lab CAD',
      creator: 'floor_plan_lab CAD',
      theme: pw.ThemeData.withFont(
        base: resolvedFonts.regular,
        bold: resolvedFonts.bold,
        italic: resolvedFonts.regular,
        boldItalic: resolvedFonts.bold,
      ),
    );

    final estimate = EstimateCalculator.calculate(
      doc,
      textureLabels: textureLabels,
      useClearInternalLength: true,
    );
    final wallGeos = doc.walls.map((w) => w.toGeo()).toList();
    final bounds = _computePlanBounds(doc);

    // Precompute tile sheets (Floor + Perimeter Wall + Individual Walls)
    final tileSheets = <_TileSheetSpec>[];
    for (final z in doc.zones) {
      if (z.tileConfig != null && z.effectiveFloorPolygon.length >= 3) {
        final cfg = z.tileConfig!;
        final report = TileLayoutCalculator.calculate(
          z.effectiveFloorPolygon,
          cfg,
          holes: z.holes,
          outerCornersCount: cfg.extraOuterCornersCount,
        );
        tileSheets.add(
          _TileSheetSpec(
            title: 'Раскладка плитки пола: ${z.name}',
            subtitle: 'Зона: ${z.name} • ${z.areaSqM.toStringAsFixed(2)} м²',
            zone: z,
            config: cfg,
            report: report,
            isWallLayout: false,
          ),
        );
      }
      if (z.wallTileConfig != null) {
        final cfg = z.wallTileConfig!;
        final elev = TileElevationBuilder.buildForRoomPerimeter(
          zone: z,
          allWalls: doc.walls,
          allOpenings: doc.openings,
          wallHeightMeters: doc.wallHeightMeters,
          obstacles: cfg.obstacles,
          constructives: doc.constructiveElements,
        );
        if (elev.boundaryPolygon.length >= 3) {
          final report = TileLayoutCalculator.calculate(
            elev.boundaryPolygon,
            cfg,
            holes: elev.holes,
            outerCornersCount:
                elev.outerCornersCount + cfg.extraOuterCornersCount,
          );
          tileSheets.add(
            _TileSheetSpec(
              title: 'Развёртка плитки стен: ${z.name}',
              subtitle: 'Периметр стен зоны «${z.name}»',
              zone: z,
              config: cfg,
              report: report,
              isWallLayout: true,
              elevation: elev,
            ),
          );
        }
      }
    }
    for (int wi = 0; wi < doc.walls.length; wi++) {
      final w = doc.walls[wi];
      if (w.tileConfig == null) continue;
      final cfg = w.tileConfig!;
      final elev = TileElevationBuilder.buildForSingleWall(
        wall: w,
        allWalls: doc.walls,
        allOpenings: doc.openings,
        wallHeightMeters: doc.wallHeightMeters,
        obstacles: cfg.obstacles,
      );
      if (elev.boundaryPolygon.length >= 3) {
        final report = TileLayoutCalculator.calculate(
          elev.boundaryPolygon,
          cfg,
          holes: elev.holes,
          outerCornersCount: elev.outerCornersCount + cfg.extraOuterCornersCount,
        );
        final dummyZone = RoomZone(
          id: 'wall_${w.id}',
          name: 'Стена №${wi + 1}',
          polygon: elev.boundaryPolygon,
          colorArgb: 0xFF0D9488,
          tileConfig: cfg,
        );
        tileSheets.add(
          _TileSheetSpec(
            title: 'Развёртка плитки: Стена №${wi + 1}',
            subtitle:
                'Длина в свету: ${WallDeductions.calcWallInternalLength(wallGeos[wi], wallGeos).toStringAsFixed(2)} м',
            zone: dummyZone,
            config: cfg,
            report: report,
            isWallLayout: true,
            elevation: elev,
          ),
        );
      }
    }

    const int maxZonesOnPlanSheet = 14;
    const int maxZonesPerAnnexSheet = 24;
    final int extraExplPages = doc.zones.length > maxZonesOnPlanSheet
        ? ((doc.zones.length - maxZonesOnPlanSheet) / maxZonesPerAnnexSheet).ceil()
        : 0;
    final int extraFloorPages = doc.zones.length > maxZonesOnPlanSheet
        ? ((doc.zones.length - maxZonesOnPlanSheet) / maxZonesPerAnnexSheet).ceil()
        : 0;

    final bool hasEngineeringSheet =
        doc.engineeringItems.isNotEmpty || doc.heatedFloorZones.isNotEmpty;

    // Pages: [Cover Sheet (0)] + Pages 1..4 + Page 5 (Floor overview) + Annexes + tileSheets + [Engineering] + Page Final (Estimate)
    final totalSheets = (includeCoverPage ? 1 : 0) +
        6 +
        extraExplPages +
        extraFloorPages +
        tileSheets.length +
        (hasEngineeringSheet ? 1 : 0);
    int sheetNum = 1;

    // ------------------------------------------------------------------
    // PAGE 0: ТИТУЛЬНЫЙ ЛИСТ / ОБЛОЖКА ДИЗАЙН-ПРОЕКТА (ОПЦИОНАЛЬНО)
    // ------------------------------------------------------------------
    if (includeCoverPage) {
      final totalLivingArea = doc.zones.fold<double>(0.0, (s, z) => s + z.areaSqM);
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(16 * PdfPageFormat.mm),
          build: (ctx) {
            return pw.Container(
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.blueGrey800, width: 2.0),
                color: PdfColors.white,
              ),
              padding: const pw.EdgeInsets.all(24 * PdfPageFormat.mm),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'ДИЗАЙН-ПРОЕКТ ИНТЕРЬЕРА',
                        style: pw.TextStyle(
                          fontSize: 14,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blueGrey700,
                          letterSpacing: 2.0,
                        ),
                      ),
                      pw.Text(
                        'СТАДИЯ $stage',
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blueGrey500,
                        ),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 18),
                  pw.Container(height: 2, color: PdfColors.blueGrey800),
                  pw.Spacer(),
                  pw.Text(
                    projectName,
                    style: pw.TextStyle(
                      fontSize: 28,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blueGrey900,
                    ),
                  ),
                  pw.SizedBox(height: 10),
                  pw.Text(
                    'Архитектурно-планировочные решения • Электрика • Инженерия • Ведомость материалов',
                    style: const pw.TextStyle(
                      fontSize: 12,
                      color: PdfColors.blueGrey700,
                    ),
                  ),
                  pw.SizedBox(height: 16),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.blueGrey50,
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                      border: pw.Border.all(color: PdfColors.blueGrey200, width: 0.8),
                    ),
                    child: pw.Row(
                      mainAxisSize: pw.MainAxisSize.min,
                      children: [
                        pw.Text(
                          'Общая площадь: ',
                          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey800),
                        ),
                        pw.Text(
                          '${totalLivingArea.toStringAsFixed(2)} м²',
                          style: const pw.TextStyle(fontSize: 11, color: PdfColors.blueGrey700),
                        ),
                        pw.SizedBox(width: 20),
                        pw.Text(
                          'Помещений: ',
                          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey800),
                        ),
                        pw.Text(
                          '${doc.zones.length}',
                          style: const pw.TextStyle(fontSize: 11, color: PdfColors.blueGrey700),
                        ),
                        pw.SizedBox(width: 20),
                        pw.Text(
                          'Листов в альбоме: ',
                          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey800),
                        ),
                        pw.Text(
                          '$totalSheets',
                          style: const pw.TextStyle(fontSize: 11, color: PdfColors.blueGrey700),
                        ),
                      ],
                    ),
                  ),
                  pw.Spacer(),
                  pw.Container(height: 1, color: PdfColors.blueGrey300),
                  pw.SizedBox(height: 12),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'floor_plan_lab CAD Pro • Экспорт дизайн-альбома',
                        style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
                      ),
                      pw.Text(
                        dateStr,
                        style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      );
    }

    // ------------------------------------------------------------------
    // PAGE 1: ОБМЕРНЫЙ ПЛАН («В СВЕТУ») + ЭКСПЛИКАЦИЯ
    // ------------------------------------------------------------------
    final totalArea = doc.zones.fold<double>(0.0, (s, z) => s + z.areaSqM);
    final totalGross = doc.zones.fold<double>(0.0, (s, z) => s + z.grossAreaSqM);
    final totalPerim = doc.zones.fold<double>(0.0, (s, z) => s + z.perimeterM);
    final allExplRows = <List<String>>[
      for (int i = 0; i < doc.zones.length; i++)
        [
          '${i + 1}',
          doc.zones[i].name,
          doc.zones[i].areaSqM.toStringAsFixed(2),
          doc.zones[i].grossAreaSqM.toStringAsFixed(2),
          doc.zones[i].perimeterM.toStringAsFixed(2),
        ],
    ];
    final explTotalRow = [
      'Σ',
      'Итого (${doc.zones.length} пом.)',
      totalArea.toStringAsFixed(2),
      totalGross.toStringAsFixed(2),
      totalPerim.toStringAsFixed(2),
    ];

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.fromLTRB(
          20 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
        ),
        build: (ctx) {
          final regFont = resolvedFonts.regular.getFont(ctx);
          final boldFont = resolvedFonts.bold.getFont(ctx);
          const double drawW = 485.0;
          const double drawH = 420.0;
          final scaleFit = _computeArchitecturalScale(bounds, drawW, drawH);

          final pageExplRows = <List<String>>[
            ...allExplRows.take(maxZonesOnPlanSheet),
            explTotalRow,
          ];

          return _buildGostSheetFrame(
            sheetTitle: 'Обмерный план (размеры «в свету») и экспликация',
            objectName: projectName,
            stage: stage,
            scaleLabel: scaleFit.label,
            sheetNumber: sheetNum++,
            totalSheets: totalSheets,
            dateStr: dateStr,
            content: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: drawW,
                  height: drawH,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
                  ),
                  child: pw.CustomPaint(
                    size: const PdfPoint(drawW, drawH),
                    painter: (canvas, size) {
                      _paintPlanVector(
                        canvas,
                        size,
                        doc: doc,
                        wallGeos: wallGeos,
                        bounds: bounds,
                        scaleFit: scaleFit,
                        regFont: regFont,
                        boldFont: boldFont,
                        mode: _PlanSheetMode.measured,
                      );
                    },
                  ),
                ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Экспликация помещений',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 9.5,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      if (doc.zones.isEmpty)
                        pw.Text(
                          'Замкнутые помещения не заданы.',
                          style: const pw.TextStyle(
                            fontSize: 8,
                            color: PdfColors.grey700,
                          ),
                        )
                      else
                        pw.TableHelper.fromTextArray(
                          headers: const ['№', 'Помещение', 'Нетто', 'Брутто', 'P, м'],
                          data: pageExplRows,
                          headerStyle: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 7.5,
                          ),
                          cellStyle: const pw.TextStyle(fontSize: 7.5),
                          headerDecoration: const pw.BoxDecoration(
                            color: PdfColors.grey200,
                          ),
                          cellAlignment: pw.Alignment.centerLeft,
                          cellPadding: const pw.EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 3,
                          ),
                        ),
                      if (doc.zones.length > maxZonesOnPlanSheet)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 4),
                          child: pw.Text(
                            '... ещё ${doc.zones.length - maxZonesOnPlanSheet} пом. — см. продолжение экспликации на след. листе.',
                            style: const pw.TextStyle(
                              fontSize: 7.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ),
                      pw.SizedBox(height: 10),
                      pw.Text(
                        'Общие данные:\n'
                        '• Высота потолков: ${doc.wallHeightMeters.toStringAsFixed(2)} м\n'
                        '• Суммарная длина стен (ось): ${estimate.totalWallCenterlinePerimeterM.toStringAsFixed(2)} м\n'
                        '• Длина стен «в свету»: ${estimate.totalWallClearLengthM.toStringAsFixed(2)} м\n'
                        '• Дверей / Окон: ${estimate.doorsCount} / ${estimate.windowsCount} шт.',
                        style: const pw.TextStyle(fontSize: 8, lineSpacing: 2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    for (int offset = maxZonesOnPlanSheet;
        offset < allExplRows.length;
        offset += maxZonesPerAnnexSheet) {
      final chunk = allExplRows
          .sublist(
            offset,
            math.min(offset + maxZonesPerAnnexSheet, allExplRows.length),
          )
          .toList();
      final isLastChunk = offset + maxZonesPerAnnexSheet >= allExplRows.length;
      if (isLastChunk) {
        chunk.add(explTotalRow);
      }
      final currentSheet = sheetNum++;
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.fromLTRB(
            20 * PdfPageFormat.mm,
            6 * PdfPageFormat.mm,
            6 * PdfPageFormat.mm,
            6 * PdfPageFormat.mm,
          ),
          build: (ctx) => _buildGostSheetFrame(
            sheetTitle: 'Экспликация помещений (продолжение)',
            objectName: projectName,
            stage: stage,
            scaleLabel: '—',
            sheetNumber: currentSheet,
            totalSheets: totalSheets,
            dateStr: dateStr,
            content: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Экспликация помещений — продолжение (поз. ${offset + 1}–${math.min(offset + maxZonesPerAnnexSheet, allExplRows.length)} из ${allExplRows.length})',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 10,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.TableHelper.fromTextArray(
                  headers: const [
                    '№',
                    'Помещение',
                    'Площадь нетто, м²',
                    'Площадь брутто, м²',
                    'Периметр P, м',
                  ],
                  data: chunk,
                  headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 8,
                  ),
                  cellStyle: const pw.TextStyle(fontSize: 8),
                  headerDecoration: const pw.BoxDecoration(
                    color: PdfColors.grey200,
                  ),
                  cellAlignment: pw.Alignment.centerLeft,
                  cellPadding: const pw.EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // ------------------------------------------------------------------
    // PAGE 2: ПЛАН ДЕМОНТАЖА И МОНТАЖА
    // ------------------------------------------------------------------
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.fromLTRB(
          20 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
        ),
        build: (ctx) {
          final regFont = resolvedFonts.regular.getFont(ctx);
          final boldFont = resolvedFonts.bold.getFont(ctx);
          const double drawW = 505.0;
          const double drawH = 420.0;
          final scaleFit = _computeArchitecturalScale(bounds, drawW, drawH);

          double lenExist = 0, lenDemo = 0, lenNew = 0;
          double areaExist = 0, areaDemo = 0, areaNew = 0;
          for (final w in doc.walls) {
            final l = w.lengthInMeters;
            final a = l * doc.wallHeightMeters;
            switch (w.status) {
              case RenovationStatus.existing:
                lenExist += l;
                areaExist += a;
                break;
              case RenovationStatus.demolish:
                lenDemo += l;
                areaDemo += a;
                break;
              case RenovationStatus.newBuild:
                lenNew += l;
                areaNew += a;
                break;
            }
          }

          return _buildGostSheetFrame(
            sheetTitle: 'План демонтажа и монтажа перегородок',
            objectName: projectName,
            stage: stage,
            scaleLabel: scaleFit.label,
            sheetNumber: sheetNum++,
            totalSheets: totalSheets,
            dateStr: dateStr,
            content: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: drawW,
                  height: drawH,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
                  ),
                  child: pw.CustomPaint(
                    size: const PdfPoint(drawW, drawH),
                    painter: (canvas, size) {
                      _paintPlanVector(
                        canvas,
                        size,
                        doc: doc,
                        wallGeos: wallGeos,
                        bounds: bounds,
                        scaleFit: scaleFit,
                        regFont: regFont,
                        boldFont: boldFont,
                        mode: _PlanSheetMode.renovation,
                      );
                    },
                  ),
                ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Условные обозначения',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 9.5,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      _legendChip('Существующие стены', const PdfColor.fromInt(0xFF334155)),
                      pw.SizedBox(height: 4),
                      _legendChip('Демонтируемые стены (пунктир)', const PdfColor.fromInt(0xFFDC2626)),
                      pw.SizedBox(height: 4),
                      _legendChip('Возводимые (монтаж)', const PdfColor.fromInt(0xFF16A34A)),
                      pw.SizedBox(height: 12),
                      pw.Text(
                        'Ведомость объёмов работ',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 9.5,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.TableHelper.fromTextArray(
                        headers: const ['Статус', 'Длина, м', 'S (одна стор.), м²'],
                        data: [
                          ['Существующие', lenExist.toStringAsFixed(2), areaExist.toStringAsFixed(2)],
                          ['Демонтаж', lenDemo.toStringAsFixed(2), areaDemo.toStringAsFixed(2)],
                          ['Монтаж', lenNew.toStringAsFixed(2), areaNew.toStringAsFixed(2)],
                        ],
                        headerStyle: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 7.5,
                        ),
                        cellStyle: const pw.TextStyle(fontSize: 7.5),
                        headerDecoration: const pw.BoxDecoration(
                          color: PdfColors.grey200,
                        ),
                        cellPadding: const pw.EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    // ------------------------------------------------------------------
    // PAGE 3: ПЛАН РАССТАНОВКИ МЕБЕЛИ И ПРОХОДОВ
    // ------------------------------------------------------------------
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.fromLTRB(
          20 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
        ),
        build: (ctx) {
          final regFont = resolvedFonts.regular.getFont(ctx);
          final boldFont = resolvedFonts.bold.getFont(ctx);
          const double drawW = 485.0;
          const double drawH = 420.0;
          final scaleFit = _computeArchitecturalScale(bounds, drawW, drawH);

          final furnRows = <List<String>>[
            for (int i = 0; i < doc.objects.length && i < 22; i++)
              [
                '${i + 1}',
                doc.objects[i].name,
                '${doc.objects[i].widthMeters.toStringAsFixed(2)}×${doc.objects[i].depthMeters.toStringAsFixed(2)}×${doc.objects[i].heightMeters.toStringAsFixed(2)}',
              ],
          ];

          return _buildGostSheetFrame(
            sheetTitle: 'План расстановки мебели, сантехники и проходов',
            objectName: projectName,
            stage: stage,
            scaleLabel: scaleFit.label,
            sheetNumber: sheetNum++,
            totalSheets: totalSheets,
            dateStr: dateStr,
            content: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: drawW,
                  height: drawH,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
                  ),
                  child: pw.CustomPaint(
                    size: const PdfPoint(drawW, drawH),
                    painter: (canvas, size) {
                      _paintPlanVector(
                        canvas,
                        size,
                        doc: doc,
                        wallGeos: wallGeos,
                        bounds: bounds,
                        scaleFit: scaleFit,
                        regFont: regFont,
                        boldFont: boldFont,
                        mode: _PlanSheetMode.furniture,
                      );
                    },
                  ),
                ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Спецификация мебели (${doc.objects.length} поз.)',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 9.5,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      if (furnRows.isEmpty)
                        pw.Text(
                          'Мебель и оборудование не размещены.',
                          style: const pw.TextStyle(
                            fontSize: 8,
                            color: PdfColors.grey700,
                          ),
                        )
                      else
                        pw.TableHelper.fromTextArray(
                          headers: const ['№', 'Наименование', 'Ш×Г×В, м'],
                          data: furnRows,
                          headerStyle: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 7.5,
                          ),
                          cellStyle: const pw.TextStyle(fontSize: 7),
                          headerDecoration: const pw.BoxDecoration(
                            color: PdfColors.grey200,
                          ),
                          cellPadding: const pw.EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2.5,
                          ),
                        ),
                      if (doc.objects.length > 22)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 4),
                          child: pw.Text(
                            '... и ещё ${doc.objects.length - 22} поз.',
                            style: const pw.TextStyle(fontSize: 7.5),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    // ------------------------------------------------------------------
    // PAGE 4: ПЛАН ЭЛЕКТРИКИ И ОСВЕЩЕНИЯ
    // ------------------------------------------------------------------
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.fromLTRB(
          20 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
        ),
        build: (ctx) {
          final regFont = resolvedFonts.regular.getFont(ctx);
          final boldFont = resolvedFonts.bold.getFont(ctx);
          const double drawW = 485.0;
          const double drawH = 420.0;
          final scaleFit = _computeArchitecturalScale(bounds, drawW, drawH);

          final grouped = <String, ({ElectricalType type, String name, String group, double hMm, int count})>{};
          for (final item in doc.electricalItems) {
            final key = '${item.type.name}|${item.name}|${item.groupLabel}|${item.heightFromFloorMm.round()}';
            final prev = grouped[key];
            if (prev == null) {
              grouped[key] = (
                type: item.type,
                name: item.name,
                group: item.groupLabel.isEmpty ? '—' : item.groupLabel,
                hMm: item.heightFromFloorMm,
                count: 1,
              );
            } else {
              grouped[key] = (
                type: prev.type,
                name: prev.name,
                group: prev.group,
                hMm: prev.hMm,
                count: prev.count + 1,
              );
            }
          }

          final elecRows = grouped.values
              .map(
                (g) => [
                  g.name,
                  g.group,
                  'h=${g.hMm.round()}',
                  '${g.count}',
                ],
              )
              .take(20)
              .toList();

          return _buildGostSheetFrame(
            sheetTitle: 'План электрики, розеток, выключателей и освещения',
            objectName: projectName,
            stage: stage,
            scaleLabel: scaleFit.label,
            sheetNumber: sheetNum++,
            totalSheets: totalSheets,
            dateStr: dateStr,
            content: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: drawW,
                  height: drawH,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
                  ),
                  child: pw.CustomPaint(
                    size: const PdfPoint(drawW, drawH),
                    painter: (canvas, size) {
                      _paintPlanVector(
                        canvas,
                        size,
                        doc: doc,
                        wallGeos: wallGeos,
                        bounds: bounds,
                        scaleFit: scaleFit,
                        regFont: regFont,
                        boldFont: boldFont,
                        mode: _PlanSheetMode.electrical,
                      );
                    },
                  ),
                ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Условные обозначения ГОСТ',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 9,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      _legendChip('Розетка 220V (привязка к стене)', const PdfColor.fromInt(0xFF0284C7)),
                      pw.SizedBox(height: 3),
                      _legendChip('Выключатель (h=900 мм)', const PdfColor.fromInt(0xFF059669)),
                      pw.SizedBox(height: 3),
                      _legendChip('Светильник / Спот / Бра', const PdfColor.fromInt(0xFFD97706)),
                      pw.SizedBox(height: 8),
                      pw.Text(
                        'Спецификация (Р/В/С: ${estimate.socketsCount}/${estimate.switchesCount}/${estimate.lightsCount})',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 8.5,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      if (elecRows.isEmpty)
                        pw.Text(
                          'Элементы электрики не добавлены.',
                          style: const pw.TextStyle(
                            fontSize: 8,
                            color: PdfColors.grey700,
                          ),
                        )
                      else
                        pw.TableHelper.fromTextArray(
                          headers: const ['Элемент', 'Группа', 'Высота', 'Кол-во'],
                          data: elecRows,
                          headerStyle: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 7.5,
                          ),
                          cellStyle: const pw.TextStyle(fontSize: 7),
                          headerDecoration: const pw.BoxDecoration(
                            color: PdfColors.grey200,
                          ),
                          cellPadding: const pw.EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2.5,
                          ),
                        ),
                      if (estimate.electricalPro != null &&
                          estimate.electricalPro!.totalCableM > 0.01) ...[
                        pw.SizedBox(height: 6),
                        pw.Text(
                          'Электрика PRO (Трассы и Щит DIN)',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 8.5,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'ВВГнг-LS 3×1.5: ${estimate.electricalPro!.cable3x15M.toStringAsFixed(1)} м • '
                          '3×2.5: ${estimate.electricalPro!.cable3x25M.toStringAsFixed(1)} м • '
                          '3×6: ${estimate.electricalPro!.cable3x6M.toStringAsFixed(1)} м\n'
                          'Штробление: ${estimate.electricalPro!.chasingMeters.toStringAsFixed(1)} м.п. • '
                          'Подрозетники: ${estimate.electricalPro!.backboxes.totalBackboxes} шт.\n'
                          'Щит DIN: ${estimate.electricalPro!.dinPanel.enclosureModules} мод. '
                          '(занято ${estimate.electricalPro!.dinPanel.usedModules}, резерв ${estimate.electricalPro!.dinPanel.reserveModules})',
                          style: const pw.TextStyle(fontSize: 7.2),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    // ------------------------------------------------------------------
    // PAGE 5: ПЛАН ПОЛОВ И НАПОЛЬНЫХ ПОКРЫТИЙ
    // ------------------------------------------------------------------
    final allFloorRows = <List<String>>[
      for (final z in doc.zones)
        [
          z.name,
          z.tileConfig != null
              ? 'Плитка ${z.tileConfig!.tileWidthMm.round()}×${z.tileConfig!.tileHeightMm.round()}'
              : (z.textureId != null
                  ? (textureLabels[z.textureId!] ??
                      kTextureItemDisplayNamesRu[z.textureId!.split('/').last] ??
                      z.textureId!.split('/').last)
                  : 'Базовое покрытие'),
          '${z.areaSqM.toStringAsFixed(2)} м²',
        ],
    ];

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.fromLTRB(
          20 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
          6 * PdfPageFormat.mm,
        ),
        build: (ctx) {
          final regFont = resolvedFonts.regular.getFont(ctx);
          final boldFont = resolvedFonts.bold.getFont(ctx);
          const double drawW = 485.0;
          const double drawH = 420.0;
          final scaleFit = _computeArchitecturalScale(bounds, drawW, drawH);

          final pageFloorRows =
              allFloorRows.take(maxZonesOnPlanSheet).toList();

          return _buildGostSheetFrame(
            sheetTitle: 'План полов, покрытий и плинтуса',
            objectName: projectName,
            stage: stage,
            scaleLabel: scaleFit.label,
            sheetNumber: sheetNum++,
            totalSheets: totalSheets,
            dateStr: dateStr,
            content: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: drawW,
                  height: drawH,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
                  ),
                  child: pw.CustomPaint(
                    size: const PdfPoint(drawW, drawH),
                    painter: (canvas, size) {
                      _paintPlanVector(
                        canvas,
                        size,
                        doc: doc,
                        wallGeos: wallGeos,
                        bounds: bounds,
                        scaleFit: scaleFit,
                        regFont: regFont,
                        boldFont: boldFont,
                        mode: _PlanSheetMode.floors,
                      );
                    },
                  ),
                ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Экспликация полов',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 9.5,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      if (pageFloorRows.isEmpty)
                        pw.Text(
                          'Зоны пола не заданы.',
                          style: const pw.TextStyle(fontSize: 8),
                        )
                      else
                        pw.TableHelper.fromTextArray(
                          headers: const ['Помещение', 'Покрытие', 'Площадь'],
                          data: pageFloorRows,
                          headerStyle: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 7.5,
                          ),
                          cellStyle: const pw.TextStyle(fontSize: 7.5),
                          headerDecoration: const pw.BoxDecoration(
                            color: PdfColors.grey200,
                          ),
                          cellPadding: const pw.EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 3,
                          ),
                        ),
                      if (allFloorRows.length > maxZonesOnPlanSheet)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 4),
                          child: pw.Text(
                            '... ещё ${allFloorRows.length - maxZonesOnPlanSheet} зон(ы) — см. продолжение на след. листе.',
                            style: const pw.TextStyle(
                              fontSize: 7.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ),
                      pw.SizedBox(height: 10),
                      pw.Text(
                        'Итого полы (нетто): ${estimate.netFloorAreaSqM.toStringAsFixed(2)} м²\n'
                        'Плинтус напольный (за вычетом дверей): ${estimate.netSkirtingM.toStringAsFixed(2)} пог. м',
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    for (int offset = maxZonesOnPlanSheet;
        offset < allFloorRows.length;
        offset += maxZonesPerAnnexSheet) {
      final chunk = allFloorRows.sublist(
        offset,
        math.min(offset + maxZonesPerAnnexSheet, allFloorRows.length),
      );
      final currentSheet = sheetNum++;
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.fromLTRB(
            20 * PdfPageFormat.mm,
            6 * PdfPageFormat.mm,
            6 * PdfPageFormat.mm,
            6 * PdfPageFormat.mm,
          ),
          build: (ctx) => _buildGostSheetFrame(
            sheetTitle: 'Экспликация полов (продолжение)',
            objectName: projectName,
            stage: stage,
            scaleLabel: '—',
            sheetNumber: currentSheet,
            totalSheets: totalSheets,
            dateStr: dateStr,
            content: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Экспликация полов — продолжение (поз. ${offset + 1}–${math.min(offset + maxZonesPerAnnexSheet, allFloorRows.length)} из ${allFloorRows.length})',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 10,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.TableHelper.fromTextArray(
                  headers: const ['Помещение', 'Напольное покрытие', 'Площадь, м²'],
                  data: chunk,
                  headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 8,
                  ),
                  cellStyle: const pw.TextStyle(fontSize: 8),
                  headerDecoration: const pw.BoxDecoration(
                    color: PdfColors.grey200,
                  ),
                  cellPadding: const pw.EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // ------------------------------------------------------------------
    // PAGE 5+: РАЗВЁРТКИ И КАРТЫ РАСКЛАДКИ ПЛИТКИ (если настроены)
    // ------------------------------------------------------------------
    for (final spec in tileSheets) {
      pdf.addPage(
        _buildTileSheetPage(
          spec: spec,
          fonts: resolvedFonts,
          projectName: projectName,
          stage: stage,
          sheetNumber: sheetNum++,
          totalSheets: totalSheets,
          dateStr: dateStr,
        ),
      );
    }

    if (hasEngineeringSheet) {
      final eng = estimate.engineering;
      final engRows = <List<String>>[
        for (final hf in doc.heatedFloorZones)
          [
            hf.name,
            'Тёплый пол',
            '${hf.netAreaSqM.toStringAsFixed(2)} м²',
            '${hf.totalWatts.round()} Вт',
          ],
        for (final item in doc.engineeringItems)
          [
            item.name,
            item.system.name,
            item.endPosition != null
                ? '${item.lengthMeters.toStringAsFixed(2)} м'
                : 'Ø${item.diameterMm.round()} мм',
            item.kind == EngineeringKind.pipeDrain50
                ? '${item.slopeCmPerM.toStringAsFixed(1)} см/м'
                : (item.powerWatts > 0 ? '${item.powerWatts.round()} Вт' : '—'),
          ],
      ];

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.fromLTRB(
            20 * PdfPageFormat.mm,
            6 * PdfPageFormat.mm,
            6 * PdfPageFormat.mm,
            6 * PdfPageFormat.mm,
          ),
          build: (ctx) {
            final regFont = resolvedFonts.regular.getFont(ctx);
            final boldFont = resolvedFonts.bold.getFont(ctx);
            const double drawW = 485.0;
            const double drawH = 420.0;
            final scaleFit = _computeArchitecturalScale(bounds, drawW, drawH);

            return _buildGostSheetFrame(
              sheetTitle: 'План инженерных сетей (ВК, Тёплый пол, ОВиК)',
              objectName: projectName,
              stage: stage,
              scaleLabel: scaleFit.label,
              sheetNumber: sheetNum++,
              totalSheets: totalSheets,
              dateStr: dateStr,
              content: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(
                    width: drawW,
                    height: drawH,
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
                    ),
                    child: pw.CustomPaint(
                      size: const PdfPoint(drawW, drawH),
                      painter: (canvas, size) {
                        _paintPlanVector(
                          canvas,
                          size,
                          doc: doc,
                          wallGeos: wallGeos,
                          bounds: bounds,
                          scaleFit: scaleFit,
                          regFont: regFont,
                          boldFont: boldFont,
                          mode: _PlanSheetMode.engineering,
                        );
                      },
                    ),
                  ),
                  pw.SizedBox(width: 10),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'Инженерные системы',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 9,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        if (eng != null)
                          pw.Text(
                            'Коллектор выводов: ${eng.manifoldOutletsCount}\n'
                            'Тёплый пол: ${eng.heatedFloorNetAreaSqM.toStringAsFixed(2)} м² (${eng.heatedFloorTotalWatts.round()} Вт)\n'
                            'Радиаторы: ${eng.radiatorsCount} шт. (${eng.radiatorsTotalWatts.round()} Вт) • Сплит: ${eng.splitIndoorCount}',
                            style: const pw.TextStyle(fontSize: 7.5),
                          ),
                        pw.SizedBox(height: 6),
                        if (engRows.isNotEmpty)
                          pw.TableHelper.fromTextArray(
                            headers: const ['Узел / Контур', 'Система', 'Параметр', 'Нагр./Уклон'],
                            data: engRows.take(20).toList(),
                            headerStyle: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 7.5,
                            ),
                            cellStyle: const pw.TextStyle(fontSize: 7),
                            headerDecoration: const pw.BoxDecoration(
                              color: PdfColors.grey200,
                            ),
                            cellPadding: const pw.EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    }

    // ------------------------------------------------------------------
    // FINAL PAGE: СВОДНАЯ ВЕДОМОСТЬ ОТДЕЛКИ СТЕН («ПИРОГ» А/Б) И СМЕТА
    // ------------------------------------------------------------------
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.fromLTRB(
          20 * PdfPageFormat.mm,
          8 * PdfPageFormat.mm,
          8 * PdfPageFormat.mm,
          8 * PdfPageFormat.mm,
        ),
        header: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 4),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.black, width: 0.8),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Сводная ведомость отделки стен («пирог» А/Б) и смета материалов',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
              ),
              pw.Text(
                '$projectName • Стадия $stage • Лист $sheetNum ($dateStr)',
                style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
              ),
            ],
          ),
        ),
        build: (ctx) {
          final wallScheduleRows = <List<String>>[];
          for (int i = 0; i < doc.walls.length; i++) {
            final w = doc.walls[i];
            final clearM = WallDeductions.calcWallInternalLength(wallGeos[i], wallGeos);
            String describeSide(List layers, String? tex) {
              final enabled = layers.where((l) => l.enabled == true).toList();
              final lStr = enabled.isEmpty
                  ? 'Без слоёв'
                  : enabled
                      .map((l) => '${l.name} (${l.thicknessMm.round()}мм)')
                      .join(' + ');
              final tName = tex != null
                  ? (textureLabels[tex] ??
                      kTextureItemDisplayNamesRu[tex.split('/').last] ??
                      tex.split('/').last)
                  : '—';
              return '$lStr | Текст.: $tName';
            }

            wallScheduleRows.add([
              'С-${i + 1}',
              '${clearM.toStringAsFixed(2)} м',
              '${w.thicknessCm.round()} см',
              describeSide(w.layersSideA, w.textureSideA),
              describeSide(w.layersSideB, w.textureSideB),
            ]);
          }

          return [
            pw.SizedBox(height: 6),
            pw.Text(
              '1. Сводные показатели объекта',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5),
            ),
            pw.SizedBox(height: 4),
            pw.TableHelper.fromTextArray(
              headers: const [
                'Полы нетто, м²',
                'Плинтус, м',
                'Стены (ось / свету), м',
                'Отделка стен брутто, м²',
                'Вычет проёмов, м²',
                'Отделка стен нетто, м²',
                'Стены (нар./внутр.)',
              ],
              data: [
                [
                  estimate.netFloorAreaSqM.toStringAsFixed(2),
                  estimate.netSkirtingM.toStringAsFixed(2),
                  '${estimate.totalWallCenterlinePerimeterM.toStringAsFixed(2)} / ${estimate.totalWallClearLengthM.toStringAsFixed(2)}',
                  estimate.grossWallFinishAreaSqM.toStringAsFixed(2),
                  estimate.totalOpeningsDeductedSqM.toStringAsFixed(2),
                  estimate.netWallFinishAreaSqM.toStringAsFixed(2),
                  '${estimate.exteriorWallsCount} (×1) / ${estimate.interiorWallsCount} (×2)',
                ],
              ],
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 7.5),
              cellStyle: const pw.TextStyle(fontSize: 8),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            ),
            pw.SizedBox(height: 10),
            pw.Text(
              '2. Потребность в материалах слоёв стен («пирог»)',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5),
            ),
            pw.SizedBox(height: 4),
            if (estimate.wallLayerEstimates.isEmpty)
              pw.Text(
                'Слои отделки («пирог») на стенах не активированы.',
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
              )
            else
              pw.TableHelper.fromTextArray(
                headers: const ['Код', 'Материал слоя', 'Площадь отделки, м²', 'Объём материала, м³'],
                data: estimate.wallLayerEstimates
                    .map(
                      (l) => [
                        l.materialCode,
                        l.name,
                        l.totalAreaSqM.toStringAsFixed(2),
                        l.totalVolumeCuM.toStringAsFixed(3),
                      ],
                    )
                    .toList(),
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 7.5),
                cellStyle: const pw.TextStyle(fontSize: 8),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
              ),
            pw.SizedBox(height: 10),
            pw.Text(
              '3. Ведомость отделки стен по сторонам (Сторона А / Сторона Б)',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5),
            ),
            pw.SizedBox(height: 4),
            if (wallScheduleRows.isEmpty)
              pw.Text(
                'Стены в проекте отсутствуют.',
                style: const pw.TextStyle(fontSize: 8),
              )
            else
              pw.TableHelper.fromTextArray(
                headers: const [
                  'Стена',
                  'L в свету',
                  'Основа',
                  'Сторона А (слои / текстура)',
                  'Сторона Б (слои / текстура)',
                ],
                data: wallScheduleRows,
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 7.5),
                cellStyle: const pw.TextStyle(fontSize: 7),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> exportTileLayoutPdf({
    required RoomZone zone,
    required TileLayoutConfig config,
    required TileCalculationReport report,
    bool isWallLayout = false,
    WallElevationGeometry? elevation,
    String projectName = 'Квартира / Объект',
    PdfFontBundle? fonts,
    DateTime? exportDate,
  }) async {
    final resolvedFonts = fonts ?? await loadDefaultFonts();
    final dateStr = _formatDate(exportDate ?? DateTime.now());
    final pdf = pw.Document(
      title: 'Раскладка плитки: ${zone.name}',
      author: 'floor_plan_lab CAD',
      creator: 'floor_plan_lab CAD',
      theme: pw.ThemeData.withFont(
        base: resolvedFonts.regular,
        bold: resolvedFonts.bold,
        italic: resolvedFonts.regular,
        boldItalic: resolvedFonts.bold,
      ),
    );

    final spec = _TileSheetSpec(
      title: isWallLayout
          ? 'Развёртка плитки стен: ${zone.name}'
          : 'Карта раскладки плитки пола: ${zone.name}',
      subtitle:
          'Плитка ${config.tileWidthMm.round()}×${config.tileHeightMm.round()} мм • '
          'Шов ${config.jointWidthMm} мм • ${tilePatternDisplayNameRu(config.pattern)}',
      zone: zone,
      config: config,
      report: report,
      isWallLayout: isWallLayout,
      elevation: elevation,
    );

    pdf.addPage(
      _buildTileSheetPage(
        spec: spec,
        fonts: resolvedFonts,
        projectName: projectName,
        stage: 'РД',
        sheetNumber: 1,
        totalSheets: 1,
        dateStr: dateStr,
      ),
    );

    return pdf.save();
  }

  static pw.Page _buildTileSheetPage({
    required _TileSheetSpec spec,
    required PdfFontBundle fonts,
    required String projectName,
    required String stage,
    required int sheetNumber,
    required int totalSheets,
    required String dateStr,
  }) {
    final boundary = spec.elevation != null
        ? spec.elevation!.boundaryPolygon
        : spec.zone.effectiveFloorPolygon;
    final holes = spec.elevation != null
        ? spec.elevation!.holes
        : spec.zone.holes;
    final bounds = _computePolygonBounds(boundary);

    return pw.Page(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.fromLTRB(
        20 * PdfPageFormat.mm,
        6 * PdfPageFormat.mm,
        6 * PdfPageFormat.mm,
        6 * PdfPageFormat.mm,
      ),
      build: (ctx) {
        final boldFont = fonts.bold.getFont(ctx);
        const double drawW = 470.0;
        const double drawH = 380.0;
        final scaleFit = _computeArchitecturalScale(bounds, drawW, drawH);
        final report = spec.report;
        final cfg = spec.config;
        final totalVisible = math.max(1, report.totalVisiblePieces);

        return _buildGostSheetFrame(
          sheetTitle: spec.title,
          objectName: projectName,
          stage: stage,
          scaleLabel: scaleFit.label,
          sheetNumber: sheetNumber,
          totalSheets: totalSheets,
          dateStr: dateStr,
          content: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    spec.subtitle,
                    style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Container(
                    width: drawW,
                    height: drawH,
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
                    ),
                    child: pw.CustomPaint(
                      size: const PdfPoint(drawW, drawH),
                      painter: (canvas, size) {
                        _paintTileVector(
                          canvas,
                          size,
                          boundary: boundary,
                          holes: holes,
                          config: cfg,
                          report: report,
                          elevation: spec.elevation,
                          bounds: bounds,
                          scaleFit: scaleFit,
                          boldFont: boldFont,
                        );
                      },
                    ),
                  ),
                ],
              ),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Ведомость раскладки и СВП',
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 9.5,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.TableHelper.fromTextArray(
                      headers: const ['Показатель', 'Значение'],
                      data: [
                        ['Площадь нетто', '${report.roomAreaSqM.toStringAsFixed(2)} м²'],
                        [
                          'Заказ (+${cfg.reservePercent.round()}%)',
                          '${report.totalPurchasedTiles} шт (${report.totalBoxes} кор.)',
                        ],
                        ['Плиточный клей', '${report.adhesiveKg.toStringAsFixed(1)} кг'],
                        ['Затирка швов', '${report.groutKg.toStringAsFixed(2)} кг'],
                        [
                          'СВП / Крестики',
                          report.svpClipsCount > 0
                              ? '${report.svpClipsCount} заж. / ${report.svpWedgesCount} кл.'
                              : '${report.crossSpacersCount} шт.',
                        ],
                        ['Стоимость', '${report.totalCostRub.toStringAsFixed(0)} руб.'],
                      ],
                      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 7.5),
                      cellStyle: const pw.TextStyle(fontSize: 7.5),
                      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
                      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2.5),
                    ),
                    pw.SizedBox(height: 8),
                    pw.Text(
                      'Статистика подрезки',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
                    ),
                    pw.SizedBox(height: 4),
                    pw.TableHelper.fromTextArray(
                      headers: const ['Категория', 'Шт', 'Доля'],
                      data: [
                        [
                          'Целая (100%)',
                          '${report.fullTiles}',
                          '${(report.fullTiles / totalVisible * 100).toStringAsFixed(1)}%',
                        ],
                        [
                          'Крупная (>50%)',
                          '${report.largeCuts}',
                          '${(report.largeCuts / totalVisible * 100).toStringAsFixed(1)}%',
                        ],
                        [
                          'Мелкая (<50%)',
                          '${report.smallCuts}',
                          '${(report.smallCuts / totalVisible * 100).toStringAsFixed(1)}%',
                        ],
                        [
                          'Узкая (<50 мм)',
                          '${report.criticalCuts}',
                          '${(report.criticalCuts / totalVisible * 100).toStringAsFixed(1)}%',
                        ],
                      ],
                      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 7.5),
                      cellStyle: const pw.TextStyle(fontSize: 7.5),
                      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
                      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2.5),
                    ),
                    if (report.mitre45LinearMeters > 0 ||
                        report.lProfileLinearMeters > 0 ||
                        report.skirtingLinearMeters > 0) ...[
                      pw.SizedBox(height: 6),
                      pw.Text(
                        'Кромочные узлы:\n'
                        '${report.mitre45LinearMeters > 0 ? "• Запил 45°: ${report.mitre45LinearMeters.toStringAsFixed(2)} пог. м\n" : ""}'
                        '${report.lProfileLinearMeters > 0 ? "• L-профиль: ${report.lProfileLinearMeters.toStringAsFixed(2)} пог. м\n" : ""}'
                        '${report.skirtingLinearMeters > 0 ? "• Плинтус: ${report.skirtingLinearMeters.toStringAsFixed(2)} пог. м (${report.skirtingExtraTilesNeeded} пл.)" : ""}',
                        style: const pw.TextStyle(fontSize: 7.5),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static pw.Widget _legendChip(String label, PdfColor color) {
    return pw.Row(
      children: [
        pw.Container(width: 12, height: 8, color: color),
        pw.SizedBox(width: 6),
        pw.Expanded(
          child: pw.Text(label, style: const pw.TextStyle(fontSize: 7.5)),
        ),
      ],
    );
  }

  static pw.Widget _buildGostSheetFrame({
    required String sheetTitle,
    required String objectName,
    required String stage,
    required String scaleLabel,
    required int sheetNumber,
    required int totalSheets,
    required String dateStr,
    required pw.Widget content,
  }) {
    return pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.black, width: 1.2),
      ),
      padding: const pw.EdgeInsets.all(6),
      child: pw.Column(
        children: [
          pw.Expanded(child: content),
          pw.SizedBox(height: 6),
          // ГОСТ 21.1101 Основная надпись (Штамп)
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Container(
                  height: 44,
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.black, width: 0.8),
                    color: PdfColors.grey100,
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    mainAxisAlignment: pw.MainAxisAlignment.center,
                    children: [
                      pw.Text(
                        'Объект: $objectName',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 8.5,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Лист: $sheetTitle',
                        style: const pw.TextStyle(fontSize: 8),
                      ),
                    ],
                  ),
                ),
              ),
              pw.Container(
                width: 280,
                height: 44,
                child: pw.Table(
                  border: pw.TableBorder.all(color: PdfColors.black, width: 0.8),
                  children: [
                    pw.TableRow(
                      children: [
                        _stampCell('Стадия', bold: true),
                        _stampCell('Масштаб', bold: true),
                        _stampCell('Лист', bold: true),
                        _stampCell('Листов', bold: true),
                        _stampCell('Дата', bold: true),
                      ],
                    ),
                    pw.TableRow(
                      children: [
                        _stampCell(stage),
                        _stampCell(scaleLabel),
                        _stampCell('$sheetNumber'),
                        _stampCell('$totalSheets'),
                        _stampCell(dateStr),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _stampCell(String text, {bool bold = false}) {
    return pw.Container(
      height: 22,
      alignment: pw.Alignment.center,
      padding: const pw.EdgeInsets.symmetric(horizontal: 4),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 7.5,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  static void _paintPlanVector(
    PdfGraphics canvas,
    PdfPoint size, {
    required ProjectDocument doc,
    required List<WallGeo> wallGeos,
    required ({double minX, double minY, double maxX, double maxY}) bounds,
    required ({double scalePtPerCm, double offsetX, double offsetY, String label}) scaleFit,
    required PdfFont regFont,
    required PdfFont boldFont,
    required _PlanSheetMode mode,
  }) {
    final boxH = size.y;
    double px(double wx) => scaleFit.offsetX + (wx - bounds.minX) * scaleFit.scalePtPerCm;
    double py(double wy) =>
        boxH - (scaleFit.offsetY + (wy - bounds.minY) * scaleFit.scalePtPerCm);

    // Light 100cm grid
    canvas
      ..setStrokeColor(const PdfColor.fromInt(0xFFE2E8F0))
      ..setLineWidth(0.35);
    final gx0 = (bounds.minX ~/ 100) * 100.0;
    final gy0 = (bounds.minY ~/ 100) * 100.0;
    for (double x = gx0; x <= bounds.maxX; x += 100.0) {
      canvas
        ..moveTo(px(x), py(bounds.minY))
        ..lineTo(px(x), py(bounds.maxY))
        ..strokePath();
    }
    for (double y = gy0; y <= bounds.maxY; y += 100.0) {
      canvas
        ..moveTo(px(bounds.minX), py(y))
        ..lineTo(px(bounds.maxX), py(y))
        ..strokePath();
    }

    // 1. Room Zones
    for (final z in doc.zones) {
      final poly = z.effectiveFloorPolygon;
      if (poly.length < 3) continue;
      final fillTint = mode == _PlanSheetMode.floors
          ? _blendWithWhite(z.colorArgb, 0.42)
          : _blendWithWhite(z.colorArgb, 0.16);
      canvas.setFillColor(fillTint);
      canvas.setStrokeColor(const PdfColor.fromInt(0xFF94A3B8));
      canvas.setLineWidth(0.5);
      for (int i = 0; i < poly.length; i++) {
        if (i == 0) {
          canvas.moveTo(px(poly[i].x), py(poly[i].y));
        } else {
          canvas.lineTo(px(poly[i].x), py(poly[i].y));
        }
      }
      canvas.closePath();
      for (final h in z.holes) {
        if (h.length < 3) continue;
        for (int i = 0; i < h.length; i++) {
          if (i == 0) {
            canvas.moveTo(px(h[i].x), py(h[i].y));
          } else {
            canvas.lineTo(px(h[i].x), py(h[i].y));
          }
        }
        canvas.closePath();
      }
      canvas.fillAndStrokePath(evenOdd: true);
    }

    // 2. Walls (with deductions + renovation status colors + arc walls)
    final activeWallGeos = mode == _PlanSheetMode.renovation
        ? wallGeos
        : [
            for (int k = 0; k < doc.walls.length; k++)
              if (isStatusVisibleInPhase(
                doc.walls[k].status,
                doc.renovationPhaseFilter,
              ))
                wallGeos[k],
          ];
    for (int i = 0; i < doc.walls.length; i++) {
      final w = doc.walls[i];
      if (mode != _PlanSheetMode.renovation &&
          !isStatusVisibleInPhase(w.status, doc.renovationPhaseFilter)) {
        continue;
      }
      final wGeo = wallGeos[i];

      PdfColor fill = const PdfColor.fromInt(0xFF334155);
      PdfColor stroke = const PdfColor.fromInt(0xFF0F172A);
      bool dashed = false;

      if (mode == _PlanSheetMode.renovation) {
        switch (w.status) {
          case RenovationStatus.existing:
            fill = const PdfColor.fromInt(0xFF475569);
            stroke = const PdfColor.fromInt(0xFF1E293B);
            break;
          case RenovationStatus.demolish:
            fill = const PdfColor.fromInt(0xFFFECACA);
            stroke = const PdfColor.fromInt(0xFFDC2626);
            dashed = true;
            break;
          case RenovationStatus.newBuild:
            fill = const PdfColor.fromInt(0xFF86EFAC);
            stroke = const PdfColor.fromInt(0xFF16A34A);
            break;
        }
      } else if (mode == _PlanSheetMode.electrical) {
        fill = const PdfColor.fromInt(0xFFE2E8F0);
        stroke = const PdfColor.fromInt(0xFF64748B);
      }

      if (w.bulgeFactor.abs() >= 1e-4) {
        final arcPts = TopologyOps.tessellateArcPoints(
          w.start,
          w.end,
          w.bulgeFactor,
        );
        final outerA = <Vec2>[];
        final outerB = <Vec2>[];
        for (int k = 0; k < arcPts.length; k++) {
          final info = TopologyOps.pointOnArcAtT(
            w.start,
            w.end,
            w.bulgeFactor,
            k / (arcPts.length - 1),
          );
          outerA.add(info.point + info.normal * wGeo.halfSideACm);
          outerB.add(info.point - info.normal * wGeo.halfSideBCm);
        }
        final poly = [...outerA, ...outerB.reversed];
        canvas
          ..saveContext()
          ..setFillColor(fill)
          ..setStrokeColor(stroke)
          ..setLineWidth(dashed ? 1.1 : 0.7);
        if (dashed) canvas.setLineDashPattern([4, 3]);
        for (int k = 0; k < poly.length; k++) {
          if (k == 0) {
            canvas.moveTo(px(poly[k].x), py(poly[k].y));
          } else {
            canvas.lineTo(px(poly[k].x), py(poly[k].y));
          }
        }
        canvas
          ..closePath()
          ..fillAndStrokePath()
          ..restoreContext();
        continue;
      }

      final vec = w.end - w.start;
      final len = vec.length;
      if (len < 1e-3) continue;
      final dir = vec / len;
      final norm = dir.perp;

      final ded = WallDeductions.calcWallDeductionsBySide(wGeo, activeWallGeos);
      final sA = math.min(ded.startSideACm, len * 0.48);
      final eA = math.min(ded.endSideACm, len * 0.48);
      final sB = math.min(ded.startSideBCm, len * 0.48);
      final eB = math.min(ded.endSideBCm, len * 0.48);

      final pA1 = w.start + dir * sA + norm * wGeo.halfSideACm;
      final pA2 = w.end - dir * eA + norm * wGeo.halfSideACm;
      final pB2 = w.end - dir * eB - norm * wGeo.halfSideBCm;
      final pB1 = w.start + dir * sB - norm * wGeo.halfSideBCm;

      canvas
        ..saveContext()
        ..setFillColor(fill)
        ..setStrokeColor(stroke)
        ..setLineWidth(dashed ? 1.1 : 0.7);
      if (dashed) {
        canvas.setLineDashPattern([4, 3]);
      }
      canvas
        ..moveTo(px(pA1.x), py(pA1.y))
        ..lineTo(px(pA2.x), py(pA2.y))
        ..lineTo(px(pB2.x), py(pB2.y))
        ..lineTo(px(pB1.x), py(pB1.y))
        ..closePath()
        ..fillAndStrokePath()
        ..restoreContext();
    }

    // 2b. Constructive elements (columns, shafts, niches, ceiling beams)
    for (final c in doc.constructiveElements) {
      if (mode != _PlanSheetMode.renovation &&
          !isStatusVisibleInPhase(c.status, doc.renovationPhaseFilter)) {
        continue;
      }
      final poly = c.toFootprintPolygon();
      if (poly.length < 3) continue;
      canvas
        ..saveContext()
        ..setStrokeColor(
          c.kind == ConstructiveKind.ceilingBeam
              ? const PdfColor.fromInt(0xFFD97706)
              : const PdfColor.fromInt(0xFF0F172A),
        )
        ..setFillColor(const PdfColor.fromInt(0xFF475569))
        ..setLineWidth(0.8);
      if (c.kind == ConstructiveKind.ceilingBeam) {
        canvas.setLineDashPattern([4, 3]);
      }
      for (int k = 0; k < poly.length; k++) {
        if (k == 0) {
          canvas.moveTo(px(poly[k].x), py(poly[k].y));
        } else {
          canvas.lineTo(px(poly[k].x), py(poly[k].y));
        }
      }
      canvas.closePath();
      if (c.kind == ConstructiveKind.ceilingBeam) {
        canvas.strokePath();
      } else {
        canvas.fillAndStrokePath();
      }
      canvas.restoreContext();
    }

    // 3. Openings (Doors + Swing arcs, Windows)
    for (final op in doc.openings) {
      final hostWall = doc.resolveOpeningHostWall(op);
      if (mode != _PlanSheetMode.renovation &&
          (!isStatusVisibleInPhase(op.status, doc.renovationPhaseFilter) ||
              (hostWall != null &&
                  !isStatusVisibleInPhase(
                    hostWall.status,
                    doc.renovationPhaseFilter,
                  )))) {
        continue;
      }
      final wallThick =
          hostWall != null ? hostWall.totalEffectiveThicknessCm : op.depthCm;
      final halfW = op.widthMeters * 50.0;
      final halfT = wallThick / 2.0;
      final cosR = math.cos(op.rotation);
      final sinR = math.sin(op.rotation);

      Vec2 toWorld(double lx, double ly) => Vec2(
            op.position.x + lx * cosR - ly * sinR,
            op.position.y + lx * sinR + ly * cosR,
          );

      final c1 = toWorld(-halfW, -halfT);
      final c2 = toWorld(halfW, -halfT);
      final c3 = toWorld(halfW, halfT);
      final c4 = toWorld(-halfW, halfT);

      canvas
        ..setFillColor(PdfColors.white)
        ..setStrokeColor(
          op.type == OpeningType.door
              ? const PdfColor.fromInt(0xFF92400E)
              : const PdfColor.fromInt(0xFF0284C7),
        )
        ..setLineWidth(0.8)
        ..moveTo(px(c1.x), py(c1.y))
        ..lineTo(px(c2.x), py(c2.y))
        ..lineTo(px(c3.x), py(c3.y))
        ..lineTo(px(c4.x), py(c4.y))
        ..closePath()
        ..fillAndStrokePath();

      if (op.type == OpeningType.door) {
        final dirX = op.flipHorizontal ? -1.0 : 1.0;
        final dirY = op.flipVertical ? -1.0 : 1.0;
        final radius = op.widthMeters * 100.0;
        final hingeLocal = Vec2(-halfW * dirX, 0);
        final tipLocal = Vec2(-halfW * dirX, radius * dirY);
        final hingeW = toWorld(hingeLocal.x, hingeLocal.y);
        final tipW = toWorld(tipLocal.x, tipLocal.y);

        canvas
          ..setStrokeColor(const PdfColor.fromInt(0xFF92400E))
          ..setLineWidth(1.4)
          ..moveTo(px(hingeW.x), py(hingeW.y))
          ..lineTo(px(tipW.x), py(tipW.y))
          ..strokePath();

        // 90-degree swing arc via 18 vector segments (safe in all PDF viewers)
        final startRad = dirX > 0
            ? (dirY > 0 ? 0.0 : -math.pi / 2.0)
            : (dirY > 0 ? math.pi / 2.0 : -math.pi);
        canvas
          ..saveContext()
          ..setStrokeColor(const PdfColor.fromInt(0xFFD97706))
          ..setLineWidth(0.6)
          ..setLineDashPattern([3, 2]);
        for (int s = 0; s <= 18; s++) {
          final a = startRad + (math.pi / 2.0) * (s / 18.0);
          final arcPt = toWorld(
            hingeLocal.x + math.cos(a) * radius,
            hingeLocal.y + math.sin(a) * radius,
          );
          if (s == 0) {
            canvas.moveTo(px(arcPt.x), py(arcPt.y));
          } else {
            canvas.lineTo(px(arcPt.x), py(arcPt.y));
          }
        }
        canvas
          ..strokePath()
          ..restoreContext();
      } else {
        final g1a = toWorld(-halfW, -1.5);
        final g1b = toWorld(halfW, -1.5);
        final g2a = toWorld(-halfW, 1.5);
        final g2b = toWorld(halfW, 1.5);
        canvas
          ..setStrokeColor(const PdfColor.fromInt(0xFF0284C7))
          ..setLineWidth(0.6)
          ..moveTo(px(g1a.x), py(g1a.y))
          ..lineTo(px(g1b.x), py(g1b.y))
          ..strokePath()
          ..moveTo(px(g2a.x), py(g2a.y))
          ..lineTo(px(g2b.x), py(g2b.y))
          ..strokePath();
      }
    }

    // 4. Furniture & Clearances (mode == furniture or measured lightly)
    if (mode == _PlanSheetMode.furniture) {
      for (int oi = 0; oi < doc.objects.length; oi++) {
        final o = doc.objects[oi];
        final hw = o.widthMeters * 50.0;
        final hd = o.depthMeters * 50.0;
        final rad = o.rotationDeg * math.pi / 180.0;
        final cosR = math.cos(rad);
        final sinR = math.sin(rad);
        Vec2 corner(double lx, double ly) => Vec2(
              o.position.x + lx * cosR - ly * sinR,
              o.position.y + lx * sinR + ly * cosR,
            );
        final c1 = corner(-hw, -hd);
        final c2 = corner(hw, -hd);
        final c3 = corner(hw, hd);
        final c4 = corner(-hw, hd);

        canvas
          ..setFillColor(const PdfColor.fromInt(0xFFF1F5F9))
          ..setStrokeColor(const PdfColor.fromInt(0xFF1E293B))
          ..setLineWidth(0.8)
          ..moveTo(px(c1.x), py(c1.y))
          ..lineTo(px(c2.x), py(c2.y))
          ..lineTo(px(c3.x), py(c3.y))
          ..lineTo(px(c4.x), py(c4.y))
          ..closePath()
          ..fillAndStrokePath();

        canvas
          ..setFillColor(const PdfColor.fromInt(0xFF0F172A))
          ..drawString(boldFont, 6.5, '${oi + 1}', px(o.position.x) - 3, py(o.position.y) - 2);

        // Draw ClearanceOps wall distances for furniture passages
        final dists = ClearanceOps.computeFurnitureWallDistances(
          o.toGeo(),
          activeWallGeos,
        );
        void drawClearance(Vec2? wallPt, double? distM, double edgeDx, double edgeDy) {
          if (wallPt == null || distM == null || distM < 0.05) return;
          final edgePt = Vec2(o.position.x + edgeDx, o.position.y + edgeDy);
          canvas
            ..saveContext()
            ..setStrokeColor(const PdfColor.fromInt(0xFF059669))
            ..setLineWidth(0.45)
            ..setLineDashPattern([2, 2])
            ..moveTo(px(edgePt.x), py(edgePt.y))
            ..lineTo(px(wallPt.x), py(wallPt.y))
            ..strokePath()
            ..restoreContext();
          final mid = (edgePt + wallPt) * 0.5;
          canvas
            ..setFillColor(const PdfColor.fromInt(0xFF059669))
            ..drawString(
              regFont,
              5.5,
              UnitFormatter.formatLength(distM, doc.unitFormat, includeUnit: false),
              px(mid.x) - 6,
              py(mid.y) + 2,
            );
        }

        drawClearance(dists.leftWallPt, dists.leftDistM, -dists.halfExtentXCm, 0);
        drawClearance(dists.topWallPt, dists.topDistM, 0, -dists.halfExtentYCm);
      }
    }

    // 5. Electrical Plan
    if (mode == _PlanSheetMode.electrical) {
      final proReport = ElectricalProCalculator.calculate(doc);
      // Orthogonal cable routes
      for (final route in proReport.routes) {
        if (route.points.length < 2) continue;
        canvas
          ..saveContext()
          ..setStrokeColor(PdfColor.fromInt(route.colorArgb))
          ..setLineWidth(0.55)
          ..setLineDashPattern([3, 2]);
        for (int k = 0; k < route.points.length; k++) {
          final p = route.points[k];
          if (k == 0) {
            canvas.moveTo(px(p.x), py(p.y));
          } else {
            canvas.lineTo(px(p.x), py(p.y));
          }
        }
        canvas
          ..strokePath()
          ..restoreContext();
      }
      // Dashed curved switch-to-light link arcs
      for (final sw in doc.electricalItems) {
        if (sw.type != ElectricalType.switchItem) continue;
        final lights =
            ElectricalProCalculator.resolveLinkedLightsForSwitch(doc, sw);
        for (final lt in lights) {
          final ax = px(sw.position.x), ay = py(sw.position.y);
          final bx = px(lt.position.x), by = py(lt.position.y);
          final dx = bx - ax, dy = by - ay;
          final dist = math.sqrt(dx * dx + dy * dy);
          if (dist < 1.0) continue;
          final nx = -dy / dist, ny = dx / dist;
          final cx = (ax + bx) * 0.5 + nx * math.min(28.0, dist * 0.25);
          final cy = (ay + by) * 0.5 + ny * math.min(28.0, dist * 0.25);
          canvas
            ..saveContext()
            ..setStrokeColor(const PdfColor.fromInt(0xFF10B981))
            ..setLineWidth(0.7)
            ..setLineDashPattern([2.5, 2]);
          for (int s = 0; s <= 12; s++) {
            final t = s / 12.0;
            final mt = 1.0 - t;
            final qx = mt * mt * ax + 2 * mt * t * cx + t * t * bx;
            final qy = mt * mt * ay + 2 * mt * t * cy + t * t * by;
            if (s == 0) {
              canvas.moveTo(qx, qy);
            } else {
              canvas.lineTo(qx, qy);
            }
          }
          canvas
            ..strokePath()
            ..restoreContext();
        }
      }
      for (final item in doc.electricalItems) {
        final col = switch (item.type) {
          ElectricalType.socket => const PdfColor.fromInt(0xFF0284C7),
          ElectricalType.switchItem => const PdfColor.fromInt(0xFF059669),
          ElectricalType.light => const PdfColor.fromInt(0xFFD97706),
        };
        final cx = px(item.position.x);
        final cy = py(item.position.y);
        const rPt = 4.0;
        canvas
          ..setFillColor(PdfColors.white)
          ..setStrokeColor(col)
          ..setLineWidth(0.9)
          ..drawEllipse(cx, cy, rPt, rPt)
          ..fillAndStrokePath();

        if (item.type == ElectricalType.light) {
          canvas
            ..moveTo(cx - 2.8, cy - 2.8)
            ..lineTo(cx + 2.8, cy + 2.8)
            ..strokePath()
            ..moveTo(cx - 2.8, cy + 2.8)
            ..lineTo(cx + 2.8, cy - 2.8)
            ..strokePath();
        } else if (item.type == ElectricalType.switchItem) {
          canvas
            ..moveTo(cx, cy)
            ..lineTo(cx + 5.0, cy + 5.0)
            ..strokePath();
        } else {
          canvas
            ..moveTo(cx - rPt, cy)
            ..lineTo(cx + rPt, cy)
            ..strokePath();
        }

        // Wall binding dimension
        if (item.type != ElectricalType.light) {
          final binding = ElectricalSnap.getElectricalWallBinding(
            item.toGeo(),
            activeWallGeos,
            1.0,
          );
          if (binding != null) {
            final cornerPt =
                binding.fromStart ? binding.wall.start : binding.wall.end;
            canvas
              ..saveContext()
              ..setStrokeColor(const PdfColor.fromInt(0xFF64748B))
              ..setLineWidth(0.4)
              ..setLineDashPattern([2, 2])
              ..moveTo(px(cornerPt.x), py(cornerPt.y))
              ..lineTo(cx, cy)
              ..strokePath()
              ..restoreContext();
          }
        }
        final lbl = item.groupLabel.isNotEmpty
            ? '${item.groupLabel} h=${item.heightFromFloorMm.round()}'
            : 'h=${item.heightFromFloorMm.round()}';
        canvas
          ..setFillColor(col)
          ..drawString(boldFont, 5.5, lbl, cx - 10, cy + 6);
      }
    }

    // 5b. Engineering Systems (VK, Heated Floor, HVAC)
    if (mode == _PlanSheetMode.engineering) {
      for (final hf in doc.heatedFloorZones) {
        if (hf.polygon.length < 3) continue;
        canvas
          ..saveContext()
          ..setFillColor(_blendWithWhite(0xFFF97316, 0.25))
          ..setStrokeColor(const PdfColor.fromInt(0xFFEA580C))
          ..setLineWidth(0.8)
          ..setLineDashPattern([3, 2]);
        for (int k = 0; k < hf.polygon.length; k++) {
          final p = hf.polygon[k];
          if (k == 0) {
            canvas.moveTo(px(p.x), py(p.y));
          } else {
            canvas.lineTo(px(p.x), py(p.y));
          }
        }
        canvas
          ..closePath()
          ..fillAndStrokePath()
          ..restoreContext();
      }
      for (final item in doc.engineeringItems) {
        if (!isStatusVisibleInPhase(item.status, doc.renovationPhaseFilter)) {
          continue;
        }
        final col = switch (item.system) {
          EngineeringSystem.plumbing => const PdfColor.fromInt(0xFF0284C7),
          EngineeringSystem.heatedFloor => const PdfColor.fromInt(0xFFEA580C),
          EngineeringSystem.hvac => const PdfColor.fromInt(0xFF7C3AED),
        };
        if (item.endPosition != null) {
          canvas
            ..saveContext()
            ..setStrokeColor(col)
            ..setLineWidth(1.1)
            ..moveTo(px(item.position.x), py(item.position.y))
            ..lineTo(px(item.endPosition!.x), py(item.endPosition!.y))
            ..strokePath()
            ..restoreContext();
        } else {
          canvas
            ..setFillColor(PdfColors.white)
            ..setStrokeColor(col)
            ..setLineWidth(0.9)
            ..drawEllipse(px(item.position.x), py(item.position.y), 4.0, 4.0)
            ..fillAndStrokePath();
        }
      }
    }

    // 6. Dimensions (Wall clear lengths + Custom dimensions) on measured sheet
    if (mode == _PlanSheetMode.measured) {
      for (int i = 0; i < doc.walls.length; i++) {
        final w = doc.walls[i];
        if (!isStatusVisibleInPhase(w.status, doc.renovationPhaseFilter)) {
          continue;
        }
        final wGeo = wallGeos[i];
        final clearM =
            WallDeductions.calcWallInternalLength(wGeo, activeWallGeos);
        if (clearM <= 0.05) continue;
        final vec = w.end - w.start;
        final len = vec.length;
        if (len < 1e-3) continue;
        final norm = (vec / len).perp;
        final labelPt = (w.start + w.end) * 0.5 + norm * (wGeo.halfSideACm + 14.0);
        final txt = UnitFormatter.formatLength(clearM, doc.unitFormat);
        canvas
          ..setFillColor(const PdfColor.fromInt(0xFF0F172A))
          ..drawString(boldFont, 6.0, txt, px(labelPt.x) - 12, py(labelPt.y) - 2);
      }

      for (final dim in doc.customDimensions) {
        canvas
          ..setStrokeColor(const PdfColor.fromInt(0xFF0284C7))
          ..setLineWidth(0.7)
          ..moveTo(px(dim.start.x), py(dim.start.y))
          ..lineTo(px(dim.end.x), py(dim.end.y))
          ..strokePath();
        final mid = (dim.start + dim.end) * 0.5;
        final txt = UnitFormatter.formatLength(dim.lengthInMeters, doc.unitFormat);
        canvas
          ..setFillColor(const PdfColor.fromInt(0xFF0369A1))
          ..drawString(boldFont, 6.0, txt, px(mid.x) - 10, py(mid.y) + 4);
      }
    }

    // 7. Zone center labels
    for (final z in doc.zones) {
      final c = z.visualCenter;
      canvas
        ..setFillColor(const PdfColor.fromInt(0xFF0F172A))
        ..drawString(boldFont, 6.5, z.name, px(c.x) - 18, py(c.y) + 3)
        ..setFillColor(const PdfColor.fromInt(0xFFB45309))
        ..drawString(
          boldFont,
          6.0,
          '${z.areaSqM.toStringAsFixed(2)} м²',
          px(c.x) - 14,
          py(c.y) - 5,
        );
    }
  }

  static void _paintTileVector(
    PdfGraphics canvas,
    PdfPoint size, {
    required List<Vec2> boundary,
    required List<List<Vec2>> holes,
    required TileLayoutConfig config,
    required TileCalculationReport report,
    required WallElevationGeometry? elevation,
    required ({double minX, double minY, double maxX, double maxY}) bounds,
    required ({double scalePtPerCm, double offsetX, double offsetY, String label}) scaleFit,
    required PdfFont boldFont,
  }) {
    if (boundary.length < 3) return;
    final boxH = size.y;
    double px(double wx) => scaleFit.offsetX + (wx - bounds.minX) * scaleFit.scalePtPerCm;
    double py(double wy) =>
        boxH - (scaleFit.offsetY + (wy - bounds.minY) * scaleFit.scalePtPerCm);

    void traceRing(List<Vec2> ring) {
      for (int i = 0; i < ring.length; i++) {
        if (i == 0) {
          canvas.moveTo(px(ring[i].x), py(ring[i].y));
        } else {
          canvas.lineTo(px(ring[i].x), py(ring[i].y));
        }
      }
      canvas.closePath();
    }

    // Clip to boundary + holes
    canvas.saveContext();
    traceRing(boundary);
    for (final h in holes) {
      if (h.length >= 3) traceRing(h);
    }
    canvas.clipPath(evenOdd: true);

    if (report.pieces.length <= 4000) {
      for (final piece in report.pieces) {
        final (fillHex, strokeHex) = config.showCutColors
            ? switch (piece.cutType) {
                TileCutType.full => (0xFFDCFCE7, 0xFF16A34A),
                TileCutType.large => (0xFFFEF3C7, 0xFFD97706),
                TileCutType.small => (0xFFDBEAFE, 0xFF2563EB),
                TileCutType.critical => (0xFFFEE2E2, 0xFFDC2626),
              }
            : (0xFFF8FAFC, 0xFF94A3B8);

        final polys = piece.subPolygons.isNotEmpty
            ? piece.subPolygons
            : [piece.polygon];
        for (final poly in polys) {
          if (poly.length < 3) continue;
          canvas
            ..setFillColor(PdfColor.fromInt(fillHex))
            ..setStrokeColor(PdfColor.fromInt(strokeHex))
            ..setLineWidth(0.45);
          traceRing(poly);
          canvas.fillAndStrokePath();
        }
      }
    } else {
      final midX = (bounds.minX + bounds.maxX) * 0.5;
      final midY = (bounds.minY + bounds.maxY) * 0.5;
      canvas
        ..setFillColor(const PdfColor.fromInt(0xFF334155))
        ..drawString(
          boldFont,
          9.0,
          'Мозаичная раскладка (${report.totalVisiblePieces} эл.)',
          px(midX) - 90,
          py(midY),
        );
    }

    canvas.restoreContext();

    // Openings & holes overlay
    if (elevation != null) {
      for (final op in elevation.openings) {
        final r = op.rect;
        canvas
          ..setFillColor(const PdfColor.fromInt(0xFFE2E8F0))
          ..setStrokeColor(const PdfColor.fromInt(0xFF475569))
          ..setLineWidth(0.7)
          ..moveTo(px(r.left), py(r.top))
          ..lineTo(px(r.right), py(r.top))
          ..lineTo(px(r.right), py(r.bottom))
          ..lineTo(px(r.left), py(r.bottom))
          ..closePath()
          ..fillAndStrokePath();
      }
      for (final seg in elevation.segments) {
        if (seg.endXCm < bounds.maxX - 1.0) {
          canvas
            ..saveContext()
            ..setStrokeColor(const PdfColor.fromInt(0xFF0284C7))
            ..setLineWidth(0.6)
            ..setLineDashPattern([4, 3])
            ..moveTo(px(seg.endXCm), py(bounds.minY))
            ..lineTo(px(seg.endXCm), py(bounds.maxY))
            ..strokePath()
            ..restoreContext();
        }
      }
    }

    // Outer boundary outline
    canvas
      ..setStrokeColor(const PdfColor.fromInt(0xFF0F172A))
      ..setLineWidth(1.4);
    traceRing(boundary);
    canvas.strokePath();

    // Anchor point (0,0)
    final ax = px(bounds.minX + config.offsetXCm);
    final ay = py(bounds.minY + config.offsetYCm);
    canvas
      ..setFillColor(const PdfColor.fromInt(0xFF0284C7))
      ..setStrokeColor(PdfColors.white)
      ..setLineWidth(0.8)
      ..drawEllipse(ax, ay, 3.5, 3.5)
      ..fillAndStrokePath();
  }

  static PdfColor _blendWithWhite(int argb, double alpha) {
    final r = ((argb >> 16) & 0xFF) / 255.0;
    final g = ((argb >> 8) & 0xFF) / 255.0;
    final b = (argb & 0xFF) / 255.0;
    return PdfColor(
      r * alpha + (1.0 - alpha),
      g * alpha + (1.0 - alpha),
      b * alpha + (1.0 - alpha),
    );
  }

  static String _formatDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static ({double scalePtPerCm, double offsetX, double offsetY, String label})
      _computeArchitecturalScale(
    ({double minX, double minY, double maxX, double maxY}) bounds,
    double boxW,
    double boxH,
  ) {
    const double padPt = 18.0;
    final availW = math.max(20.0, boxW - padPt * 2);
    final availH = math.max(20.0, boxH - padPt * 2);
    final worldW = math.max(50.0, bounds.maxX - bounds.minX);
    final worldH = math.max(50.0, bounds.maxY - bounds.minY);

    // 1 cm = 10 mm; at scale 1:S, 1 cm in world = (10 / S) * PdfPageFormat.mm pt
    const standardScales = [20, 25, 50, 75, 100, 150, 200, 250, 500];
    int chosen = standardScales.last;
    for (final s in standardScales) {
      final ptPerCm = (10.0 / s) * PdfPageFormat.mm;
      if (worldW * ptPerCm <= availW && worldH * ptPerCm <= availH) {
        chosen = s;
        break;
      }
    }

    final rawScale = math.min(availW / worldW, availH / worldH);
    final stdScale = (10.0 / chosen) * PdfPageFormat.mm;
    final useStd = worldW * stdScale <= availW && worldH * stdScale <= availH;
    final scalePtPerCm = useStd ? stdScale : rawScale;
    final label = useStd ? 'M 1:$chosen' : 'Б/М';

    final drawnW = worldW * scalePtPerCm;
    final drawnH = worldH * scalePtPerCm;
    final offsetX = (boxW - drawnW) * 0.5;
    final offsetY = (boxH - drawnH) * 0.5;
    return (
      scalePtPerCm: scalePtPerCm,
      offsetX: offsetX,
      offsetY: offsetY,
      label: label,
    );
  }

  static ({double minX, double minY, double maxX, double maxY}) _computePlanBounds(
    ProjectDocument doc,
  ) {
    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = -double.infinity;
    double maxY = -double.infinity;

    void expand(Vec2 p) {
      if (p.x < minX) minX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.x > maxX) maxX = p.x;
      if (p.y > maxY) maxY = p.y;
    }

    for (final w in doc.walls) {
      expand(w.start);
      expand(w.end);
    }
    for (final z in doc.zones) {
      for (final p in z.polygon) {
        expand(p);
      }
    }
    for (final o in doc.objects) {
      final r = math.max(o.widthMeters, o.depthMeters) * 50.0;
      expand(o.position - Vec2(r, r));
      expand(o.position + Vec2(r, r));
    }
    for (final e in doc.electricalItems) {
      expand(e.position);
    }
    for (final d in doc.customDimensions) {
      expand(d.start);
      expand(d.end);
    }

    if (minX > maxX) {
      return (minX: 0.0, minY: 0.0, maxX: 800.0, maxY: 600.0);
    }
    return (minX: minX, minY: minY, maxX: maxX, maxY: maxY);
  }

  static ({double minX, double minY, double maxX, double maxY})
      _computePolygonBounds(List<Vec2> poly) {
    if (poly.isEmpty) {
      return (minX: 0.0, minY: 0.0, maxX: 400.0, maxY: 300.0);
    }
    double minX = poly.first.x;
    double minY = poly.first.y;
    double maxX = poly.first.x;
    double maxY = poly.first.y;
    for (final p in poly) {
      if (p.x < minX) minX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.x > maxX) maxX = p.x;
      if (p.y > maxY) maxY = p.y;
    }
    return (minX: minX, minY: minY, maxX: maxX, maxY: maxY);
  }
}

enum _PlanSheetMode {
  measured,
  renovation,
  furniture,
  electrical,
  floors,
  engineering,
}
