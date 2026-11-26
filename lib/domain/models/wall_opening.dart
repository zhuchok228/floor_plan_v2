import 'dart:math' as math;
import 'package:uuid/uuid.dart';
import '../../core/geometry/geo_dtos.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/topology_ops.dart';
import '../../core/geometry/vec2.dart';
import 'editor_enums.dart';
import 'wall.dart';

class WallOpening {
  static const Uuid _uuid = Uuid();

  final String id;
  String? hostWallId;
  double? tAlongWall;
  OpeningType type;
  String subtypeName;
  Vec2 position;
  double rotation;
  double widthMeters;
  double heightMeters;
  double sillHeightMeters;
  double depthCm;
  bool flipHorizontal;
  bool flipVertical;
  String? textureId;
  RenovationStatus status;

  WallOpening({
    String? id,
    this.hostWallId,
    this.tAlongWall,
    required this.type,
    required this.subtypeName,
    required this.position,
    this.rotation = 0.0,
    required this.widthMeters,
    double? heightMeters,
    double? sillHeightMeters,
    this.depthCm = 15.0,
    this.flipHorizontal = false,
    this.flipVertical = false,
    this.textureId,
    this.status = RenovationStatus.existing,
  })  : id = (id != null && id.isNotEmpty) ? id : _uuid.v4(),
        heightMeters =
            heightMeters ?? (type == OpeningType.window ? 1.40 : 2.10),
        sillHeightMeters =
            sillHeightMeters ?? (type == OpeningType.window ? 0.85 : 0.0);

  void reprojectFromWall(Wall host) {
    final isArc = host.bulgeFactor.abs() >= 1e-4;
    final len = isArc
        ? TopologyOps.arcLengthCm(host.start, host.end, host.bulgeFactor)
        : (host.end - host.start).length;
    if (len < 1e-4) return;
    final halfW = (widthMeters * 100.0) / 2.0;
    final minT = len > widthMeters * 100.0 ? (halfW / len).clamp(0.0, 0.45) : 0.5;
    final maxT = len > widthMeters * 100.0 ? (1.0 - minT) : 0.5;
    final rawT = tAlongWall ??
        (isArc
            ? TopologyOps.projectTOnArc(
                position,
                host.start,
                host.end,
                host.bulgeFactor,
              )
            : SegmentOps.projectTOnSegment(position, host.start, host.end));
    final t = rawT.clamp(minT, maxT);
    hostWallId = host.id;
    tAlongWall = t;
    if (isArc) {
      final info =
          TopologyOps.pointOnArcAtT(host.start, host.end, host.bulgeFactor, t);
      position = info.point;
      rotation = math.atan2(info.tangent.y, info.tangent.x);
    } else {
      final vec = host.end - host.start;
      position = host.start + vec * t;
      rotation = math.atan2(vec.y, vec.x);
    }
    depthCm = host.thicknessCm;
  }

  OpeningGeo toGeo() => OpeningGeo(
        id: id,
        hostWallId: hostWallId,
        position: position,
        widthMeters: widthMeters,
        heightMeters: heightMeters,
        sillHeightMeters: sillHeightMeters,
        depthCm: depthCm,
        isDoor: type == OpeningType.door,
        rotation: rotation,
        flipHorizontal: flipHorizontal,
        flipVertical: flipVertical,
        statusName: status.name,
      );

  WallOpening clone() => WallOpening(
        id: id,
        hostWallId: hostWallId,
        tAlongWall: tAlongWall,
        type: type,
        subtypeName: subtypeName,
        position: position,
        rotation: rotation,
        widthMeters: widthMeters,
        heightMeters: heightMeters,
        sillHeightMeters: sillHeightMeters,
        depthCm: depthCm,
        flipHorizontal: flipHorizontal,
        flipVertical: flipVertical,
        textureId: textureId,
        status: status,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'hostWallId': hostWallId,
        't': tAlongWall,
        'type': type.name,
        'sub': subtypeName,
        'px': position.x,
        'py': position.y,
        'rot': rotation,
        'w': widthMeters,
        'h': heightMeters,
        'sill': sillHeightMeters,
        'd': depthCm,
        'fh': flipHorizontal,
        'fv': flipVertical,
        'tex': textureId,
        'status': status.name,
      };

  factory WallOpening.fromJson(Map<String, dynamic> m) {
    final t = m['type'] == 'window' ? OpeningType.window : OpeningType.door;
    return WallOpening(
      id: m['id'] as String?,
      hostWallId: m['hostWallId'] as String?,
      tAlongWall: (m['t'] as num?)?.toDouble(),
      type: t,
      subtypeName: m['sub'] as String? ?? 'Проем',
      position: Vec2(
        (m['px'] as num).toDouble(),
        (m['py'] as num).toDouble(),
      ),
      rotation: (m['rot'] as num?)?.toDouble() ?? 0.0,
      widthMeters: (m['w'] as num?)?.toDouble() ?? 0.9,
      heightMeters: (m['h'] as num?)?.toDouble() ??
          (t == OpeningType.window ? 1.40 : 2.10),
      sillHeightMeters: (m['sill'] as num?)?.toDouble() ??
          (t == OpeningType.window ? 0.85 : 0.0),
      depthCm: (m['d'] as num?)?.toDouble() ?? 15.0,
      flipHorizontal: m['fh'] as bool? ?? false,
      flipVertical: m['fv'] as bool? ?? false,
      textureId: m['tex'] as String?,
      status: RenovationStatus.values.firstWhere(
        (s) => s.name == m['status'],
        orElse: () => RenovationStatus.existing,
      ),
    );
  }
}
