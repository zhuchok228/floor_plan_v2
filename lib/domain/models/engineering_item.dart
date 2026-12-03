import 'dart:math' as math;

import 'package:uuid/uuid.dart';
import '../../core/geometry/vec2.dart';
import 'editor_enums.dart';

class EngineeringItem {
  static const Uuid _uuid = Uuid();

  final String id;
  EngineeringSystem system;
  EngineeringKind kind;
  String name;
  Vec2 position;
  Vec2? endPosition;
  double rotationDeg;
  String? zoneId;
  String? hostWallId;
  double diameterMm;
  double slopeCmPerM;
  double powerWatts;
  int manifoldOutlets;
  RenovationStatus status;

  EngineeringItem({
    String? id,
    required this.system,
    required this.kind,
    required this.name,
    required this.position,
    this.endPosition,
    this.rotationDeg = 0.0,
    this.zoneId,
    this.hostWallId,
    this.diameterMm = 20.0,
    this.slopeCmPerM = 2.5,
    this.powerWatts = 0.0,
    this.manifoldOutlets = 0,
    this.status = RenovationStatus.newBuild,
  }) : id = (id != null && id.isNotEmpty) ? id : _uuid.v4();

  double get lengthMeters {
    if (endPosition == null) return 0.0;
    return (endPosition! - position).length / 100.0;
  }

  EngineeringItem clone() => EngineeringItem(
        id: id,
        system: system,
        kind: kind,
        name: name,
        position: position,
        endPosition: endPosition,
        rotationDeg: rotationDeg,
        zoneId: zoneId,
        hostWallId: hostWallId,
        diameterMm: diameterMm,
        slopeCmPerM: slopeCmPerM,
        powerWatts: powerWatts,
        manifoldOutlets: manifoldOutlets,
        status: status,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'sys': system.name,
        'kind': kind.name,
        'name': name,
        'px': position.x,
        'py': position.y,
        if (endPosition != null) 'ex': endPosition!.x,
        if (endPosition != null) 'ey': endPosition!.y,
        'rot': rotationDeg,
        if (zoneId != null) 'zoneId': zoneId,
        if (hostWallId != null) 'hostWallId': hostWallId,
        'diam': diameterMm,
        'slope': slopeCmPerM,
        'watts': powerWatts,
        'outlets': manifoldOutlets,
        'status': status.name,
      };

  factory EngineeringItem.fromJson(Map<String, dynamic> m) {
    final ex = (m['ex'] as num?)?.toDouble();
    final ey = (m['ey'] as num?)?.toDouble();
    return EngineeringItem(
      id: m['id'] as String?,
      system: EngineeringSystem.values.firstWhere(
        (s) => s.name == m['sys'],
        orElse: () => EngineeringSystem.plumbing,
      ),
      kind: EngineeringKind.values.firstWhere(
        (k) => k.name == m['kind'],
        orElse: () => EngineeringKind.coldWaterRiser,
      ),
      name: m['name'] as String? ?? 'Инженерный узел',
      position: Vec2(
        (m['px'] as num?)?.toDouble() ?? 0.0,
        (m['py'] as num?)?.toDouble() ?? 0.0,
      ),
      endPosition: (ex != null && ey != null) ? Vec2(ex, ey) : null,
      rotationDeg: (m['rot'] as num?)?.toDouble() ?? 0.0,
      zoneId: m['zoneId'] as String?,
      hostWallId: m['hostWallId'] as String?,
      diameterMm: (m['diam'] as num?)?.toDouble() ?? 20.0,
      slopeCmPerM: (m['slope'] as num?)?.toDouble() ?? 2.5,
      powerWatts: (m['watts'] as num?)?.toDouble() ?? 0.0,
      manifoldOutlets: (m['outlets'] as num?)?.toInt() ?? 0,
      status: RenovationStatus.values.firstWhere(
        (s) => s.name == m['status'],
        orElse: () => RenovationStatus.newBuild,
      ),
    );
  }
}

class HeatedFloorZone {
  static const Uuid _uuid = Uuid();

  final String id;
  String zoneId;
  String name;
  List<Vec2> polygon;
  double netAreaSqM;
  double wattagePerSqM;
  double totalWatts;
  Vec2? thermostatPosition;
  double pipeSpacingMm;
  int pipeDiameterMm;
  double feedLengthM;
  bool isElectric;

  // Extended engineering parameters (inner.su / СП 60.13330.2020 / EN 1264-2)
  double furniturePercent;
  double edgeZoneWidthM;
  double edgeWallLengthM;
  String layoutScheme; // 'snail' | 'serpentine'
  double maxLoopLengthM;
  double heatLossWatts; // 0 => auto (~70 W/m²)
  double airTempC;
  double maxSurfaceTempC; // 29 / 31 / 23 °C
  double floorCoverR; // 0.01 / 0.05 / 0.10 / 0.15 m²·K/W
  double deltaTK; // 5..10 K
  double screedThicknessMm; // >= 45 mm
  double screedLambda; // 1.2..1.4 W/(m·K)
  int coilCount;
  double coilLengthM;

  double get activeAreaSqM =>
      (netAreaSqM * (1.0 - (furniturePercent.clamp(0.0, 60.0) / 100.0)))
          .clamp(0.0, double.infinity);

  double get pipeLengthM {
    final sActive = activeAreaSqM;
    if (sActive <= 0.0) return 0.0;
    final stepM = (pipeSpacingMm > 0 ? pipeSpacingMm : 150.0) / 1000.0;
    final sEdgeReq = edgeZoneWidthM.clamp(0.0, 1.0) * edgeWallLengthM.clamp(0.0, 100.0);
    final sEdge = math.min(sEdgeReq, sActive * 0.5);
    final sMain = math.max(sActive - sEdge, 0.0);
    final kTurn = layoutScheme == 'serpentine' ? 1.05 : 1.10;
    return (sMain / stepM + sEdge / 0.1) * kTurn + 2.0 * feedLengthM;
  }

  int get loopCount {
    final len = pipeLengthM;
    if (len <= 0.0) return 1;
    final lMax = maxLoopLengthM.clamp(30.0, 150.0);
    return (len / lMax).ceil().clamp(1, 24);
  }

  HeatedFloorZone({
    String? id,
    required this.zoneId,
    required this.name,
    required this.polygon,
    required this.netAreaSqM,
    this.wattagePerSqM = 150.0,
    double? totalWatts,
    this.thermostatPosition,
    this.pipeSpacingMm = 150.0,
    this.pipeDiameterMm = 16,
    this.feedLengthM = 4.0,
    this.isElectric = false,
    this.furniturePercent = 0.0,
    this.edgeZoneWidthM = 0.0,
    this.edgeWallLengthM = 0.0,
    this.layoutScheme = 'snail',
    this.maxLoopLengthM = 80.0,
    this.heatLossWatts = 0.0,
    this.airTempC = 20.0,
    this.maxSurfaceTempC = 29.0,
    this.floorCoverR = 0.01,
    this.deltaTK = 7.0,
    this.screedThicknessMm = 45.0,
    this.screedLambda = 1.2,
    this.coilCount = 2,
    this.coilLengthM = 100.0,
  })  : id = (id != null && id.isNotEmpty) ? id : _uuid.v4(),
        totalWatts = totalWatts ?? (netAreaSqM * wattagePerSqM);

  HeatedFloorZone clone() => HeatedFloorZone(
        id: id,
        zoneId: zoneId,
        name: name,
        polygon: List<Vec2>.from(polygon),
        netAreaSqM: netAreaSqM,
        wattagePerSqM: wattagePerSqM,
        totalWatts: totalWatts,
        thermostatPosition: thermostatPosition,
        pipeSpacingMm: pipeSpacingMm,
        pipeDiameterMm: pipeDiameterMm,
        feedLengthM: feedLengthM,
        isElectric: isElectric,
        furniturePercent: furniturePercent,
        edgeZoneWidthM: edgeZoneWidthM,
        edgeWallLengthM: edgeWallLengthM,
        layoutScheme: layoutScheme,
        maxLoopLengthM: maxLoopLengthM,
        heatLossWatts: heatLossWatts,
        airTempC: airTempC,
        maxSurfaceTempC: maxSurfaceTempC,
        floorCoverR: floorCoverR,
        deltaTK: deltaTK,
        screedThicknessMm: screedThicknessMm,
        screedLambda: screedLambda,
        coilCount: coilCount,
        coilLengthM: coilLengthM,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'zoneId': zoneId,
        'name': name,
        'poly': polygon.map((p) => [p.x, p.y]).toList(),
        'netAreaSqM': netAreaSqM,
        'wattagePerSqM': wattagePerSqM,
        'totalWatts': totalWatts,
        if (thermostatPosition != null)
          'thermo': [thermostatPosition!.x, thermostatPosition!.y],
        'pipeSpacingMm': pipeSpacingMm,
        'pipeDiameterMm': pipeDiameterMm,
        'feedLengthM': feedLengthM,
        'isElectric': isElectric,
        'furniturePercent': furniturePercent,
        'edgeZoneWidthM': edgeZoneWidthM,
        'edgeWallLengthM': edgeWallLengthM,
        'layoutScheme': layoutScheme,
        'maxLoopLengthM': maxLoopLengthM,
        'heatLossWatts': heatLossWatts,
        'airTempC': airTempC,
        'maxSurfaceTempC': maxSurfaceTempC,
        'floorCoverR': floorCoverR,
        'deltaTK': deltaTK,
        'screedThicknessMm': screedThicknessMm,
        'screedLambda': screedLambda,
        'coilCount': coilCount,
        'coilLengthM': coilLengthM,
      };

  factory HeatedFloorZone.fromJson(Map<String, dynamic> m) {
    final poly = ((m['poly'] as List?) ?? const [])
        .map(
          (pt) => Vec2((pt[0] as num).toDouble(), (pt[1] as num).toDouble()),
        )
        .toList();
    final thermo = m['thermo'] is List && (m['thermo'] as List).length >= 2
        ? Vec2(
            ((m['thermo'] as List)[0] as num).toDouble(),
            ((m['thermo'] as List)[1] as num).toDouble(),
          )
        : null;
    final netArea = (m['netAreaSqM'] as num?)?.toDouble() ?? 0.0;
    final wPerSqM = (m['wattagePerSqM'] as num?)?.toDouble() ?? 150.0;
    return HeatedFloorZone(
      id: m['id'] as String?,
      zoneId: m['zoneId'] as String? ?? '',
      name: m['name'] as String? ?? 'Тёплый пол',
      polygon: poly,
      netAreaSqM: netArea,
      wattagePerSqM: wPerSqM,
      totalWatts: (m['totalWatts'] as num?)?.toDouble() ?? (netArea * wPerSqM),
      thermostatPosition: thermo,
      pipeSpacingMm: (m['pipeSpacingMm'] as num?)?.toDouble() ?? 150.0,
      pipeDiameterMm: (m['pipeDiameterMm'] as num?)?.toInt() ?? 16,
      feedLengthM: (m['feedLengthM'] as num?)?.toDouble() ?? 4.0,
      isElectric: m['isElectric'] as bool? ?? false,
      furniturePercent: (m['furniturePercent'] as num?)?.toDouble() ?? 0.0,
      edgeZoneWidthM: (m['edgeZoneWidthM'] as num?)?.toDouble() ?? 0.0,
      edgeWallLengthM: (m['edgeWallLengthM'] as num?)?.toDouble() ?? 0.0,
      layoutScheme: m['layoutScheme'] as String? ?? 'snail',
      maxLoopLengthM: (m['maxLoopLengthM'] as num?)?.toDouble() ?? 80.0,
      heatLossWatts: (m['heatLossWatts'] as num?)?.toDouble() ?? 0.0,
      airTempC: (m['airTempC'] as num?)?.toDouble() ?? 20.0,
      maxSurfaceTempC: (m['maxSurfaceTempC'] as num?)?.toDouble() ?? 29.0,
      floorCoverR: (m['floorCoverR'] as num?)?.toDouble() ?? 0.01,
      deltaTK: (m['deltaTK'] as num?)?.toDouble() ?? 7.0,
      screedThicknessMm: (m['screedThicknessMm'] as num?)?.toDouble() ?? 45.0,
      screedLambda: (m['screedLambda'] as num?)?.toDouble() ?? 1.2,
      coilCount: (m['coilCount'] as num?)?.toInt() ?? 2,
      coilLengthM: (m['coilLengthM'] as num?)?.toDouble() ?? 100.0,
    );
  }
}
