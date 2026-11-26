import 'dart:math' as math;
import 'package:uuid/uuid.dart';
import '../../core/geometry/geo_dtos.dart';
import '../../core/geometry/vec2.dart';
import 'editor_enums.dart';

enum ConstructiveKind {
  columnRect,
  columnCircle,
  shaft,
  wallNiche,
  ceilingBeam,
}

class ConstructiveElement {
  static const Uuid _uuid = Uuid();

  final String id;
  ConstructiveKind kind;
  String name;
  Vec2 position;
  double widthCm;
  double depthCm;
  double heightCm;
  double elevationCm;
  double rotationDeg;
  String? hostWallId;
  double? tAlongWall;
  RenovationStatus status;
  bool subtractsFloorArea;

  ConstructiveElement({
    String? id,
    required this.kind,
    String? name,
    required this.position,
    double? widthCm,
    double? depthCm,
    double? heightCm,
    double? elevationCm,
    this.rotationDeg = 0.0,
    this.hostWallId,
    this.tAlongWall,
    this.status = RenovationStatus.existing,
    bool? subtractsFloorArea,
  })  : id = (id != null && id.isNotEmpty) ? id : _uuid.v4(),
        name = name ?? defaultNameRu(kind),
        widthCm = widthCm ?? defaultWidthCm(kind),
        depthCm = depthCm ?? defaultDepthCm(kind),
        heightCm = heightCm ?? defaultHeightCm(kind),
        elevationCm = elevationCm ?? defaultElevationCm(kind),
        subtractsFloorArea = subtractsFloorArea ??
            (kind == ConstructiveKind.columnRect ||
                kind == ConstructiveKind.columnCircle ||
                kind == ConstructiveKind.shaft);

  static String defaultNameRu(ConstructiveKind kind) => switch (kind) {
        ConstructiveKind.columnRect => 'Колонна / Пилон',
        ConstructiveKind.columnCircle => 'Колонна круглая',
        ConstructiveKind.shaft => 'Вентшахта / Короб',
        ConstructiveKind.wallNiche => 'Ниша в стене',
        ConstructiveKind.ceilingBeam => 'Ригель / Балка',
      };

  static double defaultWidthCm(ConstructiveKind kind) => switch (kind) {
        ConstructiveKind.columnRect => 40.0,
        ConstructiveKind.columnCircle => 40.0,
        ConstructiveKind.shaft => 80.0,
        ConstructiveKind.wallNiche => 70.0,
        ConstructiveKind.ceilingBeam => 240.0,
      };

  static double defaultDepthCm(ConstructiveKind kind) => switch (kind) {
        ConstructiveKind.columnRect => 40.0,
        ConstructiveKind.columnCircle => 40.0,
        ConstructiveKind.shaft => 50.0,
        ConstructiveKind.wallNiche => 15.0,
        ConstructiveKind.ceilingBeam => 30.0,
      };

  static double defaultHeightCm(ConstructiveKind kind) => switch (kind) {
        ConstructiveKind.columnRect ||
        ConstructiveKind.columnCircle ||
        ConstructiveKind.shaft =>
          0.0, // full ceiling height
        ConstructiveKind.wallNiche => 110.0,
        ConstructiveKind.ceilingBeam => 35.0,
      };

  static double defaultElevationCm(ConstructiveKind kind) => switch (kind) {
        ConstructiveKind.columnRect ||
        ConstructiveKind.columnCircle ||
        ConstructiveKind.shaft =>
          0.0,
        ConstructiveKind.wallNiche => 90.0,
        ConstructiveKind.ceilingBeam => 235.0,
      };

  List<Vec2> toFootprintPolygon({int circleSegments = 16}) {
    if (kind == ConstructiveKind.columnCircle) {
      final r = math.max(5.0, widthCm / 2.0);
      return [
        for (int i = 0; i < circleSegments; i++)
          position +
              Vec2(
                r * math.cos(2.0 * math.pi * i / circleSegments),
                r * math.sin(2.0 * math.pi * i / circleSegments),
              ),
      ];
    }
    final hw = math.max(2.5, widthCm / 2.0);
    final hd = math.max(2.5, depthCm / 2.0);
    final rad = rotationDeg * math.pi / 180.0;
    final c = math.cos(rad);
    final s = math.sin(rad);
    Vec2 corner(double lx, double ly) => Vec2(
          position.x + lx * c - ly * s,
          position.y + lx * s + ly * c,
        );
    return [
      corner(-hw, -hd),
      corner(hw, -hd),
      corner(hw, hd),
      corner(-hw, hd),
    ];
  }

  ConstructiveGeo toGeo() => ConstructiveGeo(
        id: id,
        isCircle: kind == ConstructiveKind.columnCircle,
        subtractsFloorArea: subtractsFloorArea,
        isCeilingBeam: kind == ConstructiveKind.ceilingBeam,
        isWallNiche: kind == ConstructiveKind.wallNiche,
        position: position,
        widthCm: widthCm,
        depthCm: depthCm,
        rotationDeg: rotationDeg,
        footprintPolygon: toFootprintPolygon(),
        statusName: status.name,
      );

  ConstructiveElement clone() => ConstructiveElement(
        id: id,
        kind: kind,
        name: name,
        position: position,
        widthCm: widthCm,
        depthCm: depthCm,
        heightCm: heightCm,
        elevationCm: elevationCm,
        rotationDeg: rotationDeg,
        hostWallId: hostWallId,
        tAlongWall: tAlongWall,
        status: status,
        subtractsFloorArea: subtractsFloorArea,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'name': name,
        'px': position.x,
        'py': position.y,
        'wCm': widthCm,
        'dCm': depthCm,
        'hCm': heightCm,
        'elevCm': elevationCm,
        'rot': rotationDeg,
        if (hostWallId != null) 'hostWallId': hostWallId,
        if (tAlongWall != null) 't': tAlongWall,
        'status': status.name,
        'subArea': subtractsFloorArea,
      };

  factory ConstructiveElement.fromJson(Map<String, dynamic> m) {
    final kind = ConstructiveKind.values.firstWhere(
      (k) => k.name == m['kind'],
      orElse: () => ConstructiveKind.columnRect,
    );
    return ConstructiveElement(
      id: m['id'] as String?,
      kind: kind,
      name: m['name'] as String?,
      position: Vec2(
        (m['px'] as num).toDouble(),
        (m['py'] as num).toDouble(),
      ),
      widthCm: (m['wCm'] as num?)?.toDouble(),
      depthCm: (m['dCm'] as num?)?.toDouble(),
      heightCm: (m['hCm'] as num?)?.toDouble(),
      elevationCm: (m['elevCm'] as num?)?.toDouble(),
      rotationDeg: (m['rot'] as num?)?.toDouble() ?? 0.0,
      hostWallId: m['hostWallId'] as String?,
      tAlongWall: (m['t'] as num?)?.toDouble(),
      status: RenovationStatus.values.firstWhere(
        (s) => s.name == m['status'],
        orElse: () => RenovationStatus.existing,
      ),
      subtractsFloorArea: m['subArea'] as bool?,
    );
  }
}
