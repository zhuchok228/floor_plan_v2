import 'dart:math' as math;
import '../../core/geometry/geo_dtos.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/wall_deductions.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/project_document.dart';
import '../../domain/models/wall.dart';
import '../../domain/models/wall_layer.dart';
import '../../domain/models/wall_opening.dart';
import '../electrical_pro/electrical_pro_calculator.dart';
import '../engineering/engineering_calculator.dart';
import '../tile_studio/tile_elevation_builder.dart';

class WallLayerEstimate {
  final String materialCode;
  final String name;
  double totalAreaSqM;
  double totalVolumeCuM;

  WallLayerEstimate({
    required this.materialCode,
    required this.name,
    this.totalAreaSqM = 0.0,
    this.totalVolumeCuM = 0.0,
  });
}

class BomMaterialLine {
  final String category;
  final String name;
  final double quantity;
  final String unit;
  final String note;

  const BomMaterialLine({
    required this.category,
    required this.name,
    required this.quantity,
    required this.unit,
    this.note = '',
  });
}

class DemolitionEstimate {
  final int wallsCount;
  final double lengthM;
  final double areaSqM;
  final double volumeCuM;
  final double debrisWeightKg;
  final int debrisBags30Kg;
  final int containersCount;

  const DemolitionEstimate({
    this.wallsCount = 0,
    this.lengthM = 0.0,
    this.areaSqM = 0.0,
    this.volumeCuM = 0.0,
    this.debrisWeightKg = 0.0,
    this.debrisBags30Kg = 0,
    this.containersCount = 0,
  });

  bool get hasDemolition => wallsCount > 0 || volumeCuM > 0.001;
}

class CeilingSkirtingEstimate {
  final double ceilingAreaSqM;
  final double ceilingPerimeterM;
  final int ceilingCornersCount;
  final int ceilingLightsCount;
  final double curtainNicheLengthM;
  final double skirtingNetLengthM;
  final int skirtingBars240cm;
  final int skirtingBars200cm;
  final int skirtingInnerCorners;
  final int skirtingOuterCorners;
  final int skirtingEndCaps;

  const CeilingSkirtingEstimate({
    this.ceilingAreaSqM = 0.0,
    this.ceilingPerimeterM = 0.0,
    this.ceilingCornersCount = 0,
    this.ceilingLightsCount = 0,
    this.curtainNicheLengthM = 0.0,
    this.skirtingNetLengthM = 0.0,
    this.skirtingBars240cm = 0,
    this.skirtingBars200cm = 0,
    this.skirtingInnerCorners = 0,
    this.skirtingOuterCorners = 0,
    this.skirtingEndCaps = 0,
  });
}

class BudgetScenarioSummary {
  final BudgetTier tier;
  final String labelRu;
  final double materialsRub;
  final double laborRub;

  const BudgetScenarioSummary({
    required this.tier,
    required this.labelRu,
    required this.materialsRub,
    required this.laborRub,
  });

  double get grandTotalRub => materialsRub + laborRub;
}

class EstimateReport {
  final double netFloorAreaSqM;
  final double grossFloorAreaSqM;
  final Map<String, double> floorByMaterialSqM;
  final double grossSkirtingM;
  final double netSkirtingM;
  final double totalWallCenterlinePerimeterM;
  final double totalWallClearLengthM;
  final double grossWallFinishAreaSqM;
  final double clearGrossWallFinishAreaSqM;
  final double totalOpeningsDeductedSqM;
  final double netWallFinishAreaSqM;
  final double clearNetWallFinishAreaSqM;
  final int interiorWallsCount;
  final int exteriorWallsCount;
  final List<WallLayerEstimate> wallLayerEstimates;
  final int doorsCount;
  final int windowsCount;
  final int objectsCount;
  final int socketsCount;
  final int switchesCount;
  final int lightsCount;
  final DemolitionEstimate demolition;
  final CeilingSkirtingEstimate ceilingSkirting;
  final List<BomMaterialLine> bomLines;
  final Map<BudgetTier, BudgetScenarioSummary> budgetScenarios;
  final ElectricalProReport? electricalPro;
  final EngineeringReport? engineering;

  const EstimateReport({
    required this.netFloorAreaSqM,
    required this.grossFloorAreaSqM,
    required this.floorByMaterialSqM,
    required this.grossSkirtingM,
    required this.netSkirtingM,
    required this.totalWallCenterlinePerimeterM,
    required this.totalWallClearLengthM,
    required this.grossWallFinishAreaSqM,
    required this.clearGrossWallFinishAreaSqM,
    required this.totalOpeningsDeductedSqM,
    required this.netWallFinishAreaSqM,
    required this.clearNetWallFinishAreaSqM,
    required this.interiorWallsCount,
    required this.exteriorWallsCount,
    required this.wallLayerEstimates,
    required this.doorsCount,
    required this.windowsCount,
    required this.objectsCount,
    required this.socketsCount,
    required this.switchesCount,
    required this.lightsCount,
    this.demolition = const DemolitionEstimate(),
    this.ceilingSkirting = const CeilingSkirtingEstimate(),
    this.bomLines = const [],
    this.budgetScenarios = const {},
    this.electricalPro,
    this.engineering,
  });
}

abstract final class EstimateCalculator {
  static EstimateReport calculate(
    ProjectDocument doc, {
    Map<String, String> textureLabels = const {},
    bool useClearInternalLength = false,
  }) {
    final floorByMaterial = <String, double>{};
    double netFloorArea = 0.0;
    double grossFloorArea = 0.0;
    double grossSkirting = 0.0;
    int ceilingCornersCount = 0;
    double curtainNicheLengthM = 0.0;
    int customCeilingSpots = 0;

    for (final z in doc.zones) {
      final netArea = z.areaSqM;
      netFloorArea += netArea;
      grossFloorArea += z.grossAreaSqM;
      grossSkirting += z.fullPerimeterIncludingHolesM;
      ceilingCornersCount +=
          z.effectiveFloorPolygon.length + z.holes.length * 4;
      curtainNicheLengthM += z.curtainNicheLengthM;
      customCeilingSpots += z.ceilingSpotsCutouts;

      final matName = z.textureId != null
          ? (textureLabels[z.textureId!] ?? z.textureId!.split('/').last)
          : 'Без текстуры (${z.name})';
      floorByMaterial[matName] = (floorByMaterial[matName] ?? 0.0) + netArea;
    }

    // Separate demolition walls from active (existing + newBuild) walls.
    final activeWalls =
        doc.walls.where((w) => w.status != RenovationStatus.demolish).toList();
    final demolishWalls =
        doc.walls.where((w) => w.status == RenovationStatus.demolish).toList();

    final activeOpenings = doc.openings
        .where((o) => o.status != RenovationStatus.demolish)
        .toList();

    int demoWallsCount = 0;
    double demoLengthM = 0.0;
    double demoAreaSqM = 0.0;
    double demoVolumeCuM = 0.0;
    for (final w in demolishWalls) {
      final lenM = w.arcLengthInMeters;
      if (lenM <= 1e-4) continue;
      demoWallsCount++;
      demoLengthM += lenM;
      final wallOps = _openingsForWall(w, doc.openings);
      final deducted = _computeMergedOpeningDeductionSqM(
        w,
        wallOps,
        doc.wallHeightMeters,
        effectiveSpanLenM: lenM,
        shiftStartM: 0.0,
      );
      final netSide = math.max(0.0, lenM * doc.wallHeightMeters - deducted);
      demoAreaSqM += netSide;
      demoVolumeCuM += netSide * (w.thicknessCm / 100.0);
    }
    final demoDebrisKg = demoVolumeCuM * 1400.0;
    final demolitionEstimate = DemolitionEstimate(
      wallsCount: demoWallsCount,
      lengthM: demoLengthM,
      areaSqM: demoAreaSqM,
      volumeCuM: demoVolumeCuM,
      debrisWeightKg: demoDebrisKg,
      debrisBags30Kg: demoDebrisKg > 0 ? (demoDebrisKg / 30.0).ceil() : 0,
      containersCount:
          demoVolumeCuM > 0 ? (demoVolumeCuM / 8.0).ceil() : 0,
    );

    final List<WallGeo> wallGeos = activeWalls.map((w) => w.toGeo()).toList();

    double totalPerimeterM = 0.0;
    double totalClearLengthM = 0.0;
    double centerlineGrossSqM = 0.0;
    double centerlineNetSqM = 0.0;
    double clearGrossSqM = 0.0;
    double clearNetSqM = 0.0;
    int interiorWallsCount = 0;
    int exteriorWallsCount = 0;

    final layerMap = <String, WallLayerEstimate>{};
    final wallSideCounts = <String, int>{};

    double wallpaperAreaSqM = 0.0;
    double drywallLinearM = 0.0;

    for (int i = 0; i < activeWalls.length; i++) {
      final w = activeWalls[i];
      final wGeo = wallGeos[i];
      final wallLenM = w.arcLengthInMeters;
      totalPerimeterM += wallLenM;

      final (startDedCm, endDedCm) =
          WallDeductions.calcWallDeductions(wGeo, wallGeos);
      final clearLenM = WallDeductions.calcWallInternalLength(wGeo, wallGeos);
      totalClearLengthM += clearLenM;

      if (wallLenM <= 1e-4) continue;

      final (finishA, finishB) = _detectFinishableSides(w, doc);
      int sidesCount = (finishA ? 1 : 0) + (finishB ? 1 : 0);
      if (sidesCount == 0) {
        sidesCount = 1;
      }
      wallSideCounts[w.id] = sidesCount;
      if (sidesCount == 2) {
        interiorWallsCount++;
      } else {
        exteriorWallsCount++;
      }

      final wallOpenings = _openingsForWall(w, activeOpenings);

      final grossSideCenterline = wallLenM * doc.wallHeightMeters;
      final deductedCenterline = _computeMergedOpeningDeductionSqM(
        w,
        wallOpenings,
        doc.wallHeightMeters,
        effectiveSpanLenM: wallLenM,
        shiftStartM: 0.0,
      );
      final netSideCenterline =
          math.max(0.0, grossSideCenterline - deductedCenterline);

      final grossSideClear = clearLenM * doc.wallHeightMeters;
      final deductedClear = _computeMergedOpeningDeductionSqM(
        w,
        wallOpenings,
        doc.wallHeightMeters,
        effectiveSpanLenM: clearLenM,
        shiftStartM: startDedCm / 100.0,
      );
      final netSideClear = math.max(0.0, grossSideClear - deductedClear);

      centerlineGrossSqM += grossSideCenterline * sidesCount;
      centerlineNetSqM += netSideCenterline * sidesCount;
      clearGrossSqM += grossSideClear * sidesCount;
      clearNetSqM += netSideClear * sidesCount;

      final activeNetSide =
          useClearInternalLength ? netSideClear : netSideCenterline;

      if (finishA) {
        _accumulateLayers(w.layersSideA, activeNetSide, layerMap);
        if (_isWallpaperTex(w.textureSideA)) {
          wallpaperAreaSqM += activeNetSide;
        }
        if (w.layersSideA.any(
          (l) => l.enabled && (l.materialCode == 'drywall' || l.id == 'drywall'),
        )) {
          drywallLinearM += useClearInternalLength ? clearLenM : wallLenM;
        }
      }
      if (finishB) {
        _accumulateLayers(w.layersSideB, activeNetSide, layerMap);
        if (_isWallpaperTex(w.textureSideB)) {
          wallpaperAreaSqM += activeNetSide;
        }
        if (w.layersSideB.any(
          (l) => l.enabled && (l.materialCode == 'drywall' || l.id == 'drywall'),
        )) {
          drywallLinearM += useClearInternalLength ? clearLenM : wallLenM;
        }
      }
      if (!finishA && !finishB) {
        final hasA = w.layersSideA.any((l) => l.enabled);
        final fallbackLayers = hasA ? w.layersSideA : w.layersSideB;
        _accumulateLayers(fallbackLayers, activeNetSide, layerMap);
        if (_isWallpaperTex(w.textureSideA ?? w.textureSideB)) {
          wallpaperAreaSqM += activeNetSide;
        }
        if (fallbackLayers.any(
          (l) => l.enabled && (l.materialCode == 'drywall' || l.id == 'drywall'),
        )) {
          drywallLinearM += useClearInternalLength ? clearLenM : wallLenM;
        }
      }
    }

    final grossWallFinishSqM =
        useClearInternalLength ? clearGrossSqM : centerlineGrossSqM;
    final netWallFinishSqM =
        useClearInternalLength ? clearNetSqM : centerlineNetSqM;

    double doorSkirtingDeductionM = 0.0;
    for (final op in activeOpenings) {
      if (op.type != OpeningType.door) continue;
      final host = _resolveHostWall(op, activeWalls);
      final sides = host != null ? (wallSideCounts[host.id] ?? 1) : 1;
      doorSkirtingDeductionM += op.widthMeters * sides;
    }
    final netSkirting =
        math.max(0.0, grossSkirting - doorSkirtingDeductionM);

    // Zone-based skirting with constructive hole perimeters
    double zoneSkirtingTotalM = 0.0;
    int outerColumnCorners = 0;
    for (final z in doc.zones) {
      zoneSkirtingTotalM += TileElevationBuilder.computeFloorSkirtingPerimeterM(
        zone: z,
        allWalls: activeWalls,
        allOpenings: activeOpenings,
      );
      outerColumnCorners += z.holes.length * 4;
    }
    final effectiveSkirtingM =
        doc.zones.isNotEmpty ? zoneSkirtingTotalM : netSkirting;

    final doorsCount =
        activeOpenings.where((o) => o.type == OpeningType.door).length;
    final windowsCount =
        activeOpenings.where((o) => o.type == OpeningType.window).length;
    final socketsCount =
        doc.electricalItems.where((e) => e.type == ElectricalType.socket).length;
    final switchesCount = doc.electricalItems
        .where((e) => e.type == ElectricalType.switchItem)
        .length;
    final lightsCount =
        doc.electricalItems.where((e) => e.type == ElectricalType.light).length;

    final ceilingSkirting = CeilingSkirtingEstimate(
      ceilingAreaSqM: netFloorArea,
      ceilingPerimeterM: grossSkirting,
      ceilingCornersCount: ceilingCornersCount,
      ceilingLightsCount: math.max(lightsCount, customCeilingSpots),
      curtainNicheLengthM: curtainNicheLengthM,
      skirtingNetLengthM: effectiveSkirtingM,
      skirtingBars240cm: effectiveSkirtingM > 0
          ? (effectiveSkirtingM * 1.08 / 2.4).ceil()
          : 0,
      skirtingBars200cm: effectiveSkirtingM > 0
          ? (effectiveSkirtingM * 1.08 / 2.0).ceil()
          : 0,
      skirtingInnerCorners:
          doc.zones.fold(0, (s, z) => s + z.effectiveFloorPolygon.length),
      skirtingOuterCorners: outerColumnCorners,
      skirtingEndCaps: doorsCount * 2,
    );

    final electricalProReport = ElectricalProCalculator.calculate(doc);
    final engineeringReport = EngineeringCalculator.calculateReport(doc);

    final layerList = layerMap.values.toList();
    final bomLines = _buildBomLines(
      doc: doc,
      layers: layerList,
      wallpaperAreaSqM: wallpaperAreaSqM,
      drywallLinearM: drywallLinearM,
      netFloorArea: netFloorArea,
      ceilingSkirting: ceilingSkirting,
      demolition: demolitionEstimate,
      electricalPro: electricalProReport,
      engineering: engineeringReport,
    );

    final budgetScenarios = _buildBudgetScenarios(
      netFloorArea: netFloorArea,
      netWallFinishSqM: netWallFinishSqM,
      layers: layerList,
      ceilingSkirting: ceilingSkirting,
      demolition: demolitionEstimate,
      doorsCount: doorsCount,
      windowsCount: windowsCount,
      electricalCount: socketsCount + switchesCount + lightsCount,
    );

    return EstimateReport(
      netFloorAreaSqM: netFloorArea,
      grossFloorAreaSqM: grossFloorArea,
      floorByMaterialSqM: floorByMaterial,
      grossSkirtingM: grossSkirting,
      netSkirtingM: netSkirting,
      totalWallCenterlinePerimeterM: totalPerimeterM,
      totalWallClearLengthM: totalClearLengthM,
      grossWallFinishAreaSqM: grossWallFinishSqM,
      clearGrossWallFinishAreaSqM: clearGrossSqM,
      totalOpeningsDeductedSqM:
          math.max(0.0, grossWallFinishSqM - netWallFinishSqM),
      netWallFinishAreaSqM: netWallFinishSqM,
      clearNetWallFinishAreaSqM: clearNetSqM,
      interiorWallsCount: interiorWallsCount,
      exteriorWallsCount: exteriorWallsCount,
      wallLayerEstimates: layerList,
      doorsCount: doorsCount,
      windowsCount: windowsCount,
      objectsCount: doc.objects.length,
      socketsCount: socketsCount,
      switchesCount: switchesCount,
      lightsCount: lightsCount,
      demolition: demolitionEstimate,
      ceilingSkirting: ceilingSkirting,
      bomLines: bomLines,
      budgetScenarios: budgetScenarios,
      electricalPro: electricalProReport,
      engineering: engineeringReport,
    );
  }

  static bool _isWallpaperTex(String? textureId) {
    if (textureId == null) return false;
    final lower = textureId.toLowerCase();
    return lower.contains('oboi') ||
        lower.contains('wallpaper') ||
        lower.contains('обой');
  }

  static List<BomMaterialLine> _buildBomLines({
    required ProjectDocument doc,
    required List<WallLayerEstimate> layers,
    required double wallpaperAreaSqM,
    required double drywallLinearM,
    required double netFloorArea,
    required CeilingSkirtingEstimate ceilingSkirting,
    required DemolitionEstimate demolition,
    required ElectricalProReport electricalPro,
    required EngineeringReport engineering,
  }) {
    final bom = <BomMaterialLine>[];

    for (final l in layers) {
      if (l.totalAreaSqM <= 0.01) continue;
      final code = l.materialCode.toLowerCase();
      if (code == 'plaster') {
        // Standard gypsum plaster: 0.9 kg per 1 mm per 1 m² => 13.5 kg/m² @ 15mm
        final kg = l.totalVolumeCuM * 900.0;
        final bags30 = (kg / 30.0).ceil();
        final primerL = (l.totalAreaSqM * 0.15 * 1.10).ceil();
        bom.add(
          BomMaterialLine(
            category: 'Стены (пирог)',
            name: 'Штукатурка гипсовая (мешок 30 кг)',
            quantity: bags30.toDouble(),
            unit: 'меш.',
            note: '${kg.toStringAsFixed(0)} кг (${l.totalAreaSqM.toStringAsFixed(1)} м²)',
          ),
        );
        bom.add(
          BomMaterialLine(
            category: 'Стены (пирог)',
            name: 'Грунтовка глубокого проникновения',
            quantity: primerL.toDouble(),
            unit: 'л',
            note: '0.15 л/м² + 10%',
          ),
        );
      } else if (code == 'paint' || code == 'putty') {
        final puttyKg = l.totalVolumeCuM * 600.0;
        final puttyBags20 = math.max(1, (puttyKg / 20.0).ceil());
        bom.add(
          BomMaterialLine(
            category: 'Стены (пирог)',
            name: 'Шпатлёвка финишная (мешок 20 кг)',
            quantity: puttyBags20.toDouble(),
            unit: 'меш.',
            note: '${puttyKg.toStringAsFixed(0)} кг',
          ),
        );
        final paintArea = math.max(0.0, l.totalAreaSqM - wallpaperAreaSqM);
        if (paintArea > 0.01) {
          final paintL = (paintArea * 0.22 * 1.10);
          bom.add(
            BomMaterialLine(
              category: 'Стены (пирог)',
              name: 'Краска интерьерная (2 слоя + 10%)',
              quantity: double.parse(paintL.toStringAsFixed(1)),
              unit: 'л',
              note: '${paintArea.toStringAsFixed(1)} м²',
            ),
          );
        }
      } else if (code == 'drywall') {
        // Sheet 2500 x 1200 mm = 3.0 m²
        final sheets = (l.totalAreaSqM * 1.10 / 3.0).ceil();
        final cwM = (l.totalAreaSqM / 0.6 * 1.10).ceil();
        final uwM = math.max(2, (drywallLinearM * 2.10).ceil());
        final woolSqM = (l.totalAreaSqM * 1.05);
        bom.add(
          BomMaterialLine(
            category: 'Стены (ГКЛ)',
            name: 'Лист ГКЛ 2500×1200×12.5 мм',
            quantity: sheets.toDouble(),
            unit: 'лист.',
            note: '${l.totalAreaSqM.toStringAsFixed(1)} м² + 10%',
          ),
        );
        bom.add(
          BomMaterialLine(
            category: 'Стены (ГКЛ)',
            name: 'Профиль CW (стоечный)',
            quantity: cwM.toDouble(),
            unit: 'м.п.',
            note: 'шаг 600 мм',
          ),
        );
        bom.add(
          BomMaterialLine(
            category: 'Стены (ГКЛ)',
            name: 'Профиль UW (направляющий)',
            quantity: uwM.toDouble(),
            unit: 'м.п.',
            note: 'верх + низ',
          ),
        );
        bom.add(
          BomMaterialLine(
            category: 'Стены (ГКЛ)',
            name: 'Минеральная вата (звукоизоляция)',
            quantity: double.parse(woolSqM.toStringAsFixed(1)),
            unit: 'м²',
            note: '+5% запас',
          ),
        );
      } else if (code == 'tile') {
        bom.add(
          BomMaterialLine(
            category: 'Стены (пирог)',
            name: 'Плитка стеновая (+10% подрезка)',
            quantity: double.parse((l.totalAreaSqM * 1.10).toStringAsFixed(2)),
            unit: 'м²',
          ),
        );
      } else if (code == 'glue' || code == 'tile_adhesive') {
        final glueBags25 = math.max(1, (l.totalAreaSqM * 5.0 / 25.0).ceil());
        bom.add(
          BomMaterialLine(
            category: 'Стены (пирог)',
            name: 'Клей плиточный (мешок 25 кг)',
            quantity: glueBags25.toDouble(),
            unit: 'меш.',
            note: '5 кг/м²',
          ),
        );
        bom.add(
          BomMaterialLine(
            category: 'Стены (пирог)',
            name: 'Затирка для швов',
            quantity: math.max(1, (l.totalAreaSqM * 0.4).ceil()).toDouble(),
            unit: 'кг',
          ),
        );
      }
    }

    if (wallpaperAreaSqM > 0.1) {
      // Standard European roll 1.06 m × 10.05 m (~10.65 m² gross, ~8.5 m² net with rapport)
      final stripsPerRoll =
          math.max(1, (10.05 / (doc.wallHeightMeters + 0.10)).floor());
      final stripArea = 1.06 * doc.wallHeightMeters;
      final rolls =
          (wallpaperAreaSqM / (stripsPerRoll * stripArea) * 1.10).ceil();
      bom.add(
        BomMaterialLine(
          category: 'Стены (пирог)',
          name: 'Обои 1.06×10.05 м (с раппортом)',
          quantity: rolls.toDouble(),
          unit: 'рул.',
          note: '${wallpaperAreaSqM.toStringAsFixed(1)} м²',
        ),
      );
    }

    if (netFloorArea > 0.01) {
      bom.add(
        BomMaterialLine(
          category: 'Потолок',
          name: 'Потолок (чистая площадь)',
          quantity: double.parse(ceilingSkirting.ceilingAreaSqM.toStringAsFixed(2)),
          unit: 'м²',
          note:
              'углов: ${ceilingSkirting.ceilingCornersCount}, точек света: ${ceilingSkirting.ceilingLightsCount}',
        ),
      );
      if (ceilingSkirting.curtainNicheLengthM > 0.01) {
        bom.add(
          BomMaterialLine(
            category: 'Потолок',
            name: 'Ниша под карниз / скрытая подсветка',
            quantity:
                double.parse(ceilingSkirting.curtainNicheLengthM.toStringAsFixed(2)),
            unit: 'м.п.',
          ),
        );
      }
    }

    if (ceilingSkirting.skirtingNetLengthM > 0.01) {
      bom.add(
        BomMaterialLine(
          category: 'Плинтус',
          name: 'Плинтус (планки по 2.4 м + 8%)',
          quantity: ceilingSkirting.skirtingBars240cm.toDouble(),
          unit: 'шт.',
          note:
              '${ceilingSkirting.skirtingNetLengthM.toStringAsFixed(2)} м.п., углы вн:${ceilingSkirting.skirtingInnerCorners} / нар:${ceilingSkirting.skirtingOuterCorners}, загл:${ceilingSkirting.skirtingEndCaps}',
        ),
      );
    }

    if (demolition.hasDemolition) {
      bom.add(
        BomMaterialLine(
          category: 'Демонтаж',
          name: 'Объём демонтажа стен/перегородок',
          quantity: double.parse(demolition.volumeCuM.toStringAsFixed(2)),
          unit: 'м³',
          note: '${demolition.wallsCount} стен (${demolition.lengthM.toStringAsFixed(2)} м)',
        ),
      );
      bom.add(
        BomMaterialLine(
          category: 'Демонтаж',
          name: 'Строительный мусор (мешки 30 кг)',
          quantity: demolition.debrisBags30Kg.toDouble(),
          unit: 'меш.',
          note:
              '~${demolition.debrisWeightKg.toStringAsFixed(0)} кг (${demolition.containersCount} конт. 8 м³)',
        ),
      );
    }

    if (electricalPro.totalCableM > 0.01) {
      if (electricalPro.cable3x15M > 0.01) {
        bom.add(
          BomMaterialLine(
            category: 'Электрика PRO',
            name: 'Кабель ВВГнг-LS 3×1.5 (+15% запас)',
            quantity: electricalPro.cable3x15M,
            unit: 'м',
            note: 'Освещение и выключатели',
          ),
        );
      }
      if (electricalPro.cable3x25M > 0.01) {
        bom.add(
          BomMaterialLine(
            category: 'Электрика PRO',
            name: 'Кабель ВВГнг-LS 3×2.5 (+15% запас)',
            quantity: electricalPro.cable3x25M,
            unit: 'м',
            note: 'Розеточные группы',
          ),
        );
      }
      if (electricalPro.cable3x6M > 0.01) {
        bom.add(
          BomMaterialLine(
            category: 'Электрика PRO',
            name: 'Кабель ВВГнг-LS 3×6 (+15% запас)',
            quantity: electricalPro.cable3x6M,
            unit: 'м',
            note: 'Силовая линия 32А',
          ),
        );
      }
      if (electricalPro.chasingMeters > 0.01) {
        bom.add(
          BomMaterialLine(
            category: 'Электрика PRO',
            name: 'Штробление стен под кабель',
            quantity: electricalPro.chasingMeters,
            unit: 'м.п.',
          ),
        );
      }
      if (electricalPro.backboxes.totalBackboxes > 0) {
        final bb = electricalPro.backboxes;
        bom.add(
          BomMaterialLine(
            category: 'Электрика PRO',
            name: 'Подрозетники и рамки (1–5 постов)',
            quantity: bb.totalBackboxes.toDouble(),
            unit: 'шт.',
            note:
                'Рамки: 1п:${bb.frames1Gang}, 2п:${bb.frames2Gang}, 3п:${bb.frames3Gang}, 4п:${bb.frames4Gang}, 5п:${bb.frames5Gang}',
          ),
        );
      }
      if (electricalPro.dinPanel.usedModules > 0) {
        bom.add(
          BomMaterialLine(
            category: 'Электрика PRO',
            name: 'Щит распределительный DIN (${electricalPro.dinPanel.enclosureModules} мод.)',
            quantity: 1.0,
            unit: 'компл.',
            note:
                'Занято ${electricalPro.dinPanel.usedModules} из ${electricalPro.dinPanel.enclosureModules} мод.',
          ),
        );
      }
    }

    if (engineering.manifoldOutletsCount > 0) {
      bom.add(
        BomMaterialLine(
          category: 'Инженерка (ВК)',
          name: 'Коллекторный узел ХВС/ГВС',
          quantity: engineering.manifoldOutletsCount.toDouble(),
          unit: 'выв.',
        ),
      );
    }
    if (engineering.coldPipeMeters + engineering.hotPipeMeters > 0.01) {
      bom.add(
        BomMaterialLine(
          category: 'Инженерка (ВК)',
          name: 'Трубы водоснабжения (ХВС+ГВС)',
          quantity: double.parse(
            (engineering.coldPipeMeters + engineering.hotPipeMeters)
                .toStringAsFixed(2),
          ),
          unit: 'м',
        ),
      );
    }
    if (engineering.drain50Meters > 0.01) {
      bom.add(
        BomMaterialLine(
          category: 'Инженерка (ВК)',
          name: 'Канализация труба Ø50',
          quantity: engineering.drain50Meters,
          unit: 'м',
        ),
      );
    }
    if (engineering.heatedFloorNetAreaSqM > 0.01) {
      bom.add(
        BomMaterialLine(
          category: 'Тёплый пол',
          name: 'Нагревательный мат (~150 Вт/м²)',
          quantity: engineering.heatedFloorNetAreaSqM,
          unit: 'м²',
          note:
              '${engineering.heatedFloorTotalWatts.round()} Вт, терморег.: ${engineering.thermostatsCount} шт.',
        ),
      );
    }
    if (engineering.radiatorsCount > 0) {
      bom.add(
        BomMaterialLine(
          category: 'ОВиК',
          name: 'Радиаторы отопления',
          quantity: engineering.radiatorsCount.toDouble(),
          unit: 'шт.',
          note: '${engineering.radiatorsTotalWatts.round()} Вт суммарно',
        ),
      );
    }
    if (engineering.splitIndoorCount > 0) {
      bom.add(
        BomMaterialLine(
          category: 'ОВиК',
          name: 'Сплит-системы (внутр. блоки)',
          quantity: engineering.splitIndoorCount.toDouble(),
          unit: 'шт.',
          note:
              'Наруж.: ${engineering.splitOutdoorCount}, трасса/дренаж: ${engineering.acDrainMeters.toStringAsFixed(1)} м',
        ),
      );
    }

    return bom;
  }

  static Map<BudgetTier, BudgetScenarioSummary> _buildBudgetScenarios({
    required double netFloorArea,
    required double netWallFinishSqM,
    required List<WallLayerEstimate> layers,
    required CeilingSkirtingEstimate ceilingSkirting,
    required DemolitionEstimate demolition,
    required int doorsCount,
    required int windowsCount,
    required int electricalCount,
  }) {
    final configs = [
      (
        tier: BudgetTier.economy,
        label: 'Эконом',
        floorMatPerM2: 1100.0,
        floorLabPerM2: 650.0,
        wallMatPerM2: 520.0,
        wallLabPerM2: 820.0,
        ceilMatPerM2: 650.0,
        ceilLabPerM2: 500.0,
        skirtingMatPerM: 260.0,
        skirtingLabPerM: 250.0,
        doorMat: 14500.0,
        doorLab: 4500.0,
        elecMat: 950.0,
        elecLab: 1200.0,
        demoPerM3: 4200.0,
      ),
      (
        tier: BudgetTier.optimal,
        label: 'Оптима',
        floorMatPerM2: 2400.0,
        floorLabPerM2: 1150.0,
        wallMatPerM2: 980.0,
        wallLabPerM2: 1350.0,
        ceilMatPerM2: 1150.0,
        ceilLabPerM2: 850.0,
        skirtingMatPerM: 580.0,
        skirtingLabPerM: 380.0,
        doorMat: 28000.0,
        doorLab: 6500.0,
        elecMat: 1850.0,
        elecLab: 1750.0,
        demoPerM3: 5400.0,
      ),
      (
        tier: BudgetTier.premium,
        label: 'Премиум',
        floorMatPerM2: 5200.0,
        floorLabPerM2: 2100.0,
        wallMatPerM2: 2150.0,
        wallLabPerM2: 2450.0,
        ceilMatPerM2: 2300.0,
        ceilLabPerM2: 1450.0,
        skirtingMatPerM: 1250.0,
        skirtingLabPerM: 650.0,
        doorMat: 56000.0,
        doorLab: 10500.0,
        elecMat: 3600.0,
        elecLab: 2600.0,
        demoPerM3: 6800.0,
      ),
    ];

    final out = <BudgetTier, BudgetScenarioSummary>{};
    final layerFactor = layers.isEmpty ? 1.0 : math.min(2.2, 0.7 + layers.length * 0.25);

    for (final c in configs) {
      final mat = netFloorArea * c.floorMatPerM2 +
          netWallFinishSqM * c.wallMatPerM2 * layerFactor +
          ceilingSkirting.ceilingAreaSqM * c.ceilMatPerM2 +
          ceilingSkirting.skirtingNetLengthM * c.skirtingMatPerM +
          doorsCount * c.doorMat +
          electricalCount * c.elecMat +
          demolition.debrisBags30Kg * 45.0;

      final lab = netFloorArea * c.floorLabPerM2 +
          netWallFinishSqM * c.wallLabPerM2 * layerFactor +
          ceilingSkirting.ceilingAreaSqM * c.ceilLabPerM2 +
          ceilingSkirting.skirtingNetLengthM * c.skirtingLabPerM +
          doorsCount * c.doorLab +
          windowsCount * 2200.0 +
          electricalCount * c.elecLab +
          demolition.volumeCuM * c.demoPerM3;

      out[c.tier] = BudgetScenarioSummary(
        tier: c.tier,
        labelRu: c.label,
        materialsRub: mat.roundToDouble(),
        laborRub: lab.roundToDouble(),
      );
    }
    return out;
  }

  static (bool sideA, bool sideB) _detectFinishableSides(
    Wall w,
    ProjectDocument doc,
  ) {
    if (doc.zones.isEmpty) return (false, false);

    final vec = w.end - w.start;
    final len = vec.length;
    if (len < 1.0) return (false, false);
    final dir = vec / len;
    final norm = dir.perp;

    final probeDistA = w.thicknessCm / 2.0 + w.layersThicknessSideACm + 15.0;
    final probeDistB = w.thicknessCm / 2.0 + w.layersThicknessSideBCm + 15.0;

    bool inRoomA = false;
    bool inRoomB = false;

    for (final t in const [0.25, 0.5, 0.75]) {
      final base = w.start + vec * t;
      final pA = base + norm * probeDistA;
      final pB = base - norm * probeDistB;
      if (!inRoomA && doc.zones.any((z) => z.containsPoint(pA))) {
        inRoomA = true;
      }
      if (!inRoomB && doc.zones.any((z) => z.containsPoint(pB))) {
        inRoomB = true;
      }
    }
    return (inRoomA, inRoomB);
  }

  static Wall? _resolveHostWall(WallOpening op, List<Wall> walls) {
    if (op.hostWallId != null) {
      for (final w in walls) {
        if (w.id == op.hostWallId) return w;
      }
    }
    Wall? best;
    double bestDist = double.infinity;
    for (final w in walls) {
      final d = SegmentOps.distanceToSegment(op.position, w.start, w.end);
      final limit = math.max(15.0, w.totalEffectiveThicknessCm);
      if (d <= limit && d < bestDist) {
        bestDist = d;
        best = w;
      }
    }
    return best;
  }

  static List<WallOpening> _openingsForWall(
    Wall wall,
    List<WallOpening> openings,
  ) {
    final out = <WallOpening>[];
    for (final op in openings) {
      if (op.hostWallId == wall.id) {
        out.add(op);
      } else if (op.hostWallId == null) {
        final d = SegmentOps.distanceToSegment(op.position, wall.start, wall.end);
        if (d <= math.max(15.0, wall.totalEffectiveThicknessCm)) {
          out.add(op);
        }
      }
    }
    return out;
  }

  static double _computeMergedOpeningDeductionSqM(
    Wall wall,
    List<WallOpening> wallOpenings,
    double wallHeightM, {
    required double effectiveSpanLenM,
    required double shiftStartM,
  }) {
    if (wallOpenings.isEmpty || effectiveSpanLenM <= 1e-4) return 0.0;
    final wallLenM = wall.lengthInMeters;
    final wallVec = wall.end - wall.start;
    final wallLenCm = wallVec.length;
    if (wallLenM <= 1e-4 || wallLenCm <= 1e-4) return 0.0;

    final rects = <({double x0, double x1, double y0, double y1})>[];
    final xCoords = <double>{};

    for (final op in wallOpenings) {
      final t = op.tAlongWall ??
          SegmentOps.projectTOnSegment(op.position, wall.start, wall.end);
      final centerM = (t * wallLenM - shiftStartM).clamp(0.0, effectiveSpanLenM);
      final halfW = op.widthMeters / 2.0;
      final x0 = (centerM - halfW).clamp(0.0, effectiveSpanLenM);
      final x1 = (centerM + halfW).clamp(0.0, effectiveSpanLenM);
      final y0 = op.sillHeightMeters.clamp(0.0, wallHeightM);
      final y1 = (op.sillHeightMeters + op.heightMeters).clamp(0.0, wallHeightM);
      if (x1 > x0 && y1 > y0) {
        rects.add((x0: x0, x1: x1, y0: y0, y1: y1));
        xCoords.add(x0);
        xCoords.add(x1);
      }
    }

    if (rects.isEmpty) return 0.0;
    final xs = xCoords.toList()..sort();
    double unionArea = 0.0;

    for (int i = 0; i < xs.length - 1; i++) {
      final xl = xs[i];
      final xr = xs[i + 1];
      final dx = xr - xl;
      if (dx <= 1e-9) continue;

      final midX = (xl + xr) / 2.0;
      final yIntervals = <(double, double)>[];
      for (final r in rects) {
        if (r.x0 <= midX && r.x1 >= midX) {
          yIntervals.add((r.y0, r.y1));
        }
      }
      if (yIntervals.isEmpty) continue;
      yIntervals.sort((a, b) => a.$1.compareTo(b.$1));

      double mergedY = 0.0;
      double curStart = yIntervals.first.$1;
      double curEnd = yIntervals.first.$2;
      for (int k = 1; k < yIntervals.length; k++) {
        if (yIntervals[k].$1 <= curEnd) {
          curEnd = math.max(curEnd, yIntervals[k].$2);
        } else {
          mergedY += curEnd - curStart;
          curStart = yIntervals[k].$1;
          curEnd = yIntervals[k].$2;
        }
      }
      mergedY += curEnd - curStart;
      unionArea += dx * mergedY;
    }

    return unionArea;
  }

  static void _accumulateLayers(
    List<WallLayer> layers,
    double netSideAreaSqM,
    Map<String, WallLayerEstimate> acc,
  ) {
    for (final l in layers) {
      if (!l.enabled) continue;
      final code = l.materialCode ?? l.id;
      final est = acc.putIfAbsent(
        code,
        () => WallLayerEstimate(materialCode: code, name: l.name),
      );
      est.totalAreaSqM += netSideAreaSqM;
      est.totalVolumeCuM += netSideAreaSqM * (l.thicknessMm / 1000.0);
    }
  }
}
