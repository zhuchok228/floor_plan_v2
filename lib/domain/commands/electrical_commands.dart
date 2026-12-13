import '../../core/geometry/vec2.dart';
import '../models/electrical_item.dart';
import '../models/electrical_panel_config.dart';
import '../models/project_document.dart';
import 'cad_command.dart';

class AddElectricalCommand extends CadCommand {
  final ElectricalItem item;

  AddElectricalCommand(this.item);

  @override
  String get description => 'Добавить электрику';

  @override
  void execute(ProjectDocument doc) {
    if (!doc.electricalItems.any((e) => e.id == item.id)) {
      doc.electricalItems.add(item);
    }
  }

  @override
  void undo(ProjectDocument doc) {
    doc.electricalItems.removeWhere((e) => e.id == item.id);
  }
}

class MoveElectricalCommand extends CadCommand {
  final String itemId;
  final Vec2 newPosition;
  final double newRotationDeg;
  final String? newHostWallId;
  final double? newTAlongWall;
  final int newSideSign;
  @override
  final String? mergeKey;

  ElectricalItem? _before;

  MoveElectricalCommand({
    required this.itemId,
    required this.newPosition,
    required this.newRotationDeg,
    this.newHostWallId,
    this.newTAlongWall,
    this.newSideSign = 1,
    this.mergeKey,
  });

  @override
  String get description => 'Переместить элемент электрики';

  @override
  void execute(ProjectDocument doc) {
    final item = doc.electricalItems.where((e) => e.id == itemId).firstOrNull;
    if (item == null) return;
    _before ??= item.clone();
    item.position = newPosition;
    item.rotationDeg = newRotationDeg;
    item.hostWallId = newHostWallId;
    item.tAlongWall = newTAlongWall;
    item.sideSign = newSideSign;
  }

  @override
  void undo(ProjectDocument doc) {
    if (_before == null) return;
    final idx = doc.electricalItems.indexWhere((e) => e.id == itemId);
    if (idx != -1) {
      doc.electricalItems[idx] = _before!.clone();
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! MoveElectricalCommand ||
        next.itemId != itemId ||
        next.mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = MoveElectricalCommand(
      itemId: itemId,
      newPosition: next.newPosition,
      newRotationDeg: next.newRotationDeg,
      newHostWallId: next.newHostWallId,
      newTAlongWall: next.newTAlongWall,
      newSideSign: next.newSideSign,
      mergeKey: mergeKey,
    );
    merged._before = _before;
    return merged;
  }
}

class UpdateElectricalCommand extends CadCommand {
  final String itemId;
  final String? name;
  final Vec2? position;
  final double? heightFromFloorMm;
  final double? rotationDeg;
  final String? groupLabel;
  final bool? showLabel;
  final String? hostWallId;
  final double? tAlongWall;
  final int? sideSign;
  final String? circuitGroupId;
  final bool clearCircuitGroupId;
  final List<String>? linkedSwitchIds;
  final List<ElectricalConsumer>? consumers;
  @override
  final String? mergeKey;

  ElectricalItem? _before;

  UpdateElectricalCommand({
    required this.itemId,
    this.name,
    this.position,
    this.heightFromFloorMm,
    this.rotationDeg,
    this.groupLabel,
    this.showLabel,
    this.hostWallId,
    this.tAlongWall,
    this.sideSign,
    this.circuitGroupId,
    this.clearCircuitGroupId = false,
    this.linkedSwitchIds,
    this.consumers,
    this.mergeKey,
  });

  @override
  String get description => 'Изменить параметры электрики';

  @override
  void execute(ProjectDocument doc) {
    final item = doc.electricalItems.where((e) => e.id == itemId).firstOrNull;
    if (item == null) return;
    _before ??= item.clone();
    if (name != null) item.name = name!;
    if (position != null) item.position = position!;
    if (heightFromFloorMm != null) item.heightFromFloorMm = heightFromFloorMm!;
    if (rotationDeg != null) item.rotationDeg = rotationDeg!;
    if (groupLabel != null) item.groupLabel = groupLabel!;
    if (showLabel != null) item.showLabel = showLabel!;
    if (hostWallId != null) item.hostWallId = hostWallId;
    if (tAlongWall != null) item.tAlongWall = tAlongWall;
    if (sideSign != null) item.sideSign = sideSign!;
    if (clearCircuitGroupId) {
      item.circuitGroupId = null;
    } else if (circuitGroupId != null) {
      item.circuitGroupId = circuitGroupId;
    }
    if (linkedSwitchIds != null) {
      item.linkedSwitchIds = List<String>.from(linkedSwitchIds!);
    }
    if (consumers != null) {
      item.consumers = consumers!.map((c) => c.clone()).toList();
    }
  }

  @override
  void undo(ProjectDocument doc) {
    if (_before == null) return;
    final idx = doc.electricalItems.indexWhere((e) => e.id == itemId);
    if (idx != -1) {
      doc.electricalItems[idx] = _before!.clone();
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! UpdateElectricalCommand ||
        next.itemId != itemId ||
        next.mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = UpdateElectricalCommand(
      itemId: itemId,
      name: next.name ?? name,
      position: next.position ?? position,
      heightFromFloorMm: next.heightFromFloorMm ?? heightFromFloorMm,
      rotationDeg: next.rotationDeg ?? rotationDeg,
      groupLabel: next.groupLabel ?? groupLabel,
      showLabel: next.showLabel ?? showLabel,
      hostWallId: next.hostWallId ?? hostWallId,
      tAlongWall: next.tAlongWall ?? tAlongWall,
      sideSign: next.sideSign ?? sideSign,
      circuitGroupId: next.clearCircuitGroupId
          ? null
          : (next.circuitGroupId ?? circuitGroupId),
      clearCircuitGroupId: next.clearCircuitGroupId ||
          (clearCircuitGroupId && next.circuitGroupId == null),
      linkedSwitchIds: next.linkedSwitchIds ?? linkedSwitchIds,
      consumers: next.consumers ?? consumers,
      mergeKey: mergeKey,
    );
    merged._before = _before;
    return merged;
  }
}

class UpdateElectricalPanelConfigCommand extends CadCommand {
  final ElectricalPanelConfig nextConfig;
  ElectricalPanelConfig? _before;

  UpdateElectricalPanelConfigCommand(this.nextConfig);

  @override
  String get description => 'Изменить параметры электрощита';

  @override
  void execute(ProjectDocument doc) {
    _before ??= doc.electricalPanelConfig.clone();
    doc.electricalPanelConfig = nextConfig.clone();
  }

  @override
  void undo(ProjectDocument doc) {
    if (_before != null) {
      doc.electricalPanelConfig = _before!.clone();
    }
  }
}

class DeleteElectricalCommand extends CadCommand {
  final Set<String> itemIds;
  List<ElectricalItem>? _removed;

  DeleteElectricalCommand(this.itemIds);

  @override
  String get description => 'Удалить электрику';

  @override
  void execute(ProjectDocument doc) {
    _removed ??= doc.electricalItems
        .where((e) => itemIds.contains(e.id))
        .map((e) => e.clone())
        .toList();
    doc.electricalItems.removeWhere((e) => itemIds.contains(e.id));
  }

  @override
  void undo(ProjectDocument doc) {
    if (_removed == null) return;
    for (final e in _removed!) {
      if (!doc.electricalItems.any((existing) => existing.id == e.id)) {
        doc.electricalItems.add(e.clone());
      }
    }
  }
}
