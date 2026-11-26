import 'package:uuid/uuid.dart';
import 'editor_enums.dart';

enum WallObstacleKind {
  wardrobe,
  bathtubScreen,
  showerNiche,
  wcInstallation,
  custom,
}

String wallObstacleKindDisplayNameRu(WallObstacleKind kind) {
  switch (kind) {
    case WallObstacleKind.wardrobe:
      return 'Встроенный шкаф';
    case WallObstacleKind.bathtubScreen:
      return 'Экран ванны';
    case WallObstacleKind.showerNiche:
      return 'Душевая ниша';
    case WallObstacleKind.wcInstallation:
      return 'Инсталляция WC';
    case WallObstacleKind.custom:
      return 'Выступ / Зона';
  }
}

class TileObstacle {
  static const Uuid _uuid = Uuid();

  final String id;
  final String label;
  final WallObstacleKind kind;
  final double xCm;
  final double bottomCm;
  final double widthCm;
  final double heightCm;
  final bool hasTiledOuterCorners;

  TileObstacle({
    String? id,
    required this.label,
    this.kind = WallObstacleKind.custom,
    required this.xCm,
    this.bottomCm = 0.0,
    required this.widthCm,
    required this.heightCm,
    bool? hasTiledOuterCorners,
  })  : id = (id != null && id.isNotEmpty) ? id : _uuid.v4(),
        hasTiledOuterCorners = hasTiledOuterCorners ??
            (kind == WallObstacleKind.wcInstallation ||
                kind == WallObstacleKind.showerNiche);

  TileObstacle clone() => TileObstacle(
        id: id,
        label: label,
        kind: kind,
        xCm: xCm,
        bottomCm: bottomCm,
        widthCm: widthCm,
        heightCm: heightCm,
        hasTiledOuterCorners: hasTiledOuterCorners,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'kind': kind.name,
        'xCm': xCm,
        'bottomCm': bottomCm,
        'widthCm': widthCm,
        'heightCm': heightCm,
        'outerCorners': hasTiledOuterCorners,
      };

  factory TileObstacle.fromJson(Map<String, dynamic> m) {
    final kind = WallObstacleKind.values.firstWhere(
      (k) => k.name == m['kind'],
      orElse: () => WallObstacleKind.custom,
    );
    return TileObstacle(
      id: m['id'] as String?,
      label: m['label'] as String? ?? wallObstacleKindDisplayNameRu(kind),
      kind: kind,
      xCm: (m['xCm'] as num?)?.toDouble() ?? 0.0,
      bottomCm: (m['bottomCm'] as num?)?.toDouble() ?? 0.0,
      widthCm: (m['widthCm'] as num?)?.toDouble() ?? 60.0,
      heightCm: (m['heightCm'] as num?)?.toDouble() ?? 100.0,
      hasTiledOuterCorners: m['outerCorners'] as bool?,
    );
  }
}

class TileLayoutConfig {
  double tileWidthMm;
  double tileHeightMm;
  double jointWidthMm;
  int jointColorArgb;
  TileMaterialType tileMaterial;
  TilePattern pattern;
  TileOriginAlignment originAlignment;
  double offsetXCm;
  double offsetYCm;
  double rotationDeg;
  bool showCutColors;
  bool showTileNumbers;
  bool showBasePointMarker;
  bool showStudioGrid;
  double glueThicknessMm;
  double pricePerSqM;
  int tilesPerBox;
  double reservePercent;
  String? tileTextureId;
  List<TileObstacle> obstacles;
  bool preferMitre45;
  double skirtingHeightCm;
  int extraOuterCornersCount;

  TileLayoutConfig({
    this.tileWidthMm = 600.0,
    this.tileHeightMm = 600.0,
    this.jointWidthMm = 2.0,
    this.jointColorArgb = 0xFF94A3B8,
    this.tileMaterial = TileMaterialType.porcelainRectified,
    this.pattern = TilePattern.straight,
    this.originAlignment = TileOriginAlignment.center,
    this.offsetXCm = 0.0,
    this.offsetYCm = 0.0,
    this.rotationDeg = 0.0,
    this.showCutColors = true,
    this.showTileNumbers = false,
    this.showBasePointMarker = true,
    this.showStudioGrid = false,
    this.glueThicknessMm = 4.0,
    this.pricePerSqM = 2200.0,
    this.tilesPerBox = 4,
    this.reservePercent = 10.0,
    this.tileTextureId,
    List<TileObstacle>? obstacles,
    this.preferMitre45 = true,
    this.skirtingHeightCm = 8.0,
    this.extraOuterCornersCount = 0,
  }) : obstacles = obstacles != null
            ? obstacles.map((o) => o.clone()).toList()
            : [];

  TileLayoutConfig clone() {
    return TileLayoutConfig(
      tileWidthMm: tileWidthMm,
      tileHeightMm: tileHeightMm,
      jointWidthMm: jointWidthMm,
      jointColorArgb: jointColorArgb,
      tileMaterial: tileMaterial,
      pattern: pattern,
      originAlignment: originAlignment,
      offsetXCm: offsetXCm,
      offsetYCm: offsetYCm,
      rotationDeg: rotationDeg,
      showCutColors: showCutColors,
      showTileNumbers: showTileNumbers,
      showBasePointMarker: showBasePointMarker,
      showStudioGrid: showStudioGrid,
      glueThicknessMm: glueThicknessMm,
      pricePerSqM: pricePerSqM,
      tilesPerBox: tilesPerBox,
      reservePercent: reservePercent,
      tileTextureId: tileTextureId,
      obstacles: obstacles,
      preferMitre45: preferMitre45,
      skirtingHeightCm: skirtingHeightCm,
      extraOuterCornersCount: extraOuterCornersCount,
    );
  }

  Map<String, dynamic> toJson() => {
        'wMm': tileWidthMm,
        'hMm': tileHeightMm,
        'jMm': jointWidthMm,
        'jCol': jointColorArgb,
        'mat': tileMaterial.name,
        'pat': pattern.name,
        'align': originAlignment.name,
        'ox': offsetXCm,
        'oy': offsetYCm,
        'rot': rotationDeg,
        'cuts': showCutColors,
        'num': showTileNumbers,
        'basePt': showBasePointMarker,
        'sGrid': showStudioGrid,
        'glueMm': glueThicknessMm,
        'price': pricePerSqM,
        'box': tilesPerBox,
        'res': reservePercent,
        'tex': tileTextureId,
        if (obstacles.isNotEmpty)
          'obstacles': obstacles.map((o) => o.toJson()).toList(),
        'mitre45': preferMitre45,
        'skirtCm': skirtingHeightCm,
        'extraCorners': extraOuterCornersCount,
      };

  factory TileLayoutConfig.fromJson(Map<String, dynamic> m) => TileLayoutConfig(
        tileWidthMm: (m['wMm'] as num?)?.toDouble() ?? 600.0,
        tileHeightMm: (m['hMm'] as num?)?.toDouble() ?? 600.0,
        jointWidthMm: (m['jMm'] as num?)?.toDouble() ?? 2.0,
        jointColorArgb: (m['jCol'] as num?)?.toInt() ?? 0xFF94A3B8,
        tileMaterial: TileMaterialType.values.firstWhere(
          (mt) => mt.name == m['mat'],
          orElse: () => TileMaterialType.porcelainRectified,
        ),
        pattern: TilePattern.values.firstWhere(
          (p) => p.name == m['pat'],
          orElse: () => TilePattern.straight,
        ),
        originAlignment: TileOriginAlignment.values.firstWhere(
          (a) => a.name == m['align'],
          orElse: () => TileOriginAlignment.center,
        ),
        offsetXCm: (m['ox'] as num?)?.toDouble() ?? 0.0,
        offsetYCm: (m['oy'] as num?)?.toDouble() ?? 0.0,
        rotationDeg: (m['rot'] as num?)?.toDouble() ?? 0.0,
        showCutColors: m['cuts'] as bool? ?? true,
        showTileNumbers: m['num'] as bool? ?? false,
        showBasePointMarker: m['basePt'] as bool? ?? true,
        showStudioGrid: m['sGrid'] as bool? ?? false,
        glueThicknessMm: (m['glueMm'] as num?)?.toDouble() ?? 4.0,
        pricePerSqM: (m['price'] as num?)?.toDouble() ?? 2200.0,
        tilesPerBox: (m['box'] as num?)?.toInt() ?? 4,
        reservePercent: (m['res'] as num?)?.toDouble() ?? 10.0,
        tileTextureId: m['tex'] as String?,
        obstacles: m['obstacles'] is List
            ? (m['obstacles'] as List)
                .whereType<Map>()
                .map((e) => TileObstacle.fromJson(Map<String, dynamic>.from(e)))
                .toList()
            : const [],
        preferMitre45: m['mitre45'] as bool? ?? true,
        skirtingHeightCm: (m['skirtCm'] as num?)?.toDouble() ?? 8.0,
        extraOuterCornersCount: (m['extraCorners'] as num?)?.toInt() ?? 0,
      );
}
