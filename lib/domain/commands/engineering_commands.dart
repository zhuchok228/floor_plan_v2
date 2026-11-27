import '../../core/geometry/vec2.dart';
import '../models/engineering_item.dart';
import '../models/project_document.dart';
import 'cad_command.dart';

class AddEngineeringItemCommand extends CadCommand {
  final EngineeringItem item;

  AddEngineeringItemCommand(this.item);

  @override
  String get description => 'Добавить инженерный элемент';

  @override
  void execute(ProjectDocument doc) {
    if (!doc.engineeringItems.any((e) => e.id == item.id)) {
      doc.engineeringItems.add(item);
    }
  }

  @override
  void undo(ProjectDocument doc) {
    doc.engineeringItems.removeWhere((e) => e.id == item.id);
  }
}

class UpdateEngineeringItemCommand extends CadCommand {
  final String itemId;
  final String? name;
  final Vec2? position;
  final Vec2? endPosition;
  final double? slopeCmPerM;
  final double? diameterMm;
  final double? powerWatts;
  final int? manifoldOutlets;
  final double? rotationDeg;
  @override
  final String? mergeKey;

  EngineeringItem? _before;

  UpdateEngineeringItemCommand({
    required this.itemId,
    this.name,
    this.position,
    this.endPosition,
    this.slopeCmPerM,
    this.diameterMm,
    this.powerWatts,
    this.manifoldOutlets,
    this.rotationDeg,
    this.mergeKey,
  });

  @override
  String get description => 'Изменить инженерный элемент';

  @override
  void execute(ProjectDocument doc) {
    final item = doc.engineeringItems.where((e) => e.id == itemId).firstOrNull;
    if (item == null) return;
    _before ??= item.clone();
    if (name != null) item.name = name!;
    if (position != null) item.position = position!;
    if (endPosition != null) item.endPosition = endPosition;
    if (slopeCmPerM != null) item.slopeCmPerM = slopeCmPerM!;
    if (diameterMm != null) item.diameterMm = diameterMm!;
    if (powerWatts != null) item.powerWatts = powerWatts!;
    if (manifoldOutlets != null) item.manifoldOutlets = manifoldOutlets!;
    if (rotationDeg != null) item.rotationDeg = rotationDeg!;
  }

  @override
  void undo(ProjectDocument doc) {
    if (_before == null) return;
    final idx = doc.engineeringItems.indexWhere((e) => e.id == itemId);
    if (idx != -1) {
      doc.engineeringItems[idx] = _before!.clone();
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! UpdateEngineeringItemCommand ||
        next.itemId != itemId ||
        mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = UpdateEngineeringItemCommand(
      itemId: itemId,
      name: next.name ?? name,
      position: next.position ?? position,
      endPosition: next.endPosition ?? endPosition,
      slopeCmPerM: next.slopeCmPerM ?? slopeCmPerM,
      diameterMm: next.diameterMm ?? diameterMm,
      powerWatts: next.powerWatts ?? powerWatts,
      manifoldOutlets: next.manifoldOutlets ?? manifoldOutlets,
      rotationDeg: next.rotationDeg ?? rotationDeg,
      mergeKey: mergeKey,
    );
    merged._before = _before;
    return merged;
  }
}

class DeleteEngineeringItemsCommand extends CadCommand {
  final Set<String> itemIds;
  List<EngineeringItem>? _removed;

  DeleteEngineeringItemsCommand(this.itemIds);

  @override
  String get description => 'Удалить инженерные элементы';

  @override
  void execute(ProjectDocument doc) {
    _removed ??= doc.engineeringItems
        .where((e) => itemIds.contains(e.id))
        .map((e) => e.clone())
        .toList();
    doc.engineeringItems.removeWhere((e) => itemIds.contains(e.id));
  }

  @override
  void undo(ProjectDocument doc) {
    if (_removed == null) return;
    for (final e in _removed!) {
      if (!doc.engineeringItems.any((x) => x.id == e.id)) {
        doc.engineeringItems.add(e.clone());
      }
    }
  }
}

class AddHeatedFloorZoneCommand extends CadCommand {
  final HeatedFloorZone zone;

  AddHeatedFloorZoneCommand(this.zone);

  @override
  String get description => 'Добавить контур тёплого пола';

  @override
  void execute(ProjectDocument doc) {
    doc.heatedFloorZones.removeWhere((h) => h.zoneId == zone.zoneId && h.id == zone.id);
    doc.heatedFloorZones.add(zone);
  }

  @override
  void undo(ProjectDocument doc) {
    doc.heatedFloorZones.removeWhere((h) => h.id == zone.id);
  }
}

class DeleteHeatedFloorZonesCommand extends CadCommand {
  final Set<String> zoneIds;
  List<HeatedFloorZone>? _removed;

  DeleteHeatedFloorZonesCommand(this.zoneIds);

  @override
  String get description => 'Удалить контур тёплого пола';

  @override
  void execute(ProjectDocument doc) {
    _removed ??= doc.heatedFloorZones
        .where((h) => zoneIds.contains(h.id))
        .map((h) => h.clone())
        .toList();
    doc.heatedFloorZones.removeWhere((h) => zoneIds.contains(h.id));
  }

  @override
  void undo(ProjectDocument doc) {
    if (_removed == null) return;
    for (final h in _removed!) {
      if (!doc.heatedFloorZones.any((x) => x.id == h.id)) {
        doc.heatedFloorZones.add(h.clone());
      }
    }
  }
}

class UpdateHeatedFloorZoneCommand extends CadCommand {
  final String zoneId;
  final String? name;
  final double? wattagePerSqM;
  final double? pipeSpacingMm;
  final int? pipeDiameterMm;
  final double? feedLengthM;
  final bool? isElectric;
  @override
  final String? mergeKey;

  HeatedFloorZone? _before;

  UpdateHeatedFloorZoneCommand({
    required this.zoneId,
    this.name,
    this.wattagePerSqM,
    this.pipeSpacingMm,
    this.pipeDiameterMm,
    this.feedLengthM,
    this.isElectric,
    this.mergeKey,
  });

  @override
  String get description => 'Изменить контур тёплого пола';

  @override
  void execute(ProjectDocument doc) {
    final hf = doc.heatedFloorZones.where((z) => z.id == zoneId).firstOrNull;
    if (hf == null) return;
    _before ??= hf.clone();
    if (name != null) hf.name = name!;
    if (wattagePerSqM != null) {
      hf.wattagePerSqM = wattagePerSqM!.clamp(40.0, 400.0);
      hf.totalWatts =
          double.parse((hf.netAreaSqM * hf.wattagePerSqM).toStringAsFixed(0));
    }
    if (pipeSpacingMm != null) hf.pipeSpacingMm = pipeSpacingMm!.clamp(50.0, 400.0);
    if (pipeDiameterMm != null) hf.pipeDiameterMm = pipeDiameterMm!;
    if (feedLengthM != null) hf.feedLengthM = feedLengthM!.clamp(0.0, 100.0);
    if (isElectric != null) hf.isElectric = isElectric!;
  }

  @override
  void undo(ProjectDocument doc) {
    if (_before == null) return;
    final idx = doc.heatedFloorZones.indexWhere((z) => z.id == zoneId);
    if (idx != -1) {
      doc.heatedFloorZones[idx] = _before!.clone();
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! UpdateHeatedFloorZoneCommand ||
        next.zoneId != zoneId ||
        mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = UpdateHeatedFloorZoneCommand(
      zoneId: zoneId,
      name: next.name ?? name,
      wattagePerSqM: next.wattagePerSqM ?? wattagePerSqM,
      pipeSpacingMm: next.pipeSpacingMm ?? pipeSpacingMm,
      pipeDiameterMm: next.pipeDiameterMm ?? pipeDiameterMm,
      feedLengthM: next.feedLengthM ?? feedLengthM,
      isElectric: next.isElectric ?? isElectric,
      mergeKey: mergeKey,
    );
    merged._before = _before;
    return merged;
  }
}
