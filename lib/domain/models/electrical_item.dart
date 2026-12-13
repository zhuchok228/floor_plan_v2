import 'package:uuid/uuid.dart';
import '../../core/geometry/electrical_snap.dart';
import '../../core/geometry/geo_dtos.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/vec2.dart';
import 'editor_enums.dart';
import 'wall.dart';

class ElectricalConsumerPreset {
  final String id;
  final String name;
  final double powerWatts;
  final double cosPhi;
  final bool requiresDedicatedLine;
  final bool isWetZone;
  final bool isUninterruptible;

  const ElectricalConsumerPreset({
    required this.id,
    required this.name,
    required this.powerWatts,
    this.cosPhi = 0.95,
    this.requiresDedicatedLine = false,
    this.isWetZone = false,
    this.isUninterruptible = false,
  });
}

const List<ElectricalConsumerPreset> kElectricalConsumerPresets = [
  ElectricalConsumerPreset(id: 'kettle', name: 'Чайник электрический', powerWatts: 2200, cosPhi: 1.0),
  ElectricalConsumerPreset(id: 'fridge', name: 'Холодильник', powerWatts: 350, cosPhi: 0.85, isUninterruptible: true),
  ElectricalConsumerPreset(id: 'dishwasher', name: 'Посудомоечная машина', powerWatts: 2200, cosPhi: 0.95, requiresDedicatedLine: true, isWetZone: true),
  ElectricalConsumerPreset(id: 'washer', name: 'Стиральная машина', powerWatts: 2200, cosPhi: 0.90, requiresDedicatedLine: true, isWetZone: true),
  ElectricalConsumerPreset(id: 'dryer', name: 'Сушильная машина', powerWatts: 2500, cosPhi: 0.95, requiresDedicatedLine: true, isWetZone: true),
  ElectricalConsumerPreset(id: 'hob', name: 'Варочная панель', powerWatts: 7200, cosPhi: 1.0, requiresDedicatedLine: true),
  ElectricalConsumerPreset(id: 'oven', name: 'Духовой шкаф', powerWatts: 3500, cosPhi: 1.0, requiresDedicatedLine: true),
  ElectricalConsumerPreset(id: 'microwave', name: 'Микроволновая печь', powerWatts: 1500, cosPhi: 0.95),
  ElectricalConsumerPreset(id: 'coffee', name: 'Кофемашина', powerWatts: 1500, cosPhi: 0.95),
  ElectricalConsumerPreset(id: 'hood', name: 'Вытяжка кухонная', powerWatts: 250, cosPhi: 0.85),
  ElectricalConsumerPreset(id: 'disposer', name: 'Измельчитель отходов', powerWatts: 550, cosPhi: 0.85, isWetZone: true),
  ElectricalConsumerPreset(id: 'boiler', name: 'Водонагреватель (бойлер)', powerWatts: 2000, cosPhi: 1.0, requiresDedicatedLine: true, isWetZone: true),
  ElectricalConsumerPreset(id: 'flow_heater', name: 'Проточный водонагреватель', powerWatts: 5500, cosPhi: 1.0, requiresDedicatedLine: true, isWetZone: true),
  ElectricalConsumerPreset(id: 'ac', name: 'Кондиционер / сплит', powerWatts: 1500, cosPhi: 0.85, requiresDedicatedLine: true),
  ElectricalConsumerPreset(id: 'tv', name: 'Телевизор', powerWatts: 150, cosPhi: 0.90),
  ElectricalConsumerPreset(id: 'pc', name: 'Компьютер / монитор', powerWatts: 600, cosPhi: 0.90),
  ElectricalConsumerPreset(id: 'router', name: 'Роутер / Wi-Fi / слаботочка', powerWatts: 30, cosPhi: 0.90, isUninterruptible: true),
  ElectricalConsumerPreset(id: 'leak_guard', name: 'Защита от протечек / сигнализация', powerWatts: 50, cosPhi: 0.90, isUninterruptible: true),
  ElectricalConsumerPreset(id: 'iron', name: 'Утюг / отпариватель', powerWatts: 2400, cosPhi: 1.0),
  ElectricalConsumerPreset(id: 'hairdryer', name: 'Фен', powerWatts: 2000, cosPhi: 0.95, isWetZone: true),
  ElectricalConsumerPreset(id: 'vacuum', name: 'Пылесос / робот-пылесос', powerWatts: 1800, cosPhi: 0.85),
  ElectricalConsumerPreset(id: 'towel_rail', name: 'Полотенцесушитель электро', powerWatts: 150, cosPhi: 1.0, isWetZone: true),
  ElectricalConsumerPreset(id: 'warm_floor', name: 'Тёплый пол (электро / привод)', powerWatts: 1200, cosPhi: 1.0, isWetZone: true),
  ElectricalConsumerPreset(id: 'chargers', name: 'Зарядки / мелкая техника', powerWatts: 150, cosPhi: 0.90),
];

class ElectricalConsumer {
  static const Uuid _uuid = Uuid();

  final String id;
  String name;
  double powerWatts;
  double cosPhi;
  bool requiresDedicatedLine;
  bool isWetZone;
  bool isUninterruptible;

  ElectricalConsumer({
    String? id,
    required this.name,
    required this.powerWatts,
    this.cosPhi = 0.95,
    this.requiresDedicatedLine = false,
    this.isWetZone = false,
    this.isUninterruptible = false,
  }) : id = (id != null && id.isNotEmpty) ? id : _uuid.v4();

  ElectricalConsumer clone() => ElectricalConsumer(
        id: id,
        name: name,
        powerWatts: powerWatts,
        cosPhi: cosPhi,
        requiresDedicatedLine: requiresDedicatedLine,
        isWetZone: isWetZone,
        isUninterruptible: isUninterruptible,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'watts': powerWatts,
        'cosPhi': cosPhi,
        if (requiresDedicatedLine) 'dedicated': true,
        if (isWetZone) 'wet': true,
        if (isUninterruptible) 'unint': true,
      };

  factory ElectricalConsumer.fromJson(Map<String, dynamic> m) =>
      ElectricalConsumer(
        id: m['id'] as String?,
        name: m['name'] as String? ?? 'Прибор',
        powerWatts: (m['watts'] as num?)?.toDouble() ?? 0.0,
        cosPhi: (m['cosPhi'] as num?)?.toDouble() ?? 0.95,
        requiresDedicatedLine: m['dedicated'] as bool? ?? false,
        isWetZone: m['wet'] as bool? ?? false,
        isUninterruptible: m['unint'] as bool? ?? false,
      );
}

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
  List<ElectricalConsumer> consumers;

  double get totalPowerWatts =>
      consumers.fold(0.0, (sum, c) => sum + c.powerWatts);

  bool get hasUninterruptibleConsumer =>
      consumers.any((c) => c.isUninterruptible);

  bool get hasWetConsumer => consumers.any((c) => c.isWetZone);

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
    List<ElectricalConsumer>? consumers,
  })  : id = (id != null && id.isNotEmpty) ? id : _uuid.v4(),
        linkedSwitchIds = linkedSwitchIds ?? [],
        consumers = consumers ?? [];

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
        consumers: consumers.map((c) => c.clone()).toList(),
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
        if (consumers.isNotEmpty)
          'consumers': consumers.map((c) => c.toJson()).toList(),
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
        consumers: ((json['consumers'] as List?) ?? const [])
            .map(
              (e) => ElectricalConsumer.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList(),
      );
}
