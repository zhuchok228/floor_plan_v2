import 'dart:math' as math;

import '../../core/geometry/polygon_ops.dart';
import '../../core/geometry/validation_service.dart';
import '../../core/geometry/vec2.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/engineering_item.dart';
import '../../domain/models/interior_object.dart';
import '../../domain/models/project_document.dart';
import '../../domain/models/room_zone.dart';

class EngineeringReport {
  final int manifoldOutletsCount;
  final double coldPipeMeters;
  final double hotPipeMeters;
  final double drain50Meters;
  final double sewer110Count;
  final int towelRailCount;
  final double heatedFloorNetAreaSqM;
  final double heatedFloorTotalWatts;
  final int thermostatsCount;
  final double radiatorsTotalWatts;
  final int radiatorsCount;
  final int splitIndoorCount;
  final int splitOutdoorCount;
  final double acDrainMeters;
  final List<ValidationIssue> engineeringIssues;

  const EngineeringReport({
    this.manifoldOutletsCount = 0,
    this.coldPipeMeters = 0.0,
    this.hotPipeMeters = 0.0,
    this.drain50Meters = 0.0,
    this.sewer110Count = 0,
    this.towelRailCount = 0,
    this.heatedFloorNetAreaSqM = 0.0,
    this.heatedFloorTotalWatts = 0.0,
    this.thermostatsCount = 0,
    this.radiatorsTotalWatts = 0.0,
    this.radiatorsCount = 0,
    this.splitIndoorCount = 0,
    this.splitOutdoorCount = 0,
    this.acDrainMeters = 0.0,
    this.engineeringIssues = const [],
  });
}

abstract final class EngineeringCalculator {
  static bool isFixedFurnitureForHeatedFloor(InteriorObject obj) {
    final lower = '${obj.name} ${obj.category}'.toLowerCase();
    return lower.contains('ванн') ||
        lower.contains('душев') ||
        lower.contains('унитаз') ||
        lower.contains('кухн') ||
        lower.contains('кухон') ||
        lower.contains('мойк') ||
        lower.contains('плита') ||
        lower.contains('шкаф') ||
        lower.contains('холодильник') ||
        lower.contains('стиральн') ||
        lower.contains('пенал') ||
        lower.contains('тумб');
  }

  /// Generates a HeatedFloorZone inside [zone] with 15 cm wall inset and
  /// subtracts overlapping fixed furniture footprints (~150 W/m²).
  static HeatedFloorZone buildHeatedFloorZone(
    RoomZone zone,
    List<InteriorObject> objects, {
    double wallInsetCm = 15.0,
    double wattagePerSqM = 150.0,
  }) {
    final basePoly = zone.effectiveFloorPolygon;
    List<Vec2> insetPoly = basePoly;
    if (basePoly.length >= 3) {
      final candidate = PolygonOps.offsetPolygon(
        basePoly,
        List<double>.filled(basePoly.length, wallInsetCm),
      );
      if (candidate.length >= 3 && PolygonOps.areaSqM(candidate) > 0.05) {
        insetPoly = candidate;
      }
    }

    final grossInsetSqM = PolygonOps.areaSqMWithHoles(insetPoly, zone.holes);

    double blockedAreaSqM = 0.0;
    for (final obj in objects) {
      if (!isFixedFurnitureForHeatedFloor(obj)) continue;
      if (PolygonOps.pointInPolygon(obj.position, insetPoly, holes: zone.holes)) {
        blockedAreaSqM += obj.widthMeters * obj.depthMeters;
      }
    }

    final netAreaSqM = math.max(0.0, grossInsetSqM - blockedAreaSqM);
    final center = insetPoly.length >= 3
        ? PolygonOps.visualCentroid(insetPoly)
        : zone.visualCenter;

    return HeatedFloorZone(
      zoneId: zone.id,
      name: 'Тёплый пол (${zone.name})',
      polygon: insetPoly,
      netAreaSqM: double.parse(netAreaSqM.toStringAsFixed(2)),
      wattagePerSqM: wattagePerSqM,
      totalWatts: double.parse((netAreaSqM * wattagePerSqM).toStringAsFixed(0)),
      thermostatPosition: insetPoly.isNotEmpty ? insetPoly.first : center,
    );
  }

  static double recommendedRadiatorWattsForZone(RoomZone zone) {
    return (zone.areaSqM * 100.0).roundToDouble();
  }

  static List<ValidationIssue> validateEngineering(ProjectDocument doc) {
    final issues = <ValidationIssue>[];
    for (final item in doc.engineeringItems) {
      if (item.status == RenovationStatus.demolish) continue;
      if (item.kind == EngineeringKind.pipeDrain50) {
        if (item.slopeCmPerM < 2.0 || item.slopeCmPerM > 3.0) {
          issues.add(
            ValidationIssue(
              id: 'drain_slope_${item.id}',
              severity: ValidationSeverity.warning,
              code: 'vk_drain_slope',
              title:
                  'Уклон канализации Ø50 вне нормы (${item.slopeCmPerM.toStringAsFixed(1)} см/м)',
              description:
                  'СНиП / СП для Ø50 мм требует уклон 2.0–3.0 см/м (текущий ${item.slopeCmPerM.toStringAsFixed(1)} см/м).',
              worldPosition: item.position,
              highlightSegmentA: item.position,
              highlightSegmentB: item.endPosition,
              entityIds: [item.id],
            ),
          );
        }
        if (item.lengthMeters > 3.5) {
          issues.add(
            ValidationIssue(
              id: 'drain_len_${item.id}',
              severity: ValidationSeverity.info,
              code: 'vk_drain_length',
              title: 'Длинный участок канализации Ø50 (${item.lengthMeters.toStringAsFixed(1)} м)',
              description:
                  'Горизонтальный отвод Ø50 > 3.5 м рекомендуется увеличить до Ø75 или добавить ревизию.',
              worldPosition: item.position,
              highlightSegmentA: item.position,
              highlightSegmentB: item.endPosition,
              entityIds: [item.id],
            ),
          );
        }
      }
    }
    return issues;
  }

  static EngineeringReport calculateReport(ProjectDocument doc) {
    int manifoldOutlets = 0;
    double coldPipeM = 0.0;
    double hotPipeM = 0.0;
    double drain50M = 0.0;
    double sewer110 = 0.0;
    int towelRails = 0;
    int thermostats = 0;
    double radiatorsWatts = 0.0;
    int radiatorsCount = 0;
    int splitIndoor = 0;
    int splitOutdoor = 0;
    double acDrainM = 0.0;

    // Count plumbing consumers from furniture automatically if manifold exists or general calc
    int autoConsumers = 0;
    for (final obj in doc.objects) {
      final lower = obj.name.toLowerCase();
      if (lower.contains('унитаз') ||
          lower.contains('раковин') ||
          lower.contains('мойк') ||
          lower.contains('ванн') ||
          lower.contains('душев') ||
          lower.contains('стиральн') ||
          lower.contains('посудомо')) {
        autoConsumers++;
      }
    }

    for (final item in doc.engineeringItems) {
      if (item.status == RenovationStatus.demolish) continue;
      switch (item.kind) {
        case EngineeringKind.manifold:
          manifoldOutlets +=
              item.manifoldOutlets > 0 ? item.manifoldOutlets : math.max(4, autoConsumers);
          break;
        case EngineeringKind.pipeCold:
          coldPipeM += math.max(1.0, item.lengthMeters);
          break;
        case EngineeringKind.pipeHot:
          hotPipeM += math.max(1.0, item.lengthMeters);
          break;
        case EngineeringKind.pipeDrain50:
          drain50M += math.max(1.0, item.lengthMeters);
          break;
        case EngineeringKind.sewerRiser110:
          sewer110 += 1;
          break;
        case EngineeringKind.towelRail:
          towelRails++;
          break;
        case EngineeringKind.thermostat:
          thermostats++;
          break;
        case EngineeringKind.radiator:
          radiatorsCount++;
          radiatorsWatts += item.powerWatts > 0 ? item.powerWatts : 1200.0;
          break;
        case EngineeringKind.splitIndoor:
          splitIndoor++;
          break;
        case EngineeringKind.splitOutdoor:
          splitOutdoor++;
          break;
        case EngineeringKind.acDrainLine:
          acDrainM += math.max(1.0, item.lengthMeters);
          break;
        case EngineeringKind.coldWaterRiser:
        case EngineeringKind.hotWaterRiser:
          break;
      }
    }

    if (manifoldOutlets == 0 && autoConsumers > 0 && doc.engineeringItems.any((e) => e.system == EngineeringSystem.plumbing)) {
      manifoldOutlets = autoConsumers;
    }

    double hfArea = 0.0;
    double hfWatts = 0.0;
    for (final hf in doc.heatedFloorZones) {
      hfArea += hf.netAreaSqM;
      hfWatts += hf.totalWatts;
      if (hf.thermostatPosition != null) thermostats++;
    }

    return EngineeringReport(
      manifoldOutletsCount: manifoldOutlets,
      coldPipeMeters: double.parse(coldPipeM.toStringAsFixed(2)),
      hotPipeMeters: double.parse(hotPipeM.toStringAsFixed(2)),
      drain50Meters: double.parse(drain50M.toStringAsFixed(2)),
      sewer110Count: sewer110,
      towelRailCount: towelRails,
      heatedFloorNetAreaSqM: double.parse(hfArea.toStringAsFixed(2)),
      heatedFloorTotalWatts: hfWatts.roundToDouble(),
      thermostatsCount: thermostats,
      radiatorsTotalWatts: radiatorsWatts.roundToDouble(),
      radiatorsCount: radiatorsCount,
      splitIndoorCount: splitIndoor,
      splitOutdoorCount: splitOutdoor,
      acDrainMeters: double.parse(acDrainM.toStringAsFixed(2)),
      engineeringIssues: validateEngineering(doc),
    );
  }
}
