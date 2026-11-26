import '../../core/geometry/vec2.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/tile_layout_config.dart';

export '../../domain/models/tile_layout_config.dart'
    show TileObstacle, WallObstacleKind, wallObstacleKindDisplayNameRu;

String tilePatternDisplayNameRu(TilePattern pattern) {
  switch (pattern) {
    case TilePattern.straight:
      return 'Прямая (шов в шов)';
    case TilePattern.brickHalf:
      return 'Вразбежку 1/2';
    case TilePattern.brickThird:
      return 'Вразбежку 1/3';
    case TilePattern.diagonal:
      return 'Диагональная 45°';
    case TilePattern.herringbone:
      return '«Ёлочка» (паркет 90°)';
    case TilePattern.chevron:
      return '«Шеврон» (франц. 45°)';
    case TilePattern.checkerboard:
      return 'Шахматная / модульная';
  }
}

class PlacedTilePiece {
  final int id;
  final int col;
  final int row;
  final int subIndex;
  final List<Vec2> polygon;
  final List<List<Vec2>> subPolygons;
  final List<Vec2> unclippedQuad;
  final Rect2 bounds;
  final TileCutType cutType;
  final double areaSqM;
  final double fillRatio;
  final double clippedWidthCm;
  final double clippedHeightCm;
  final double minStripThicknessCm;
  final double rotationDeg;

  const PlacedTilePiece({
    required this.id,
    required this.col,
    required this.row,
    this.subIndex = 0,
    required this.polygon,
    this.subPolygons = const [],
    required this.unclippedQuad,
    required this.bounds,
    required this.cutType,
    required this.areaSqM,
    required this.fillRatio,
    required this.clippedWidthCm,
    required this.clippedHeightCm,
    required this.minStripThicknessCm,
    this.rotationDeg = 0.0,
  });

  List<List<Vec2>> get renderPolygons =>
      subPolygons.isNotEmpty ? subPolygons : [polygon];
}

class WallSegmentElevation {
  final int index;
  final String? wallId;
  final String label;
  final double lengthMeters;
  final double startXCm;
  final double endXCm;
  final bool hasOuterCornerAtEnd;

  const WallSegmentElevation({
    required this.index,
    this.wallId,
    required this.label,
    required this.lengthMeters,
    required this.startXCm,
    required this.endXCm,
    this.hasOuterCornerAtEnd = false,
  });
}

class WallOpeningElevation {
  final String id;
  final Rect2 rect;
  final String label;
  final OpeningType type;

  const WallOpeningElevation({
    this.id = '',
    required this.rect,
    required this.label,
    required this.type,
  });
}

class WallElevationGeometry {
  final List<Vec2> boundaryPolygon;
  final List<List<Vec2>> holes;
  final List<WallSegmentElevation> segments;
  final List<WallOpeningElevation> openings;
  final List<TileObstacle> obstacles;
  final double totalLengthCm;
  final double wallHeightCm;
  final int outerCornersCount;
  final double outerCornersHeightM;

  const WallElevationGeometry({
    required this.boundaryPolygon,
    required this.holes,
    required this.segments,
    required this.openings,
    this.obstacles = const [],
    required this.totalLengthCm,
    required this.wallHeightCm,
    this.outerCornersCount = 0,
    this.outerCornersHeightM = 0.0,
  });
}

class TileCalculationReport {
  final double roomAreaSqM;
  final double netSurfaceAreaSqM;
  final double holesAreaSqM;
  final double coveredAreaSqM;
  final double singleTileAreaSqM;
  final int totalCalculatedTiles;
  final int totalVisiblePieces;
  final bool isViewportCulled;
  final int fullTiles;
  final int largeCuts;
  final int smallCuts;
  final int criticalCuts;
  final int totalPurchasedTiles;
  final int totalBoxes;
  final double grossAreaSqM;
  final double wastePercent;
  final double adhesiveKg;
  final double glueThicknessMm;
  final double groutKg;
  final double totalCostRub;
  final int svpClipsCount;
  final int svpClipsPacks;
  final int svpWedgesCount;
  final int crossSpacersCount;
  final int crossSpacersPacks;
  final int outerCornersCount;
  final double mitre45LinearMeters;
  final double lProfileLinearMeters;
  final int lProfileBarsCount;
  final double skirtingLinearMeters;
  final int skirtingPiecesCount;
  final int skirtingExtraTilesNeeded;
  final List<PlacedTilePiece> pieces;

  const TileCalculationReport({
    required this.roomAreaSqM,
    required this.netSurfaceAreaSqM,
    required this.holesAreaSqM,
    required this.coveredAreaSqM,
    required this.singleTileAreaSqM,
    required this.totalCalculatedTiles,
    required this.totalVisiblePieces,
    this.isViewportCulled = false,
    required this.fullTiles,
    required this.largeCuts,
    required this.smallCuts,
    required this.criticalCuts,
    required this.totalPurchasedTiles,
    required this.totalBoxes,
    required this.grossAreaSqM,
    required this.wastePercent,
    required this.adhesiveKg,
    required this.glueThicknessMm,
    required this.groutKg,
    required this.totalCostRub,
    this.svpClipsCount = 0,
    this.svpClipsPacks = 0,
    this.svpWedgesCount = 0,
    this.crossSpacersCount = 0,
    this.crossSpacersPacks = 0,
    this.outerCornersCount = 0,
    this.mitre45LinearMeters = 0.0,
    this.lProfileLinearMeters = 0.0,
    this.lProfileBarsCount = 0,
    this.skirtingLinearMeters = 0.0,
    this.skirtingPiecesCount = 0,
    this.skirtingExtraTilesNeeded = 0,
    required this.pieces,
  });
}

class AntiSliverOptimizationResult {
  final double bestOffsetXCm;
  final double bestOffsetYCm;
  final int beforeCriticalCuts;
  final int afterCriticalCuts;
  final int afterSmallCuts;
  final TileCalculationReport report;

  const AntiSliverOptimizationResult({
    required this.bestOffsetXCm,
    required this.bestOffsetYCm,
    required this.beforeCriticalCuts,
    required this.afterCriticalCuts,
    required this.afterSmallCuts,
    required this.report,
  });
}
