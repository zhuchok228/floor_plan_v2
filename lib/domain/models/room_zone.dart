import 'package:uuid/uuid.dart';
import '../../core/geometry/geo_dtos.dart';
import '../../core/geometry/polygon_ops.dart';
import '../../core/geometry/vec2.dart';
import 'editor_enums.dart';
import 'tile_layout_config.dart';

class RoomZone {
  static const Uuid _uuid = Uuid();

  final String id;
  String name;
  List<String> boundaryWallIds;
  List<Vec2> polygon;
  List<Vec2> netFloorPolygon;
  List<List<Vec2>> holes;
  int colorArgb;
  String? textureId;
  bool isManuallyAdjusted;
  bool isOpenContour;
  TileLayoutConfig? tileConfig;
  TileLayoutConfig? wallTileConfig;
  CeilingFinishType ceilingType;
  double ceilingPricePerSqM;
  double curtainNicheLengthM;
  int ceilingSpotsCutouts;
  double skirtingHeightCm;
  double skirtingBarLengthM;

  RoomZone({
    String? id,
    required this.name,
    List<String>? boundaryWallIds,
    required this.polygon,
    List<Vec2>? netFloorPolygon,
    List<List<Vec2>>? holes,
    required this.colorArgb,
    this.textureId,
    this.isManuallyAdjusted = false,
    this.isOpenContour = false,
    this.tileConfig,
    this.wallTileConfig,
    this.ceilingType = CeilingFinishType.paint,
    this.ceilingPricePerSqM = 0.0,
    this.curtainNicheLengthM = 0.0,
    this.ceilingSpotsCutouts = 0,
    this.skirtingHeightCm = 8.0,
    this.skirtingBarLengthM = 2.4,
  })  : id = (id != null && id.isNotEmpty) ? id : _uuid.v4(),
        boundaryWallIds = boundaryWallIds ?? [],
        netFloorPolygon = netFloorPolygon ?? List<Vec2>.from(polygon),
        holes = holes ?? [];

  List<Vec2> get effectiveFloorPolygon =>
      netFloorPolygon.length >= 3 ? netFloorPolygon : polygon;

  double get grossAreaSqM => PolygonOps.areaSqM(polygon);

  double get areaSqM =>
      PolygonOps.areaSqMWithHoles(effectiveFloorPolygon, holes);

  double get perimeterM => PolygonOps.perimeterM(effectiveFloorPolygon);

  double get fullPerimeterIncludingHolesM =>
      PolygonOps.perimeterM(effectiveFloorPolygon) +
      holes.fold(0.0, (s, h) => s + PolygonOps.perimeterM(h));

  Vec2 get visualCenter => PolygonOps.visualCentroid(effectiveFloorPolygon);

  bool containsPoint(Vec2 point) => PolygonOps.pointInPolygon(
        point,
        effectiveFloorPolygon,
        holes: holes,
      );

  ZoneSeed toSeed() => ZoneSeed(
        id: id,
        name: name,
        visualCenter: visualCenter,
        polygon: List<Vec2>.from(polygon),
        netFloorPolygon: List<Vec2>.from(netFloorPolygon),
        holes: [for (final h in holes) List<Vec2>.from(h)],
        boundaryWallIds: List<String>.from(boundaryWallIds),
        isManuallyAdjusted: isManuallyAdjusted,
        isOpenContour: isOpenContour,
        colorArgb: colorArgb,
      );

  RoomZone clone() => RoomZone(
        id: id,
        name: name,
        boundaryWallIds: List<String>.from(boundaryWallIds),
        polygon: List<Vec2>.from(polygon),
        netFloorPolygon: List<Vec2>.from(netFloorPolygon),
        holes: [for (final h in holes) List<Vec2>.from(h)],
        colorArgb: colorArgb,
        textureId: textureId,
        isManuallyAdjusted: isManuallyAdjusted,
        isOpenContour: isOpenContour,
        tileConfig: tileConfig?.clone(),
        wallTileConfig: wallTileConfig?.clone(),
        ceilingType: ceilingType,
        ceilingPricePerSqM: ceilingPricePerSqM,
        curtainNicheLengthM: curtainNicheLengthM,
        ceilingSpotsCutouts: ceilingSpotsCutouts,
        skirtingHeightCm: skirtingHeightCm,
        skirtingBarLengthM: skirtingBarLengthM,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'boundaryWallIds': boundaryWallIds,
        'poly': polygon.map((p) => [p.x, p.y]).toList(),
        'netPoly': netFloorPolygon.map((p) => [p.x, p.y]).toList(),
        'holes': holes
            .map((h) => h.map((p) => [p.x, p.y]).toList())
            .toList(),
        'color': colorArgb,
        'tex': textureId,
        'man': isManuallyAdjusted,
        'open': isOpenContour,
        'tileConfig': tileConfig?.toJson(),
        'wTile': wallTileConfig?.toJson(),
        if (ceilingType != CeilingFinishType.paint)
          'ceilType': ceilingType.name,
        if (ceilingPricePerSqM > 0.0) 'ceilPrice': ceilingPricePerSqM,
        if (curtainNicheLengthM > 0.0) 'curtainM': curtainNicheLengthM,
        if (ceilingSpotsCutouts > 0) 'spots': ceilingSpotsCutouts,
        if (skirtingHeightCm != 8.0) 'skirtH': skirtingHeightCm,
        if (skirtingBarLengthM != 2.4) 'skirtBar': skirtingBarLengthM,
      };

  factory RoomZone.fromJson(Map<String, dynamic> m) {
    final poly = (m['poly'] as List)
        .map((pt) => Vec2((pt[0] as num).toDouble(), (pt[1] as num).toDouble()))
        .toList();
    final netPoly = m['netPoly'] is List
        ? (m['netPoly'] as List)
            .map((pt) =>
                Vec2((pt[0] as num).toDouble(), (pt[1] as num).toDouble()))
            .toList()
        : List<Vec2>.from(poly);
    final parsedHoles = m['holes'] is List
        ? (m['holes'] as List)
            .map(
              (ring) => (ring as List)
                  .map(
                    (pt) => Vec2(
                      (pt[0] as num).toDouble(),
                      (pt[1] as num).toDouble(),
                    ),
                  )
                  .toList(),
            )
            .toList()
        : <List<Vec2>>[];

    return RoomZone(
      id: m['id'] as String?,
      name: m['name'] as String,
      boundaryWallIds: (m['boundaryWallIds'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      polygon: poly,
      netFloorPolygon: netPoly,
      holes: parsedHoles,
      colorArgb: (m['color'] as num).toInt(),
      textureId: m['tex'] as String?,
      isManuallyAdjusted: m['man'] as bool? ?? false,
      isOpenContour: m['open'] as bool? ?? false,
      tileConfig: m['tileConfig'] != null
          ? TileLayoutConfig.fromJson(
              Map<String, dynamic>.from(m['tileConfig'] as Map),
            )
          : null,
      wallTileConfig: m['wTile'] != null
          ? TileLayoutConfig.fromJson(
              Map<String, dynamic>.from(m['wTile'] as Map),
            )
          : null,
      ceilingType: CeilingFinishType.values.firstWhere(
        (c) => c.name == m['ceilType'],
        orElse: () => CeilingFinishType.paint,
      ),
      ceilingPricePerSqM: (m['ceilPrice'] as num?)?.toDouble() ?? 0.0,
      curtainNicheLengthM: (m['curtainM'] as num?)?.toDouble() ?? 0.0,
      ceilingSpotsCutouts: (m['spots'] as num?)?.toInt() ?? 0,
      skirtingHeightCm: (m['skirtH'] as num?)?.toDouble() ?? 8.0,
      skirtingBarLengthM: (m['skirtBar'] as num?)?.toDouble() ?? 2.4,
    );
  }
}
