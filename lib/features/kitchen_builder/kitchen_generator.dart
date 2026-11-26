import 'dart:math' as math;

import '../../core/geometry/electrical_snap.dart';
import '../../core/geometry/vec2.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/electrical_item.dart';
import '../../domain/models/interior_object.dart';
import '../../domain/models/wall.dart';

enum KitchenLayoutType { linear, lShape, uShape }

class WorkTriangleReport {
  final double fridgeToSinkM;
  final double sinkToHobM;
  final double hobToFridgeM;
  final double totalPerimeterM;
  final bool isOptimal;
  final String recommendation;

  const WorkTriangleReport({
    required this.fridgeToSinkM,
    required this.sinkToHobM,
    required this.hobToFridgeM,
    required this.totalPerimeterM,
    required this.isOptimal,
    required this.recommendation,
  });
}

class KitchenBuildResult {
  final List<InteriorObject> objects;
  final List<ElectricalItem> electricalItems;
  final WorkTriangleReport workTriangle;
  final double totalRunLengthM;
  final double backsplashAreaSqM;

  const KitchenBuildResult({
    required this.objects,
    required this.electricalItems,
    required this.workTriangle,
    required this.totalRunLengthM,
    required this.backsplashAreaSqM,
  });
}

abstract final class KitchenGenerator {
  static const List<int> allowedModuleWidthsMm = [450, 600, 800];

  static KitchenBuildResult generate({
    required KitchenLayoutType layout,
    required Vec2 originWorld,
    double rotationDeg = 0.0,
    int moduleWidthMm = 600,
    double totalLengthM = 3.0,
    double wingLengthM = 2.0,
    bool includeDishwasher = true,
    bool includeFridge = true,
    List<Wall> walls = const [],
  }) {
    final modW = (allowedModuleWidthsMm.contains(moduleWidthMm)
            ? moduleWidthMm
            : 600) /
        1000.0;
    const double depthM = 0.60;
    const double baseHeightM = 0.85;
    final rad = rotationDeg * math.pi / 180.0;
    final dir = Vec2(math.cos(rad), math.sin(rad));
    final perp = Vec2(-dir.y, dir.x); // +Y faces into room

    final objects = <InteriorObject>[];
    final elec = <ElectricalItem>[];
    final wallGeos = walls.map((w) => w.toGeo()).toList();

    Vec2? fridgePos;
    Vec2? sinkPos;
    Vec2? hobPos;
    double totalRunM = 0.0;

    void placeModule({
      required String name,
      required Vec2 centerWorld,
      required double widthM,
      required double depthMVal,
      required double heightMVal,
      required double rotDeg,
      String category = 'Кухня',
    }) {
      objects.add(
        InteriorObject(
          category: category,
          name: name,
          position: centerWorld,
          widthMeters: widthM,
          depthMeters: depthMVal,
          heightMeters: heightMVal,
          rotationDeg: rotDeg,
        ),
      );
    }

    void addSocketNear({
      required String name,
      required String subType,
      required Vec2 rawPos,
      required double heightMm,
      required String circuitGroupId,
      required String groupLabel,
    }) {
      final snapRes = ElectricalSnap.snapElectricalToWall(
        rawPos,
        false,
        wallGeos,
      );
      elec.add(
        ElectricalItem(
          name: name,
          type: ElectricalType.socket,
          subType: subType,
          position: wallGeos.isNotEmpty ? snapRes.pos : rawPos,
          rotationDeg: wallGeos.isNotEmpty ? snapRes.angleDeg : rotationDeg,
          heightFromFloorMm: heightMm,
          hostWallId: snapRes.wall?.id,
          tAlongWall: snapRes.tAlongWall,
          sideSign: snapRes.sideSign,
          circuitGroupId: circuitGroupId,
          groupLabel: groupLabel,
        ),
      );
    }

    // Main run along dir
    final mainLenM = math.max(1.8, totalLengthM);
    double cursorM = 0.0;

    if (includeFridge) {
      const fridgeW = 0.60;
      const fridgeD = 0.65;
      final c = originWorld +
          dir * ((cursorM + fridgeW / 2.0) * 100.0) +
          perp * (fridgeD * 50.0);
      placeModule(
        name: 'Холодильник',
        centerWorld: c,
        widthM: fridgeW,
        depthMVal: fridgeD,
        heightMVal: 1.95,
        rotDeg: rotationDeg,
        category: 'Бытовая техника',
      );
      fridgePos = c;
      addSocketNear(
        name: 'Розетка холодильника',
        subType: 'socket_single',
        rawPos: originWorld + dir * ((cursorM + fridgeW / 2.0) * 100.0),
        heightMm: 300.0,
        circuitGroupId: 'ГР-2',
        groupLabel: 'Холодильник',
      );
      cursorM += fridgeW;
      totalRunM += fridgeW;
    }

    // Sink module
    {
      final sinkW = modW;
      final c = originWorld +
          dir * ((cursorM + sinkW / 2.0) * 100.0) +
          perp * (depthM * 50.0);
      placeModule(
        name: 'Мойка кухонная $moduleWidthMmмм',
        centerWorld: c,
        widthM: sinkW,
        depthMVal: depthM,
        heightMVal: baseHeightM,
        rotDeg: rotationDeg,
      );
      sinkPos = c;
      cursorM += sinkW;
      totalRunM += sinkW;
    }

    if (includeDishwasher) {
      final dwW = modW == 0.8 ? 0.60 : modW;
      final c = originWorld +
          dir * ((cursorM + dwW / 2.0) * 100.0) +
          perp * (depthM * 50.0);
      placeModule(
        name: 'Посудомоечная машина ${(dwW * 1000).round()}мм',
        centerWorld: c,
        widthM: dwW,
        depthMVal: depthM,
        heightMVal: baseHeightM,
        rotDeg: rotationDeg,
        category: 'Бытовая техника',
      );
      addSocketNear(
        name: 'Розетка ПММ (IP44)',
        subType: 'socket_ip44',
        rawPos: originWorld + dir * ((cursorM + dwW / 2.0) * 100.0),
        heightMm: 300.0,
        circuitGroupId: 'ГР-3',
        groupLabel: 'ПММ',
      );
      cursorM += dwW;
      totalRunM += dwW;
    }

    // Remaining main modules + hob if linear
    while (cursorM + modW <= mainLenM + 0.05) {
      final isHobSlot =
          layout == KitchenLayoutType.linear &&
          hobPos == null &&
          cursorM + modW * 1.5 >= mainLenM;
      final c = originWorld +
          dir * ((cursorM + modW / 2.0) * 100.0) +
          perp * (depthM * 50.0);
      if (isHobSlot) {
        placeModule(
          name: 'Плита / Варочная панель $moduleWidthMmмм',
          centerWorld: c,
          widthM: modW,
          depthMVal: depthM,
          heightMVal: baseHeightM,
          rotDeg: rotationDeg,
          category: 'Бытовая техника',
        );
        hobPos = c;
      } else {
        placeModule(
          name: 'Кухонный модуль $moduleWidthMmмм',
          centerWorld: c,
          widthM: modW,
          depthMVal: depthM,
          heightMVal: baseHeightM,
          rotDeg: rotationDeg,
        );
        addSocketNear(
          name: 'Розетка фартука',
          subType: 'socket_kitchen',
          rawPos: originWorld + dir * ((cursorM + modW / 2.0) * 100.0),
          heightMm: 1050.0,
          circuitGroupId: 'ГР-3',
          groupLabel: 'Фартук',
        );
      }
      cursorM += modW;
      totalRunM += modW;
    }

    // L-shape or U-shape wing(s)
    if (layout == KitchenLayoutType.lShape ||
        layout == KitchenLayoutType.uShape) {
      final wingOrigin = originWorld +
          dir * ((mainLenM - depthM / 2.0) * 100.0) +
          perp * (depthM * 100.0);
      final wingRot = (rotationDeg + 90.0) % 360.0;
      double wingCursor = 0.0;
      final wingTarget = math.max(1.2, wingLengthM);
      while (wingCursor + modW <= wingTarget + 0.05) {
        final c = wingOrigin + perp * ((wingCursor + modW / 2.0) * 100.0);
        if (hobPos == null) {
          placeModule(
            name: 'Плита / Варочная панель $moduleWidthMmмм',
            centerWorld: c,
            widthM: modW,
            depthMVal: depthM,
            heightMVal: baseHeightM,
            rotDeg: wingRot,
            category: 'Бытовая техника',
          );
          hobPos = c;
        } else {
          placeModule(
            name: 'Кухонный модуль $moduleWidthMmмм',
            centerWorld: c,
            widthM: modW,
            depthMVal: depthM,
            heightMVal: baseHeightM,
            rotDeg: wingRot,
          );
        }
        wingCursor += modW;
        totalRunM += modW;
      }
    }

    if (layout == KitchenLayoutType.uShape) {
      final leftWingOrigin =
          originWorld + dir * (depthM * 50.0) + perp * (depthM * 100.0);
      final leftRot = (rotationDeg + 90.0) % 360.0;
      double wingCursor = 0.0;
      final wingTarget = math.max(1.2, wingLengthM);
      while (wingCursor + modW <= wingTarget + 0.05) {
        final c = leftWingOrigin + perp * ((wingCursor + modW / 2.0) * 100.0);
        placeModule(
          name: 'Кухонный пенал/модуль $moduleWidthMmмм',
          centerWorld: c,
          widthM: modW,
          depthMVal: depthM,
          heightMVal: baseHeightM,
          rotDeg: leftRot,
        );
        wingCursor += modW;
        totalRunM += modW;
      }
    }

    // Ensure hob exists even on short linear kitchens
    if (hobPos == null && objects.isNotEmpty) {
      final last = objects.last;
      last.name = 'Плита / Варочная панель $moduleWidthMmмм';
      last.category = 'Бытовая техника';
      hobPos = last.position;
    }

    if (hobPos != null) {
      addSocketNear(
        name: 'Силовая розетка варочной 32А',
        subType: 'socket_power',
        rawPos: hobPos,
        heightMm: 100.0,
        circuitGroupId: 'ГР-4',
        groupLabel: 'Варочная 32А',
      );
      addSocketNear(
        name: 'Розетка вытяжки',
        subType: 'socket_single',
        rawPos: hobPos,
        heightMm: 2100.0,
        circuitGroupId: 'ГР-2',
        groupLabel: 'Вытяжка',
      );
    }

    final fPt = fridgePos ?? originWorld;
    final sPt = sinkPos;
    final hPt = hobPos ?? originWorld + dir * 200.0;

    final dFS = (fPt - sPt).length / 100.0;
    final dSH = (sPt - hPt).length / 100.0;
    final dHF = (hPt - fPt).length / 100.0;
    final perim = dFS + dSH + dHF;
    final optimal = perim >= 3.5 && perim <= 7.5;
    final rec = optimal
        ? 'Оптимальный рабочий треугольник (${perim.toStringAsFixed(2)} м, норма 3.5–7.5 м)'
        : (perim < 3.5
            ? 'Треугольник компактный (${perim.toStringAsFixed(2)} м < 3.5 м) — увеличьте дистанцию между мойкой и плитой'
            : 'Треугольник растянут (${perim.toStringAsFixed(2)} м > 7.5 м) — сблизьте холодильник и рабочую зону');

    return KitchenBuildResult(
      objects: objects,
      electricalItems: elec,
      workTriangle: WorkTriangleReport(
        fridgeToSinkM: double.parse(dFS.toStringAsFixed(2)),
        sinkToHobM: double.parse(dSH.toStringAsFixed(2)),
        hobToFridgeM: double.parse(dHF.toStringAsFixed(2)),
        totalPerimeterM: double.parse(perim.toStringAsFixed(2)),
        isOptimal: optimal,
        recommendation: rec,
      ),
      totalRunLengthM: double.parse(totalRunM.toStringAsFixed(2)),
      backsplashAreaSqM: double.parse((totalRunM * 0.60).toStringAsFixed(2)),
    );
  }
}
