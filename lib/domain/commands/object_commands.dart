import '../../core/geometry/vec2.dart';
import '../models/interior_object.dart';
import '../models/project_document.dart';
import 'cad_command.dart';

class AddObjectCommand extends CadCommand {
  final InteriorObject object;

  AddObjectCommand(this.object);

  @override
  String get description => 'Добавить объект';

  @override
  void execute(ProjectDocument doc) {
    if (!doc.objects.any((o) => o.id == object.id)) {
      doc.objects.add(object);
    }
  }

  @override
  void undo(ProjectDocument doc) {
    doc.objects.removeWhere((o) => o.id == object.id);
  }
}

class TransformObjectsCommand extends CadCommand {
  final Map<String, ({Vec2 position, double rotationDeg})> targets;
  @override
  final String? mergeKey;

  Map<String, ({Vec2 position, double rotationDeg})>? _before;

  TransformObjectsCommand({
    required this.targets,
    this.mergeKey,
  });

  @override
  String get description => 'Переместить / повернуть объект';

  @override
  void execute(ProjectDocument doc) {
    _before ??= {
      for (final obj in doc.objects)
        if (targets.containsKey(obj.id))
          obj.id: (position: obj.position, rotationDeg: obj.rotationDeg),
    };
    for (final obj in doc.objects) {
      final t = targets[obj.id];
      if (t != null) {
        obj.position = t.position;
        obj.rotationDeg = t.rotationDeg;
      }
    }
  }

  @override
  void undo(ProjectDocument doc) {
    if (_before == null) return;
    for (final obj in doc.objects) {
      final prev = _before![obj.id];
      if (prev != null) {
        obj.position = prev.position;
        obj.rotationDeg = prev.rotationDeg;
      }
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! TransformObjectsCommand ||
        next.mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = TransformObjectsCommand(
      targets: {...targets, ...next.targets},
      mergeKey: mergeKey,
    );
    merged._before = _before;
    return merged;
  }
}

class UpdateObjectCommand extends CadCommand {
  final String objectId;
  final String? name;
  final Vec2? position;
  final double? widthMeters;
  final double? depthMeters;
  final double? heightMeters;
  final double? rotationDeg;
  final String? textureId;
  final bool updateTextureId;
  final String? model3dPath;
  final bool updateModel3dPath;
  @override
  final String? mergeKey;

  InteriorObject? _before;

  UpdateObjectCommand({
    required this.objectId,
    this.name,
    this.position,
    this.widthMeters,
    this.depthMeters,
    this.heightMeters,
    this.rotationDeg,
    this.textureId,
    this.updateTextureId = false,
    this.model3dPath,
    this.updateModel3dPath = false,
    this.mergeKey,
  });

  @override
  String get description => 'Изменить параметры объекта';

  @override
  void execute(ProjectDocument doc) {
    final obj = doc.objects.where((o) => o.id == objectId).firstOrNull;
    if (obj == null) return;
    _before ??= obj.clone();
    if (name != null) obj.name = name!;
    if (position != null) obj.position = position!;
    if (widthMeters != null) obj.widthMeters = widthMeters!;
    if (depthMeters != null) obj.depthMeters = depthMeters!;
    if (heightMeters != null) obj.heightMeters = heightMeters!;
    if (rotationDeg != null) obj.rotationDeg = rotationDeg!;
    if (updateTextureId) obj.textureId = textureId;
    if (updateModel3dPath) obj.model3dPath = model3dPath;
  }

  @override
  void undo(ProjectDocument doc) {
    if (_before == null) return;
    final idx = doc.objects.indexWhere((o) => o.id == objectId);
    if (idx != -1) {
      doc.objects[idx] = _before!.clone();
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! UpdateObjectCommand ||
        next.objectId != objectId ||
        next.mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = UpdateObjectCommand(
      objectId: objectId,
      name: next.name ?? name,
      position: next.position ?? position,
      widthMeters: next.widthMeters ?? widthMeters,
      depthMeters: next.depthMeters ?? depthMeters,
      heightMeters: next.heightMeters ?? heightMeters,
      rotationDeg: next.rotationDeg ?? rotationDeg,
      textureId: next.updateTextureId ? next.textureId : textureId,
      updateTextureId: updateTextureId || next.updateTextureId,
      model3dPath: next.updateModel3dPath ? next.model3dPath : model3dPath,
      updateModel3dPath: updateModel3dPath || next.updateModel3dPath,
      mergeKey: mergeKey,
    );
    merged._before = _before;
    return merged;
  }
}

class DeleteObjectsCommand extends CadCommand {
  final Set<String> objectIds;
  List<InteriorObject>? _removed;

  DeleteObjectsCommand(this.objectIds);

  @override
  String get description => 'Удалить объекты';

  @override
  void execute(ProjectDocument doc) {
    _removed ??= doc.objects
        .where((o) => objectIds.contains(o.id))
        .map((o) => o.clone())
        .toList();
    doc.objects.removeWhere((o) => objectIds.contains(o.id));
  }

  @override
  void undo(ProjectDocument doc) {
    if (_removed == null) return;
    for (final o in _removed!) {
      if (!doc.objects.any((e) => e.id == o.id)) {
        doc.objects.add(o.clone());
      }
    }
  }
}
