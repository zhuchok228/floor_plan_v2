import 'vec2.dart';

/// Lightweight immutable geometry DTO for a wall segment.
/// Keeps `core/geometry` strictly acyclic from `domain/models`.
class WallGeo {
  final String id;
  final Vec2 start;
  final Vec2 end;
  final double thicknessCm;
  final double layersSideACm;
  final double layersSideBCm;
  final double bulgeFactor;
  final String statusName;

  const WallGeo({
    required this.id,
    required this.start,
    required this.end,
    this.thicknessCm = 15.0,
    this.layersSideACm = 0.0,
    this.layersSideBCm = 0.0,
    this.bulgeFactor = 0.0,
    this.statusName = 'existing',
  });

  double get lengthCm => (end - start).length;
  double get lengthM => lengthCm / 100.0;
  double get halfSideACm => thicknessCm / 2.0 + layersSideACm;
  double get halfSideBCm => thicknessCm / 2.0 + layersSideBCm;
  double get totalEffectiveThicknessCm =>
      thicknessCm + layersSideACm + layersSideBCm;
}

class OpeningGeo {
  final String id;
  final String? hostWallId;
  final Vec2 position;
  final double widthMeters;
  final double heightMeters;
  final double sillHeightMeters;
  final double depthCm;
  final bool isDoor;
  final double rotation;
  final bool flipHorizontal;
  final bool flipVertical;
  final String statusName;

  const OpeningGeo({
    required this.id,
    this.hostWallId,
    required this.position,
    required this.widthMeters,
    this.heightMeters = 2.10,
    this.sillHeightMeters = 0.0,
    this.depthCm = 15.0,
    this.isDoor = false,
    this.rotation = 0.0,
    this.flipHorizontal = false,
    this.flipVertical = false,
    this.statusName = 'existing',
  });
}

class ElectricalGeo {
  final String id;
  final String? hostWallId;
  final double? tAlongWall;
  final int sideSign;
  final bool isLight;
  final Vec2 position;
  final double rotationDeg;
  final String subType;
  final double heightFromFloorMm;

  const ElectricalGeo({
    required this.id,
    this.hostWallId,
    this.tAlongWall,
    this.sideSign = 1,
    this.isLight = false,
    required this.position,
    this.rotationDeg = 0.0,
    this.subType = 'socket_single',
    this.heightFromFloorMm = 300.0,
  });
}

class FurnitureGeo {
  final String id;
  final Vec2 position;
  final double widthMeters;
  final double depthMeters;
  final double rotationDeg;
  final String name;
  final String category;
  final double heightMeters;

  const FurnitureGeo({
    required this.id,
    required this.position,
    required this.widthMeters,
    required this.depthMeters,
    this.rotationDeg = 0.0,
    this.name = '',
    this.category = '',
    this.heightMeters = 0.85,
  });
}

class ConstructiveGeo {
  final String id;
  final bool isCircle;
  final bool subtractsFloorArea;
  final bool isCeilingBeam;
  final bool isWallNiche;
  final Vec2 position;
  final double widthCm;
  final double depthCm;
  final double rotationDeg;
  final List<Vec2> footprintPolygon;
  final String statusName;

  const ConstructiveGeo({
    required this.id,
    this.isCircle = false,
    this.subtractsFloorArea = true,
    this.isCeilingBeam = false,
    this.isWallNiche = false,
    required this.position,
    required this.widthCm,
    required this.depthCm,
    this.rotationDeg = 0.0,
    this.footprintPolygon = const [],
    this.statusName = 'existing',
  });
}

class ZoneSeed {
  final String id;
  final String name;
  final Vec2 visualCenter;
  final List<Vec2> polygon;
  final List<Vec2>? netFloorPolygon;
  final List<List<Vec2>> holes;
  final List<String> boundaryWallIds;
  final bool isManuallyAdjusted;
  final bool isOpenContour;
  final int colorArgb;

  const ZoneSeed({
    required this.id,
    required this.name,
    required this.visualCenter,
    required this.polygon,
    this.netFloorPolygon,
    this.holes = const [],
    this.boundaryWallIds = const [],
    this.isManuallyAdjusted = false,
    this.isOpenContour = false,
    this.colorArgb = 0xFFD9B99B,
  });
}

class DetectedZone {
  final String id;
  final String? matchedSeedId;
  final String name;
  final List<String> boundaryWallIds;
  final List<Vec2> polygon;
  final List<Vec2> netFloorPolygon;
  final List<List<Vec2>> holes;
  final int colorArgb;
  final bool isManuallyAdjusted;
  final bool isOpenContour;

  const DetectedZone({
    required this.id,
    this.matchedSeedId,
    required this.name,
    required this.boundaryWallIds,
    required this.polygon,
    required this.netFloorPolygon,
    this.holes = const [],
    required this.colorArgb,
    this.isManuallyAdjusted = false,
    this.isOpenContour = false,
  });
}
