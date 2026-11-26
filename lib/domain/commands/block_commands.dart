import 'package:uuid/uuid.dart';
import '../../core/geometry/vec2.dart';
import '../models/custom_block.dart';
import '../models/electrical_item.dart';
import '../models/engineering_item.dart';
import '../models/interior_object.dart';
import '../models/project_document.dart';
import '../models/project_snapshot.dart';
import 'cad_command.dart';
import 'document_commands.dart';

class SaveCustomBlockCommand extends CadCommand {
  final CustomBlock block;

  SaveCustomBlockCommand(this.block);

  @override
  String get description => 'Сохранить сборку «${block.name}»';

  @override
  void execute(ProjectDocument doc) {
    doc.customBlocks.removeWhere((b) => b.id == block.id);
    doc.customBlocks.add(block.clone());
  }

  @override
  void undo(ProjectDocument doc) {
    doc.customBlocks.removeWhere((b) => b.id == block.id);
  }
}

class DeleteCustomBlockCommand extends CadCommand {
  final String blockId;
  CustomBlock? _removed;

  DeleteCustomBlockCommand(this.blockId);

  @override
  String get description => 'Удалить сборку';

  @override
  void execute(ProjectDocument doc) {
    _removed ??=
        doc.customBlocks.where((b) => b.id == blockId).firstOrNull?.clone();
    doc.customBlocks.removeWhere((b) => b.id == blockId);
  }

  @override
  void undo(ProjectDocument doc) {
    if (_removed != null &&
        !doc.customBlocks.any((b) => b.id == _removed!.id)) {
      doc.customBlocks.add(_removed!.clone());
    }
  }
}

class InsertCustomBlockCommand extends CadCommand {
  static const Uuid _uuid = Uuid();

  final CustomBlock block;
  final Vec2 targetCenter;
  final List<String> insertedObjectIds = [];
  final List<String> insertedElectricalIds = [];
  final List<String> insertedEngineeringIds = [];

  InsertCustomBlockCommand({
    required this.block,
    required this.targetCenter,
  });

  @override
  String get description => 'Вставить сборку «${block.name}»';

  @override
  void execute(ProjectDocument doc) {
    insertedObjectIds.clear();
    insertedElectricalIds.clear();
    insertedEngineeringIds.clear();

    for (final srcObj in block.objects) {
      final fresh = InteriorObject(
        id: _uuid.v4(),
        category: srcObj.category,
        name: srcObj.name,
        position: targetCenter + srcObj.position,
        widthMeters: srcObj.widthMeters,
        depthMeters: srcObj.depthMeters,
        heightMeters: srcObj.heightMeters,
        rotationDeg: srcObj.rotationDeg,
        textureId: srcObj.textureId,
        model3dPath: srcObj.model3dPath,
        previewImagePath: srcObj.previewImagePath,
      );
      doc.objects.add(fresh);
      insertedObjectIds.add(fresh.id);
    }

    for (final srcEl in block.electricalItems) {
      final fresh = ElectricalItem(
        id: _uuid.v4(),
        hostWallId: null,
        tAlongWall: null,
        sideSign: srcEl.sideSign,
        circuitGroupId: srcEl.circuitGroupId,
        linkedSwitchIds: List<String>.from(srcEl.linkedSwitchIds),
        name: srcEl.name,
        type: srcEl.type,
        subType: srcEl.subType,
        position: targetCenter + srcEl.position,
        heightFromFloorMm: srcEl.heightFromFloorMm,
        rotationDeg: srcEl.rotationDeg,
        groupLabel: srcEl.groupLabel,
        showLabel: srcEl.showLabel,
      );
      doc.electricalItems.add(fresh);
      insertedElectricalIds.add(fresh.id);
    }

    for (final srcEng in block.engineeringItems) {
      final fresh = EngineeringItem(
        id: _uuid.v4(),
        system: srcEng.system,
        kind: srcEng.kind,
        name: srcEng.name,
        position: targetCenter + srcEng.position,
        endPosition: srcEng.endPosition != null
            ? targetCenter + srcEng.endPosition!
            : null,
        rotationDeg: srcEng.rotationDeg,
        zoneId: srcEng.zoneId,
        hostWallId: null,
        diameterMm: srcEng.diameterMm,
        slopeCmPerM: srcEng.slopeCmPerM,
        powerWatts: srcEng.powerWatts,
        manifoldOutlets: srcEng.manifoldOutlets,
        status: srcEng.status,
      );
      doc.engineeringItems.add(fresh);
      insertedEngineeringIds.add(fresh.id);
    }
  }

  @override
  void undo(ProjectDocument doc) {
    doc.objects.removeWhere((o) => insertedObjectIds.contains(o.id));
    doc.electricalItems.removeWhere((e) => insertedElectricalIds.contains(e.id));
    doc.engineeringItems.removeWhere((n) => insertedEngineeringIds.contains(n.id));
  }
}

class SaveProjectSnapshotCommand extends CadCommand {
  final ProjectSnapshot snapshot;

  SaveProjectSnapshotCommand(this.snapshot);

  @override
  String get description => 'Сохранить вариант «${snapshot.name}»';

  @override
  void execute(ProjectDocument doc) {
    doc.snapshots.removeWhere((s) => s.id == snapshot.id);
    doc.snapshots.add(snapshot.clone());
  }

  @override
  void undo(ProjectDocument doc) {
    doc.snapshots.removeWhere((s) => s.id == snapshot.id);
  }
}

class DeleteProjectSnapshotCommand extends CadCommand {
  final String snapshotId;
  ProjectSnapshot? _removed;

  DeleteProjectSnapshotCommand(this.snapshotId);

  @override
  String get description => 'Удалить вариант планировки';

  @override
  void execute(ProjectDocument doc) {
    _removed ??=
        doc.snapshots.where((s) => s.id == snapshotId).firstOrNull?.clone();
    doc.snapshots.removeWhere((s) => s.id == snapshotId);
  }

  @override
  void undo(ProjectDocument doc) {
    if (_removed != null && !doc.snapshots.any((s) => s.id == _removed!.id)) {
      doc.snapshots.add(_removed!.clone());
    }
  }
}

class RestoreProjectSnapshotCommand extends CadCommand {
  final ProjectDocument targetDocument;
  final String snapshotName;
  ProjectDocument? _beforeState;

  RestoreProjectSnapshotCommand({
    required this.targetDocument,
    required this.snapshotName,
  });

  @override
  String get description => 'Переключить на вариант «$snapshotName»';

  @override
  void execute(ProjectDocument doc) {
    _beforeState ??= doc.clone();
    LoadTemplateCommand.applySnapshot(
      doc,
      targetDocument,
      preserveSnapshots: true,
    );
  }

  @override
  void undo(ProjectDocument doc) {
    if (_beforeState != null) {
      LoadTemplateCommand.applySnapshot(
        doc,
        _beforeState!,
        preserveSnapshots: true,
      );
    }
  }
}
