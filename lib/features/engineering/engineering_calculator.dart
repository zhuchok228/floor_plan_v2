import 'dart:math' as math;

import '../../core/geometry/polygon_ops.dart';
import '../../core/geometry/validation_service.dart';
import '../../core/geometry/vec2.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/engineering_item.dart';
import '../../domain/models/interior_object.dart';
import '../../domain/models/project_document.dart';
import '../../domain/models/room_zone.dart';

enum HeatedFloorAlertLevel { info, warning, danger }

class HeatedFloorWarning {
  final HeatedFloorAlertLevel level;
  final String title;
  final String message;

  const HeatedFloorWarning({
    required this.level,
    required this.title,
    required this.message,
  });
}

class CoilCutAllocation {
  final int coilNumber;
  final double coilLengthM;
  final List<int> loopNumbers;
  final List<double> loopLengthsM;
  final double usedM;
  final double leftoverM;

  const CoilCutAllocation({
    required this.coilNumber,
    required this.coilLengthM,
    required this.loopNumbers,
    required this.loopLengthsM,
    required this.usedM,
    required this.leftoverM,
  });
}

class HeatedFloorCoilPlan {
  final int enteredCoilCount;
  final double coilLengthM;
  final int requiredCoilCount;
  final bool cannotFitSingleLoop;
  final bool isEnough;
  final int missingCoils;
  final double totalLeftoverM;
  final List<CoilCutAllocation> allocations;
  final String recommendation;

  const HeatedFloorCoilPlan({
    required this.enteredCoilCount,
    required this.coilLengthM,
    required this.requiredCoilCount,
    required this.cannotFitSingleLoop,
    required this.isEnough,
    required this.missingCoils,
    required this.totalLeftoverM,
    required this.allocations,
    required this.recommendation,
  });
}

class HeatedFloorCalcResult {
  final double grossAreaSqM;
  final double activeAreaSqM;
  final double mainAreaSqM;
  final double edgeAreaSqM;
  final double mainPipeM;
  final double edgePipeM;
  final double manifoldFeedM;
  final double totalPipeM;
  final double pipePerSqM;
  final int loops;
  final double loopLengthM;
  final double waterVolumeL;

  final double heatLossWatts;
  final double specificFluxWPerSqM;
  final double maxFluxWPerSqM;
  final double surfaceTempC;
  final double maxSurfaceTempC;
  final double tempMarginC;
  final double fluxMarginWPerSqM;
  final double meanWaterTempC;
  final double supplyTempC;
  final double returnTempC;

  final double flowLoopLpm;
  final double flowTotalLpm;
  final double velocityMs;
  final double reynolds;
  final double pressureDropKpa;

  final HeatedFloorCoilPlan coilPlan;
  final List<HeatedFloorWarning> warnings;
  final HeatedFloorAlertLevel overallLevel;
  final String? fixHint;

  const HeatedFloorCalcResult({
    required this.grossAreaSqM,
    required this.activeAreaSqM,
    required this.mainAreaSqM,
    required this.edgeAreaSqM,
    required this.mainPipeM,
    required this.edgePipeM,
    required this.manifoldFeedM,
    required this.totalPipeM,
    required this.pipePerSqM,
    required this.loops,
    required this.loopLengthM,
    required this.waterVolumeL,
    required this.heatLossWatts,
    required this.specificFluxWPerSqM,
    required this.maxFluxWPerSqM,
    required this.surfaceTempC,
    required this.maxSurfaceTempC,
    required this.tempMarginC,
    required this.fluxMarginWPerSqM,
    required this.meanWaterTempC,
    required this.supplyTempC,
    required this.returnTempC,
    required this.flowLoopLpm,
    required this.flowTotalLpm,
    required this.velocityMs,
    required this.reynolds,
    required this.pressureDropKpa,
    required this.coilPlan,
    required this.warnings,
    required this.overallLevel,
    this.fixHint,
  });
}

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

  /// Builds an independent HeatedFloorZone from a user-drawn polygon
  /// (not locked to full room perimeter).
  static HeatedFloorZone buildCustomHeatedFloorZone({
    required List<Vec2> polygon,
    required String name,
    List<InteriorObject> objects = const [],
    double wattagePerSqM = 150.0,
  }) {
    final grossSqM =
        polygon.length >= 3 ? PolygonOps.areaSqM(polygon) : 0.0;
    double blockedAreaSqM = 0.0;
    for (final obj in objects) {
      if (!isFixedFurnitureForHeatedFloor(obj)) continue;
      if (polygon.length >= 3 && PolygonOps.pointInPolygon(obj.position, polygon)) {
        blockedAreaSqM += obj.widthMeters * obj.depthMeters;
      }
    }
    final netAreaSqM = math.max(0.0, grossSqM - blockedAreaSqM);
    final center = polygon.length >= 3
        ? PolygonOps.visualCentroid(polygon)
        : Vec2.zero;

    return HeatedFloorZone(
      zoneId: '',
      name: name,
      polygon: List<Vec2>.from(polygon),
      netAreaSqM: double.parse(netAreaSqM.toStringAsFixed(2)),
      wattagePerSqM: wattagePerSqM,
      totalWatts: double.parse((netAreaSqM * wattagePerSqM).toStringAsFixed(0)),
      thermostatPosition: polygon.isNotEmpty ? polygon.first : center,
    );
  }

  static double _qFromDelta(double dT) =>
      dT > 0 ? 8.92 * math.pow(dT, 1.1).toDouble() : 0.0;

  static double _deltaFromQ(double q) =>
      q > 0 ? math.pow(q / 8.92, 1.0 / 1.1).toDouble() : 0.0;

  static double _colebrook(double re, double k, double d) {
    if (re <= 0) return 0.0;
    if (re < 2300) return 64.0 / re;
    double f = 0.02;
    for (int i = 0; i < 8; i++) {
      final denom = k / (3.7 * d) + 2.51 / (re * math.sqrt(f));
      if (denom <= 0) break;
      final x = -2.0 * (math.log(denom) / math.ln10);
      if (x.abs() < 1e-9) break;
      f = 1.0 / (x * x);
    }
    return f;
  }

  static HeatedFloorCoilPlan _computeCoilPlan({
    required int loops,
    required double loopLen,
    required int enteredCoilCount,
    required double coilLengthM,
  }) {
    final double safeCoilLen = coilLengthM.clamp(20.0, 1000.0);
    if (loops <= 0 || loopLen <= 0.0) {
      return HeatedFloorCoilPlan(
        enteredCoilCount: enteredCoilCount,
        coilLengthM: safeCoilLen,
        requiredCoilCount: 0,
        cannotFitSingleLoop: false,
        isEnough: true,
        missingCoils: 0,
        totalLeftoverM: 0.0,
        allocations: const [],
        recommendation: '',
      );
    }

    if (loopLen > safeCoilLen + 0.05) {
      return HeatedFloorCoilPlan(
        enteredCoilCount: enteredCoilCount,
        coilLengthM: safeCoilLen,
        requiredCoilCount: loops,
        cannotFitSingleLoop: true,
        isEnough: false,
        missingCoils: loops,
        totalLeftoverM: 0.0,
        allocations: const [],
        recommendation:
            'Один контур (${loopLen.toStringAsFixed(1)} м) длиннее бухты (${safeCoilLen.round()} м) — стыки в стяжке запрещены. Уменьшите макс. длину контура до ≤ ${(safeCoilLen - 5).floor()} м или возьмите бухту длиннее.',
      );
    }

    // First-Fit bin packing: unbroken pipe loop per coil
    final List<({List<int> loops, List<double> lens, double remaining})> bins = [];
    for (int i = 1; i <= loops; i++) {
      bool placed = false;
      for (final bin in bins) {
        if (bin.remaining + 1e-6 >= loopLen) {
          bin.loops.add(i);
          bin.lens.add(loopLen);
          // update remaining via index replacement below
          placed = true;
          break;
        }
      }
      if (!placed) {
        bins.add((loops: [i], lens: [loopLen], remaining: safeCoilLen - loopLen));
      } else {
        // Recompute remaining on matching bin
        for (int b = 0; b < bins.length; b++) {
          final used = bins[b].lens.fold(0.0, (a, c) => a + c);
          bins[b] = (
            loops: bins[b].loops,
            lens: bins[b].lens,
            remaining: math.max(0.0, safeCoilLen - used),
          );
        }
      }
    }

    final allocations = <CoilCutAllocation>[];
    double totalLeftover = 0.0;
    for (int i = 0; i < bins.length; i++) {
      final b = bins[i];
      final used = b.lens.fold(0.0, (a, c) => a + c);
      final left = math.max(0.0, safeCoilLen - used);
      totalLeftover += left;
      allocations.add(
        CoilCutAllocation(
          coilNumber: i + 1,
          coilLengthM: safeCoilLen,
          loopNumbers: b.loops,
          loopLengthsM: b.lens,
          usedM: used,
          leftoverM: left,
        ),
      );
    }

    final reqCount = allocations.length;
    final missing = math.max(0, reqCount - enteredCoilCount);
    final isEnough = enteredCoilCount >= reqCount;

    String rec = '';
    if (!isEnough) {
      rec =
          'Не хватает бухт: нужно $reqCount × ${safeCoilLen.round()} м (докупить ещё $missing шт.).';
    } else if (safeCoilLen <= 120.0 && loops >= 2 && loopLen > safeCoilLen * 0.52) {
      // High scrap due to 100m coil when loop > 52m
      final totalLen = loops * loopLen;
      final coils200 = (totalLen / 200.0).ceil();
      rec =
          'В бухте ${safeCoilLen.round()} м помещается только 1 контур (${loopLen.toStringAsFixed(0)} м), много обрезков (${totalLeftover.toStringAsFixed(0)} м). Выгоднее бухты по 200 м (~$coils200 шт.).';
    } else {
      rec =
          'Раскрой без стыков: $reqCount × ${safeCoilLen.round()} м, обрезки ${totalLeftover.toStringAsFixed(1)} м.';
    }

    return HeatedFloorCoilPlan(
      enteredCoilCount: enteredCoilCount,
      coilLengthM: safeCoilLen,
      requiredCoilCount: reqCount,
      cannotFitSingleLoop: false,
      isEnough: isEnough,
      missingCoils: missing,
      totalLeftoverM: totalLeftover,
      allocations: allocations,
      recommendation: rec,
    );
  }

  /// Full hydraulic + thermal + pipe + coil calculation aligned with inner.su
  /// (СП 60.13330.2020 п. 14.18, EN 1264-2/3, Colebrook-White).
  static HeatedFloorCalcResult calculateHeatedFloor(HeatedFloorZone hf) {
    const double rho = 992.0;
    const double cp = 4187.0;
    const double nu = 6.58e-7;
    const double kro = 0.000007;

    final ({double di, double volPerM}) pipeSpec = switch (hf.pipeDiameterMm) {
      17 => (di: 0.013, volPerM: 0.1327),
      20 => (di: 0.016, volPerM: 0.2011),
      _ => (di: 0.012, volPerM: 0.1131),
    };

    final double grossArea = math.max(0.0, hf.netAreaSqM);
    final double furn = hf.furniturePercent.clamp(0.0, 60.0);
    final double sActive = grossArea * (1.0 - furn / 100.0);
    final double edgeW = hf.edgeZoneWidthM.clamp(0.0, 1.0);
    final double edgeL = hf.edgeWallLengthM.clamp(0.0, 100.0);
    final double sEdgeReq = edgeW * edgeL;
    final double sEdge = math.min(sEdgeReq, sActive * 0.5);
    final double sMain = math.max(sActive - sEdge, 0.0);

    final double stepMm = hf.pipeSpacingMm.clamp(50.0, 400.0);
    final double stepM = stepMm / 1000.0;
    final double kTurn = hf.layoutScheme == 'serpentine' ? 1.05 : 1.10;
    final double lMain = sActive > 0 ? sMain / stepM : 0.0;
    final double lEdge = sActive > 0 ? sEdge / 0.1 : 0.0;
    final double lManif = sActive > 0 ? 2.0 * hf.feedLengthM.clamp(0.0, 50.0) : 0.0;
    final double lTotal = sActive > 0 ? (lMain + lEdge) * kTurn + lManif : 0.0;

    final double lMax = hf.maxLoopLengthM.clamp(30.0, 150.0);
    final int loops = sActive > 0 && lTotal > 0 ? math.max(1, (lTotal / lMax).ceil()).clamp(1, 24) : 1;
    final double loopLen = lTotal / loops;
    final double perM2 = sActive > 0 ? lTotal / sActive : 0.0;
    final double vol = lTotal * pipeSpec.volPerM;

    final double qWatts = hf.heatLossWatts > 0 ? hf.heatLossWatts : sActive * 70.0;
    final double q = sActive > 0 ? qWatts / sActive : 0.0;
    final double tAir = hf.airTempC.clamp(15.0, 30.0);
    final double tSurfMax = hf.maxSurfaceTempC.clamp(20.0, 35.0);
    final double dT = hf.deltaTK.clamp(3.0, 15.0);
    final double screedM = hf.screedThicknessMm.clamp(20.0, 120.0) / 1000.0;
    final double lam = hf.screedLambda.clamp(0.5, 2.5);
    final double rFloor = hf.floorCoverR.clamp(0.0, 0.30);

    final double qMax = _qFromDelta(tSurfMax - tAir);
    final double tSurf = tAir + _deltaFromQ(q);
    final double rUp = rFloor + screedM / lam;
    final double tM = tSurf + q * rUp;
    final double tSup = tM + dT / 2.0;
    final double tRet = tM - dT / 2.0;

    final double qLoop = loops > 0 ? qWatts / loops : 0.0;
    final double gLoop = qLoop / (cp * dT);
    final double gTot = qWatts / (cp * dT);
    final double areaPipe = math.pi * pipeSpec.di * pipeSpec.di / 4.0;
    final double v = areaPipe > 0 ? gLoop / (rho * areaPipe) : 0.0;
    final double re = v * pipeSpec.di / nu;
    final double f = _colebrook(re, kro, pipeSpec.di);
    final double dpFric =
        pipeSpec.di > 0 ? f * (loopLen / pipeSpec.di) * (rho * v * v / 2.0) : 0.0;
    final double dp = dpFric * 1.2 / 1000.0;

    final coilPlan = _computeCoilPlan(
      loops: sActive > 0 ? loops : 0,
      loopLen: loopLen,
      enteredCoilCount: hf.coilCount,
      coilLengthM: hf.coilLengthM,
    );

    final warnings = <HeatedFloorWarning>[];
    String? fixHint;

    if (qMax <= 0) {
      fixHint =
          'Температура воздуха ${tAir.toStringAsFixed(1)} °C не ниже предела пола ${tSurfMax.toStringAsFixed(0)} °C. Снизьте температуру воздуха или смените тип помещения.';
      warnings.add(HeatedFloorWarning(
        level: HeatedFloorAlertLevel.danger,
        title: 'Противоречие в исходных данных',
        message: fixHint,
      ));
    }
    if (sActive > 0 && q > qMax + 0.05) {
      final msg =
          'Требуется ${q.round()} Вт/м² при пределе ${qMax.round()} Вт/м² (поверхность > ${tSurfMax.round()} °C по СП 60.13330.2020 п. 14.18). Снизьте теплопотери или добавьте радиаторы.';
      fixHint ??= msg;
      warnings.add(HeatedFloorWarning(
        level: HeatedFloorAlertLevel.danger,
        title: 'Превышен предельный тепловой поток',
        message: msg,
      ));
    } else if (sActive > 0 && q >= qMax * 0.95 && qMax > 0) {
      warnings.add(HeatedFloorWarning(
        level: HeatedFloorAlertLevel.warning,
        title: 'Поток близок к пределу нормы',
        message:
            '${q.toStringAsFixed(1)} из ${qMax.toStringAsFixed(1)} Вт/м² — запас менее 5%.',
      ));
    }

    if (sActive > 0 && tSup > 50.0) {
      final msg =
          'Расчётная подача ${tSup.toStringAsFixed(1)} °C выше 50 °C (прил. Б СП 60.13330.2020). Выберите покрытие с меньшим R или увеличьте площадь.';
      fixHint ??= msg;
      warnings.add(HeatedFloorWarning(
        level: HeatedFloorAlertLevel.danger,
        title: 'Температура подачи выше 50 °C',
        message: msg,
      ));
    }

    if (sActive > 0 && dp > 25.0) {
      final msg =
          'Потери давления ${dp.toStringAsFixed(1)} кПа превышают 25 кПа. Уменьшите макс. длину контура (увеличьте число петель) или возьмите трубу Ø20.';
      fixHint ??= msg;
      warnings.add(HeatedFloorWarning(
        level: HeatedFloorAlertLevel.danger,
        title: 'Потери давления > 25 кПа',
        message: msg,
      ));
    } else if (sActive > 0 && dp > 20.0) {
      warnings.add(HeatedFloorWarning(
        level: HeatedFloorAlertLevel.warning,
        title: 'Потери давления близки к пределу',
        message: 'Расчётные потери ${dp.toStringAsFixed(1)} кПа (ориентир 20–25 кПа).',
      ));
    }

    if (sActive > 0 && v > 0.5) {
      warnings.add(HeatedFloorWarning(
        level: HeatedFloorAlertLevel.warning,
        title: 'Скорость > 0,5 м/с (риск шума)',
        message:
            'v = ${v.toStringAsFixed(2)} м/с. Увеличьте число контуров или диаметр трубы.',
      ));
    } else if (sActive > 0 && v > 0 && v < 0.15) {
      warnings.add(HeatedFloorWarning(
        level: HeatedFloorAlertLevel.warning,
        title: 'Скорость < 0,15 м/с (завоздушивание)',
        message:
            'v = ${v.toStringAsFixed(2)} м/с — воздух может не выноситься потоком.',
      ));
    }

    if (stepMm > 250.0) {
      warnings.add(const HeatedFloorWarning(
        level: HeatedFloorAlertLevel.info,
        title: 'Крупный шаг (> 250 мм)',
        message: 'Возможна ощутимая «зебра» между витками. Для жилых зон лучше 150–200 мм.',
      ));
    }
    if (hf.screedThicknessMm < 45.0) {
      warnings.add(const HeatedFloorWarning(
        level: HeatedFloorAlertLevel.info,
        title: 'Тонкая стяжка (< 45 мм)',
        message: 'Для ЦПС класса F4 по DIN 18560-2 над верхом трубы нужно ≥ 45 мм.',
      ));
    }
    if (sEdgeReq > sEdge + 0.01) {
      warnings.add(HeatedFloorWarning(
        level: HeatedFloorAlertLevel.warning,
        title: 'Краевая зона ограничена 50% площади',
        message:
            'По размерам выходило ${sEdgeReq.toStringAsFixed(1)} м², в расчёт принято ${sEdge.toStringAsFixed(1)} м².',
      ));
    }

    if (coilPlan.cannotFitSingleLoop) {
      fixHint ??= coilPlan.recommendation;
      warnings.add(HeatedFloorWarning(
        level: HeatedFloorAlertLevel.danger,
        title: 'Контур не помещается в бухту',
        message: coilPlan.recommendation,
      ));
    } else if (hf.coilCount > 0 && !coilPlan.isEnough) {
      fixHint ??= coilPlan.recommendation;
      warnings.add(HeatedFloorWarning(
        level: HeatedFloorAlertLevel.warning,
        title: 'Не хватает бухт трубы',
        message: coilPlan.recommendation,
      ));
    }

    var overall = HeatedFloorAlertLevel.info;
    for (final w in warnings) {
      if (w.level == HeatedFloorAlertLevel.danger) {
        overall = HeatedFloorAlertLevel.danger;
        break;
      }
      if (w.level == HeatedFloorAlertLevel.warning) {
        overall = HeatedFloorAlertLevel.warning;
      }
    }

    return HeatedFloorCalcResult(
      grossAreaSqM: grossArea,
      activeAreaSqM: sActive,
      mainAreaSqM: sMain,
      edgeAreaSqM: sEdge,
      mainPipeM: lMain,
      edgePipeM: lEdge,
      manifoldFeedM: lManif,
      totalPipeM: lTotal,
      pipePerSqM: perM2,
      loops: loops,
      loopLengthM: loopLen,
      waterVolumeL: vol,
      heatLossWatts: qWatts,
      specificFluxWPerSqM: q,
      maxFluxWPerSqM: qMax,
      surfaceTempC: tSurf,
      maxSurfaceTempC: tSurfMax,
      tempMarginC: tSurfMax - tSurf,
      fluxMarginWPerSqM: qMax - q,
      meanWaterTempC: tM,
      supplyTempC: tSup,
      returnTempC: tRet,
      flowLoopLpm: gLoop * 60.0,
      flowTotalLpm: gTot * 60.0,
      velocityMs: v,
      reynolds: re,
      pressureDropKpa: dp,
      coilPlan: coilPlan,
      warnings: warnings,
      overallLevel: overall,
      fixHint: fixHint,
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
