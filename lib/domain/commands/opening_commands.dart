import '../../core/geometry/vec2.dart';
import '../models/editor_enums.dart';
import '../models/project_document.dart';
import '../models/wall_opening.dart';
import 'cad_command.dart';

class AddOpeningCommand extends CadCommand {
  final WallOpening opening;

  AddOpeningCommand(this.opening);

  @override
  String get description => 'Добавить проем';

  @override
  void execute(ProjectDocument doc) {
    if (!doc.openings.any((o) => o.id == opening.id)) {
      doc.openings.add(opening);
    }
  }

  @override
  void undo(ProjectDocument doc) {
    doc.openings.removeWhere((o) => o.id == opening.id);
  }
}

class MoveOpeningCommand extends CadCommand {
  final String openingId;
  final Vec2 newPosition;
  final double newRotation;
  final double newDepthCm;
  final String? newHostWallId;
  final double? newTAlongWall;
  @override
  final String? mergeKey;

  WallOpening? _before;

  MoveOpeningCommand({
    required this.openingId,
    required this.newPosition,
    required this.newRotation,
    required this.newDepthCm,
    this.newHostWallId,
    this.newTAlongWall,
    this.mergeKey,
  });

  @override
  String get description => 'Переместить проем';

  @override
  void execute(ProjectDocument doc) {
    final op = doc.openings.where((o) => o.id == openingId).firstOrNull;
    if (op == null) return;
    _before ??= op.clone();
    op.position = newPosition;
    op.rotation = newRotation;
    op.depthCm = newDepthCm;
    op.hostWallId = newHostWallId;
    op.tAlongWall = newTAlongWall;
  }

  @override
  void undo(ProjectDocument doc) {
    if (_before == null) return;
    final idx = doc.openings.indexWhere((o) => o.id == openingId);
    if (idx != -1) {
      doc.openings[idx] = _before!.clone();
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! MoveOpeningCommand ||
        next.openingId != openingId ||
        next.mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = MoveOpeningCommand(
      openingId: openingId,
      newPosition: next.newPosition,
      newRotation: next.newRotation,
      newDepthCm: next.newDepthCm,
      newHostWallId: next.newHostWallId,
      newTAlongWall: next.newTAlongWall,
      mergeKey: mergeKey,
    );
    merged._before = _before;
    return merged;
  }
}

class UpdateOpeningCommand extends CadCommand {
  final String openingId;
  final double? widthMeters;
  final double? heightMeters;
  final double? sillHeightMeters;
  final bool? flipHorizontal;
  final bool? flipVertical;
  final String? textureId;
  final bool updateTextureId;
  final RenovationStatus? status;
  @override
  final String? mergeKey;

  WallOpening? _before;

  UpdateOpeningCommand({
    required this.openingId,
    this.widthMeters,
    this.heightMeters,
    this.sillHeightMeters,
    this.flipHorizontal,
    this.flipVertical,
    this.textureId,
    this.updateTextureId = false,
    this.status,
    this.mergeKey,
  });

  @override
  String get description => 'Изменить параметры проема';

  @override
  void execute(ProjectDocument doc) {
    final op = doc.openings.where((o) => o.id == openingId).firstOrNull;
    if (op == null) return;
    _before ??= op.clone();
    if (widthMeters != null) op.widthMeters = widthMeters!;
    if (heightMeters != null) op.heightMeters = heightMeters!;
    if (sillHeightMeters != null) op.sillHeightMeters = sillHeightMeters!;
    if (flipHorizontal != null) op.flipHorizontal = flipHorizontal!;
    if (flipVertical != null) op.flipVertical = flipVertical!;
    if (updateTextureId) op.textureId = textureId;
    if (status != null) op.status = status!;
  }

  @override
  void undo(ProjectDocument doc) {
    if (_before == null) return;
    final idx = doc.openings.indexWhere((o) => o.id == openingId);
    if (idx != -1) {
      doc.openings[idx] = _before!.clone();
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! UpdateOpeningCommand ||
        next.openingId != openingId ||
        next.mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = UpdateOpeningCommand(
      openingId: openingId,
      widthMeters: next.widthMeters ?? widthMeters,
      heightMeters: next.heightMeters ?? heightMeters,
      sillHeightMeters: next.sillHeightMeters ?? sillHeightMeters,
      flipHorizontal: next.flipHorizontal ?? flipHorizontal,
      flipVertical: next.flipVertical ?? flipVertical,
      textureId: next.updateTextureId ? next.textureId : textureId,
      updateTextureId: updateTextureId || next.updateTextureId,
      status: next.status ?? status,
      mergeKey: mergeKey,
    );
    merged._before = _before;
    return merged;
  }
}

class DeleteOpeningsCommand extends CadCommand {
  final Set<String> openingIds;
  List<WallOpening>? _removed;

  DeleteOpeningsCommand(this.openingIds);

  @override
  String get description => 'Удалить проемы';

  @override
  void execute(ProjectDocument doc) {
    _removed ??= doc.openings
        .where((o) => openingIds.contains(o.id))
        .map((o) => o.clone())
        .toList();
    doc.openings.removeWhere((o) => openingIds.contains(o.id));
  }

  @override
  void undo(ProjectDocument doc) {
    if (_removed == null) return;
    for (final o in _removed!) {
      if (!doc.openings.any((e) => e.id == o.id)) {
        doc.openings.add(o.clone());
      }
    }
  }
}
