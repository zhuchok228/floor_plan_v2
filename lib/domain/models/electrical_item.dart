import 'package:uuid/uuid.dart';
import '../../core/geometry/electrical_snap.dart';
import '../../core/geometry/geo_dtos.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/vec2.dart';
import 'editor_enums.dart';
import 'wall.dart';

class ElectricalItem {
  static const Uuid _uuid = Uuid();

  final String id;
  String? hostWallId;
  double? tAlongWall;
  int sideSign;
  String? circuitGroupId;
  List<String> linkedSwitchIds;
  String name;
  ElectricalType type;
  String subType;
  Vec2 position;
  double heightFromFloorMm;
  double rotationDeg;
  String groupLabel;
  bool showLabel;

  ElectricalItem({
    String? id,
    this.hostWallId,
    this.tAlongWall,
    this.sideSign = 1,
    this.circuitGroupId,
    List<String>? linkedSwitchIds,
    required this.name,
    required this.type,
    required this.subType,
    required this.position,
    this.heightFromFloorMm = 300.0,
    this.rotationDeg = 0.0,
    this.groupLabel = '',
    this.showLabel = true,
  })  : id = (id != null && id.isNotEmpty) ? id : _uuid.v4(),
        linkedSwitchIds = linkedSwitchIds ?? [];

  void reprojectFromWall(
    Wall host, {
    double faceOffsetCm = ElectricalSnap.defaultFaceOffsetCm,
  }) {
    if (type == ElectricalType.light) return;
    final t = tAlongWall ??
        SegmentOps.projectTOnSegment(position, host.start, host.end);
    final res = ElectricalSnap.reprojectElectricalOnWall(
      host: host.toGeo(),
      tAlongWall: t,
      sideSign: sideSign,
      faceOffsetCm: faceOffsetCm,
    );
    hostWallId = host.id;
    tAlongWall = res.tAlongWall;
    sideSign = sideSign >= 0 ? 1 : -1;
    position = res.position;
    rotationDeg = res.rotationDeg;
  }

  ElectricalGeo toGeo() => ElectricalGeo(
        id: id,
        hostWallId: hostWallId,
        tAlongWall: tAlongWall,
        sideSign: sideSign,
        isLight: type == ElectricalType.light,
        position: position,
        rotationDeg: rotationDeg,
        subType: subType,
        heightFromFloorMm: heightFromFloorMm,
      );

  ElectricalItem clone() => ElectricalItem(
        id: id,
        hostWallId: hostWallId,
        tAlongWall: tAlongWall,
        sideSign: sideSign,
        circuitGroupId: circuitGroupId,
        linkedSwitchIds: List<String>.from(linkedSwitchIds),
        name: name,
        type: type,
        subType: subType,
        position: position,
        heightFromFloorMm: heightFromFloorMm,
        rotationDeg: rotationDeg,
        groupLabel: groupLabel,
        showLabel: showLabel,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'hostWallId': hostWallId,
        't': tAlongWall,
        'side': sideSign,
        'circuitGroupId': circuitGroupId,
        'linkedSwitchIds': linkedSwitchIds,
        'name': name,
        'type': type.name,
        'subType': subType,
        'px': position.x,
        'py': position.y,
        'hMm': heightFromFloorMm,
        'rot': rotationDeg,
        'group': groupLabel,
        'showLbl': showLabel,
      };

  factory ElectricalItem.fromJson(Map<String, dynamic> json) => ElectricalItem(
        id: json['id'] as String?,
        hostWallId: json['hostWallId'] as String?,
        tAlongWall: (json['t'] as num?)?.toDouble(),
        sideSign: (json['side'] as num?)?.toInt() ?? 1,
        circuitGroupId: json['circuitGroupId'] as String?,
        linkedSwitchIds: (json['linkedSwitchIds'] as List?)
            ?.map((e) => e.toString())
            .toList(),
        name: json['name'] as String? ?? 'Элемент электрики',
        type: ElectricalType.values.firstWhere(
          (t) => t.name == json['type'],
          orElse: () => ElectricalType.socket,
        ),
        subType: json['subType'] as String? ?? 'socket_single',
        position: Vec2(
          (json['px'] as num?)?.toDouble() ?? 0.0,
          (json['py'] as num?)?.toDouble() ?? 0.0,
        ),
        heightFromFloorMm: (json['hMm'] as num?)?.toDouble() ?? 300.0,
        rotationDeg: (json['rot'] as num?)?.toDouble() ?? 0.0,
        groupLabel: json['group'] as String? ?? '',
        showLabel: json['showLbl'] as bool? ?? true,
      );
}
