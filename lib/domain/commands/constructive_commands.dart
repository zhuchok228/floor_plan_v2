import '../../core/geometry/vec2.dart';
import '../models/constructive_element.dart';
import '../models/editor_enums.dart';
import '../models/project_document.dart';
import '../models/room_zone.dart';
import 'cad_command.dart';

class AddConstructiveCommand extends CadCommand {
  final ConstructiveElement element;
  List<RoomZone>? _beforeZones;

  AddConstructiveCommand(this.element);

  @override
  String get description => 'Добавить ${element.name}';

  @override
  void execute(ProjectDocument doc) {
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();
    if (!doc.constructiveElements.any((c) => c.id == element.id)) {
      doc.constructiveElements.add(element);
    }
    if (element.subtractsFloorArea) {
      doc.rebuildAutoZones();
    }
  }

  @override
  void undo(ProjectDocument doc) {
    doc.constructiveElements.removeWhere((c) => c.id == element.id);
    if (element.subtractsFloorArea && _beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }
}

class MoveConstructiveCommand extends CadCommand {
  final String elementId;
  final Vec2 newPosition;
  final double? newRotationDeg;
  final String? newHostWallId;
  final double? newTAlongWall;
  @override
  final String? mergeKey;

  ConstructiveElement? _before;
  List<RoomZone>? _beforeZones;

  MoveConstructiveCommand({
    required this.elementId,
    required this.newPosition,
    this.newRotationDeg,
    this.newHostWallId,
    this.newTAlongWall,
    this.mergeKey,
  });

  @override
  String get description => 'Переместить конструктив';

  @override
  void execute(ProjectDocument doc) {
    final c = doc.constructiveById(elementId);
    if (c == null) return;
    _before ??= c.clone();
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();
    c.position = newPosition;
    if (newRotationDeg != null) c.rotationDeg = newRotationDeg!;
    if (newHostWallId != null) c.hostWallId = newHostWallId;
    if (newTAlongWall != null) c.tAlongWall = newTAlongWall;
    if (c.subtractsFloorArea) {
      doc.rebuildAutoZones();
    }
  }

  @override
  void undo(ProjectDocument doc) {
    if (_before == null) return;
    final idx = doc.constructiveElements.indexWhere((c) => c.id == elementId);
    if (idx != -1) {
      doc.constructiveElements[idx] = _before!.clone();
    }
    if (_beforeZones != null && _before!.subtractsFloorArea) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! MoveConstructiveCommand ||
        next.elementId != elementId ||
        next.mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = MoveConstructiveCommand(
      elementId: elementId,
      newPosition: next.newPosition,
      newRotationDeg: next.newRotationDeg ?? newRotationDeg,
      newHostWallId: next.newHostWallId ?? newHostWallId,
      newTAlongWall: next.newTAlongWall ?? newTAlongWall,
      mergeKey: mergeKey,
    );
    merged._before = _before;
    merged._beforeZones = _beforeZones;
    return merged;
  }
}

class UpdateConstructiveCommand extends CadCommand {
  final String elementId;
  final String? name;
  final double? widthCm;
  final double? depthCm;
  final double? heightCm;
  final double? elevationCm;
  final double? rotationDeg;
  final RenovationStatus? status;
  @override
  final String? mergeKey;

  ConstructiveElement? _before;
  List<RoomZone>? _beforeZones;

  UpdateConstructiveCommand({
    required this.elementId,
    this.name,
    this.widthCm,
    this.depthCm,
    this.heightCm,
    this.elevationCm,
    this.rotationDeg,
    this.status,
    this.mergeKey,
  });

  @override
  String get description => 'Изменить параметры конструктива';

  @override
  void execute(ProjectDocument doc) {
    final c = doc.constructiveById(elementId);
    if (c == null) return;
    _before ??= c.clone();
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();
    if (name != null) c.name = name!;
    if (widthCm != null) c.widthCm = widthCm!;
    if (depthCm != null) c.depthCm = depthCm!;
    if (heightCm != null) c.heightCm = heightCm!;
    if (elevationCm != null) c.elevationCm = elevationCm!;
    if (rotationDeg != null) c.rotationDeg = rotationDeg!;
    if (status != null) c.status = status!;
    if (c.subtractsFloorArea) {
      doc.rebuildAutoZones();
    }
  }

  @override
  void undo(ProjectDocument doc) {
    if (_before == null) return;
    final idx = doc.constructiveElements.indexWhere((c) => c.id == elementId);
    if (idx != -1) {
      doc.constructiveElements[idx] = _before!.clone();
    }
    if (_beforeZones != null && _before!.subtractsFloorArea) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! UpdateConstructiveCommand ||
        next.elementId != elementId ||
        next.mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = UpdateConstructiveCommand(
      elementId: elementId,
      name: next.name ?? name,
      widthCm: next.widthCm ?? widthCm,
      depthCm: next.depthCm ?? depthCm,
      heightCm: next.heightCm ?? heightCm,
      elevationCm: next.elevationCm ?? elevationCm,
      rotationDeg: next.rotationDeg ?? rotationDeg,
      status: next.status ?? status,
      mergeKey: mergeKey,
    );
    merged._before = _before;
    merged._beforeZones = _beforeZones;
    return merged;
  }
}

class DeleteConstructivesCommand extends CadCommand {
  final Set<String> elementIds;
  List<ConstructiveElement>? _removed;
  List<RoomZone>? _beforeZones;

  DeleteConstructivesCommand(this.elementIds);

  @override
  String get description => 'Удалить конструктив';

  @override
  void execute(ProjectDocument doc) {
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();
    _removed ??= doc.constructiveElements
        .where((c) => elementIds.contains(c.id))
        .map((c) => c.clone())
        .toList();
    final affectsZones = _removed!.any((c) => c.subtractsFloorArea);
    doc.constructiveElements.removeWhere((c) => elementIds.contains(c.id));
    if (affectsZones) {
      doc.rebuildAutoZones();
    }
  }

  @override
  void undo(ProjectDocument doc) {
    if (_removed == null) return;
    for (final c in _removed!) {
      if (!doc.constructiveElements.any((x) => x.id == c.id)) {
        doc.constructiveElements.add(c.clone());
      }
    }
    if (_beforeZones != null && _removed!.any((c) => c.subtractsFloorArea)) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }
}
