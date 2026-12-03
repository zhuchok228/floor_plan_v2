export '../../core/units/unit_formatter.dart' show UnitFormat;

enum EditorTool {
  overview,
  drawWall,
  drawRoomBox,
  drawHeatedFloorZone,
  drawDimension,
  addDoor,
  addWindow,
  splitWall,
  offsetWall,
  extendTrimWall,
  arcWall,
  addColumn,
  addShaft,
  addWallNiche,
  addCeilingBeam,
  calibrateUnderlay,
}

enum OpeningType { door, window }

enum WallViewMode3D {
  cutawaySims,
  fullWalls,
  lowWalls,
}

enum TileMaterialType {
  porcelainRectified,
  porcelainClassic,
  ceramicWall,
  ceramicFloor,
  mosaic,
}

enum TilePattern {
  straight,
  brickHalf,
  brickThird,
  diagonal,
  herringbone,
  chevron,
  checkerboard,
}

enum TileOriginAlignment {
  center,
  topLeft,
  topRight,
  bottomLeft,
  bottomRight,
  custom,
}

enum TileCutType {
  full,
  large,
  small,
  critical,
}

enum ElectricalType {
  socket,
  switchItem,
  light,
}

enum ActiveDockFlyout {
  none,
  construction,
  templates,
  textures,
  furniture,
  electrical,
  engineering,
  snapping,
  underlay,
  validation,
}

enum EngineeringSystem {
  plumbing,
  heatedFloor,
  hvac,
}

enum EngineeringKind {
  coldWaterRiser,
  hotWaterRiser,
  sewerRiser110,
  towelRail,
  manifold,
  pipeCold,
  pipeHot,
  pipeDrain50,
  thermostat,
  radiator,
  splitIndoor,
  splitOutdoor,
  acDrainLine,
}

enum TileSurfaceMode {
  floor,
  roomWalls,
}

enum RenovationStatus {
  existing,
  demolish,
  newBuild,
}

enum RenovationPhaseFilter {
  all,
  beforeExisting,
  demolition,
  montage,
  afterFinal,
}

bool isStatusVisibleInPhase(
  RenovationStatus status,
  RenovationPhaseFilter phase,
) {
  return switch (phase) {
    RenovationPhaseFilter.all => true,
    RenovationPhaseFilter.beforeExisting ||
    RenovationPhaseFilter.demolition =>
      status != RenovationStatus.newBuild,
    RenovationPhaseFilter.montage ||
    RenovationPhaseFilter.afterFinal =>
      status != RenovationStatus.demolish,
  };
}

enum BudgetTier {
  economy,
  optimal,
  premium,
}

enum CeilingFinishType {
  none,
  paint,
  stretch,
  drywall,
}
