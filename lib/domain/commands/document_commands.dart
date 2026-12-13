import '../models/camera_bookmark.dart';
import '../models/constructive_element.dart';
import '../models/dimension_line.dart';
import '../models/editor_enums.dart';
import '../models/electrical_item.dart';
import '../models/engineering_item.dart';
import '../models/interior_object.dart';
import '../models/project_document.dart';
import '../models/room_zone.dart';
import '../models/underlay_config.dart';
import '../models/wall.dart';
import '../models/wall_opening.dart';
import '../presets/style_moodboards.dart';
import 'cad_command.dart';

class UpdateWallHeightCommand extends CadCommand {
  final double newHeightMeters;
  double? _beforeHeightMeters;
  @override
  final String? mergeKey;

  UpdateWallHeightCommand(
    this.newHeightMeters, {
    this.mergeKey = 'wall_height',
  });

  @override
  String get description => 'Изменить высоту потолков';

  @override
  void execute(ProjectDocument doc) {
    _beforeHeightMeters ??= doc.wallHeightMeters;
    doc.wallHeightMeters = newHeightMeters;
  }

  @override
  void undo(ProjectDocument doc) {
    if (_beforeHeightMeters != null) {
      doc.wallHeightMeters = _beforeHeightMeters!;
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! UpdateWallHeightCommand ||
        next.mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged =
        UpdateWallHeightCommand(next.newHeightMeters, mergeKey: mergeKey);
    merged._beforeHeightMeters = _beforeHeightMeters;
    return merged;
  }
}

class AddDimensionCommand extends CadCommand {
  final CustomDimensionLine dimension;

  AddDimensionCommand(this.dimension);

  @override
  String get description => 'Добавить размерную линию';

  @override
  void execute(ProjectDocument doc) {
    if (!doc.customDimensions.any((d) => d.id == dimension.id)) {
      doc.customDimensions.add(dimension);
    }
  }

  @override
  void undo(ProjectDocument doc) {
    doc.customDimensions.removeWhere((d) => d.id == dimension.id);
  }
}

class LoadTemplateCommand extends CadCommand {
  final ProjectDocument templateState;
  ProjectDocument? _beforeState;

  LoadTemplateCommand(this.templateState);

  @override
  String get description => 'Загрузить шаблон';

  @override
  void execute(ProjectDocument doc) {
    _beforeState ??= doc.clone();
    applySnapshot(doc, templateState);
    doc.rebuildAutoZones();
  }

  @override
  void undo(ProjectDocument doc) {
    if (_beforeState != null) {
      applySnapshot(doc, _beforeState!);
    }
  }

  static void applySnapshot(
    ProjectDocument target,
    ProjectDocument src, {
    bool preserveSnapshots = false,
  }) {
    target.wallHeightMeters = src.wallHeightMeters;
    target.underlay = src.underlay?.clone();
    target.renovationPhaseFilter = src.renovationPhaseFilter;
    target.northAngleDeg = src.northAngleDeg;
    target.sunTimeHours = src.sunTimeHours;
    target.lightGroupFilterActive = src.lightGroupFilterActive;
    target.activeLightGroupIds
      ..clear()
      ..addAll(src.activeLightGroupIds);
    target.activeMoodboardId = src.activeMoodboardId;
    target.electricalPanelConfig = src.electricalPanelConfig.clone();
    target.walls
      ..clear()
      ..addAll(src.walls.map((w) => w.clone()));
    target.zones
      ..clear()
      ..addAll(src.zones.map((z) => z.clone()));
    target.openings
      ..clear()
      ..addAll(src.openings.map((o) => o.clone()));
    target.objects
      ..clear()
      ..addAll(src.objects.map((o) => o.clone()));
    target.electricalItems
      ..clear()
      ..addAll(src.electricalItems.map((e) => e.clone()));
    target.customDimensions
      ..clear()
      ..addAll(src.customDimensions.map((d) => d.clone()));
    target.constructiveElements
      ..clear()
      ..addAll(src.constructiveElements.map((c) => c.clone()));
    target.cameraBookmarks
      ..clear()
      ..addAll(src.cameraBookmarks.map((b) => b.clone()));
    target.engineeringItems
      ..clear()
      ..addAll(src.engineeringItems.map((n) => n.clone()));
    target.heatedFloorZones
      ..clear()
      ..addAll(src.heatedFloorZones.map((h) => h.clone()));
    target.customBlocks
      ..clear()
      ..addAll(src.customBlocks.map((b) => b.clone()));
    if (!preserveSnapshots) {
      target.snapshots
        ..clear()
        ..addAll(src.snapshots.map((s) => s.clone()));
    }
  }
}

class SnapshotCommand extends CadCommand {
  @override
  final String description;
  final ProjectDocument before;
  ProjectDocument? after;

  SnapshotCommand({
    required this.before,
    this.after,
    this.description = 'Изменение плана',
  });

  @override
  void execute(ProjectDocument doc) {
    if (after != null) {
      LoadTemplateCommand.applySnapshot(doc, after!);
    }
  }

  @override
  void undo(ProjectDocument doc) {
    after ??= doc.clone();
    LoadTemplateCommand.applySnapshot(doc, before);
  }
}

class ClearProjectCommand extends CadCommand {
  ProjectDocument? _beforeState;

  @override
  String get description => 'Очистить проект';

  @override
  void execute(ProjectDocument doc) {
    _beforeState ??= doc.clone();
    doc.walls.clear();
    doc.zones.clear();
    doc.openings.clear();
    doc.objects.clear();
    doc.electricalItems.clear();
    doc.customDimensions.clear();
    doc.constructiveElements.clear();
    doc.engineeringItems.clear();
    doc.heatedFloorZones.clear();
    doc.cameraBookmarks.clear();
    doc.activeMoodboardId = null;
    doc.activeLightGroupIds.clear();
    doc.lightGroupFilterActive = false;
    doc.underlay = null;
  }

  @override
  void undo(ProjectDocument doc) {
    if (_beforeState != null) {
      LoadTemplateCommand.applySnapshot(doc, _beforeState!);
    }
  }
}

class BatchDeleteSelectionCommand extends CadCommand {
  final Set<String> wallIds;
  final Set<String> openingIds;
  final Set<String> objectIds;
  final Set<String> electricalIds;
  final Set<String> dimensionIds;
  final Set<String> constructiveIds;
  final Set<String> engineeringIds;
  final Set<String> heatedFloorIds;

  List<Wall>? _removedWalls;
  List<WallOpening>? _removedOpenings;
  List<InteriorObject>? _removedObjects;
  List<ElectricalItem>? _removedElectrical;
  List<CustomDimensionLine>? _removedDimensions;
  List<ConstructiveElement>? _removedConstructives;
  List<EngineeringItem>? _removedEngineering;
  List<HeatedFloorZone>? _removedHeatedFloors;
  List<RoomZone>? _beforeZones;

  BatchDeleteSelectionCommand({
    this.wallIds = const {},
    this.openingIds = const {},
    this.objectIds = const {},
    this.electricalIds = const {},
    this.dimensionIds = const {},
    this.constructiveIds = const {},
    this.engineeringIds = const {},
    this.heatedFloorIds = const {},
  });

  @override
  String get description => 'Удалить выделенные элементы';

  @override
  void execute(ProjectDocument doc) {
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();
    _removedWalls ??= doc.walls
        .where((w) => wallIds.contains(w.id))
        .map((w) => w.clone())
        .toList();
    _removedOpenings ??= doc.openings
        .where((o) => openingIds.contains(o.id))
        .map((o) => o.clone())
        .toList();
    _removedObjects ??= doc.objects
        .where((o) => objectIds.contains(o.id))
        .map((o) => o.clone())
        .toList();
    _removedElectrical ??= doc.electricalItems
        .where((e) => electricalIds.contains(e.id))
        .map((e) => e.clone())
        .toList();
    _removedDimensions ??= doc.customDimensions
        .where((d) => dimensionIds.contains(d.id))
        .map((d) => d.clone())
        .toList();
    _removedConstructives ??= doc.constructiveElements
        .where((c) => constructiveIds.contains(c.id))
        .map((c) => c.clone())
        .toList();
    _removedEngineering ??= doc.engineeringItems
        .where((e) => engineeringIds.contains(e.id))
        .map((e) => e.clone())
        .toList();
    _removedHeatedFloors ??= doc.heatedFloorZones
        .where((h) => heatedFloorIds.contains(h.id))
        .map((h) => h.clone())
        .toList();

    doc.walls.removeWhere((w) => wallIds.contains(w.id));
    doc.openings.removeWhere((o) => openingIds.contains(o.id));
    doc.objects.removeWhere((o) => objectIds.contains(o.id));
    doc.electricalItems.removeWhere((e) => electricalIds.contains(e.id));
    doc.customDimensions.removeWhere((d) => dimensionIds.contains(d.id));
    doc.constructiveElements
        .removeWhere((c) => constructiveIds.contains(c.id));
    doc.engineeringItems.removeWhere((e) => engineeringIds.contains(e.id));
    doc.heatedFloorZones.removeWhere((h) => heatedFloorIds.contains(h.id));

    if (wallIds.isNotEmpty || constructiveIds.isNotEmpty) {
      doc.rebuildAutoZones();
    }
  }

  @override
  void undo(ProjectDocument doc) {
    if (_removedWalls != null) {
      for (final w in _removedWalls!) {
        if (!doc.walls.any((e) => e.id == w.id)) doc.walls.add(w.clone());
      }
    }
    if (_removedOpenings != null) {
      for (final o in _removedOpenings!) {
        if (!doc.openings.any((e) => e.id == o.id)) doc.openings.add(o.clone());
      }
    }
    if (_removedObjects != null) {
      for (final o in _removedObjects!) {
        if (!doc.objects.any((e) => e.id == o.id)) doc.objects.add(o.clone());
      }
    }
    if (_removedElectrical != null) {
      for (final e in _removedElectrical!) {
        if (!doc.electricalItems.any((x) => x.id == e.id)) {
          doc.electricalItems.add(e.clone());
        }
      }
    }
    if (_removedDimensions != null) {
      for (final d in _removedDimensions!) {
        if (!doc.customDimensions.any((x) => x.id == d.id)) {
          doc.customDimensions.add(d.clone());
        }
      }
    }
    if (_removedConstructives != null) {
      for (final c in _removedConstructives!) {
        if (!doc.constructiveElements.any((x) => x.id == c.id)) {
          doc.constructiveElements.add(c.clone());
        }
      }
    }
    if (_removedEngineering != null) {
      for (final e in _removedEngineering!) {
        if (!doc.engineeringItems.any((x) => x.id == e.id)) {
          doc.engineeringItems.add(e.clone());
        }
      }
    }
    if (_removedHeatedFloors != null) {
      for (final h in _removedHeatedFloors!) {
        if (!doc.heatedFloorZones.any((x) => x.id == h.id)) {
          doc.heatedFloorZones.add(h.clone());
        }
      }
    }
    if (_beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }
}

class SetUnderlayCommand extends CadCommand {
  final UnderlayConfig? newUnderlay;
  @override
  final String? mergeKey;

  UnderlayConfig? _beforeUnderlay;
  bool _captured = false;

  SetUnderlayCommand(this.newUnderlay, {this.mergeKey});

  @override
  String get description =>
      newUnderlay == null ? 'Удалить подложку БТИ' : 'Обновить подложку БТИ';

  @override
  void execute(ProjectDocument doc) {
    if (!_captured) {
      _beforeUnderlay = doc.underlay?.clone();
      _captured = true;
    }
    doc.underlay = newUnderlay?.clone();
  }

  @override
  void undo(ProjectDocument doc) {
    if (!_captured) return;
    doc.underlay = _beforeUnderlay?.clone();
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! SetUnderlayCommand ||
        next.mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = SetUnderlayCommand(next.newUnderlay, mergeKey: mergeKey);
    merged._beforeUnderlay = _beforeUnderlay;
    merged._captured = _captured;
    return merged;
  }
}

class SetRenovationPhaseCommand extends CadCommand {
  final RenovationPhaseFilter newPhase;
  RenovationPhaseFilter? _beforePhase;
  List<RoomZone>? _beforeZones;

  SetRenovationPhaseCommand(this.newPhase);

  @override
  String get description => 'Переключить этап ремонта';

  @override
  void execute(ProjectDocument doc) {
    _beforePhase ??= doc.renovationPhaseFilter;
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();
    doc.renovationPhaseFilter = newPhase;
    doc.rebuildAutoZones();
  }

  @override
  void undo(ProjectDocument doc) {
    if (_beforePhase != null) {
      doc.renovationPhaseFilter = _beforePhase!;
    }
    if (_beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }
}

class ApplyMoodboardCommand extends CadCommand {
  final StyleMoodboard moodboard;
  final String? targetZoneId;
  ProjectDocument? _beforeState;

  ApplyMoodboardCommand(this.moodboard, {this.targetZoneId});

  @override
  String get description => 'Применить стиль «${moodboard.nameRu}»';

  @override
  void execute(ProjectDocument doc) {
    _beforeState ??= doc.clone();
    doc.activeMoodboardId = moodboard.id;

    final targetZones = targetZoneId == null
        ? doc.zones
        : doc.zones.where((z) => z.id == targetZoneId).toList();

    final boundaryIds = <String>{};
    for (final z in targetZones) {
      final lower = z.name.toLowerCase();
      final isWet = lower.contains('санузел') ||
          lower.contains('ванн') ||
          lower.contains('туалет') ||
          lower.contains('душ');
      z.textureId = isWet
          ? moodboard.wetZoneTileTextureId
          : moodboard.floorTextureId;
      z.colorArgb = moodboard.zoneColorArgb;
      boundaryIds.addAll(z.boundaryWallIds);
    }

    for (int i = 0; i < doc.walls.length; i++) {
      final w = doc.walls[i];
      if (targetZoneId != null &&
          boundaryIds.isNotEmpty &&
          !boundaryIds.contains(w.id)) {
        continue;
      }
      final tex = i == 0 ? moodboard.accentWallTextureId : moodboard.wallTextureId;
      w.textureSideA = tex;
      w.textureSideB = moodboard.wallTextureId;
    }

    if (targetZoneId == null) {
      for (final o in doc.objects) {
        o.textureId ??= moodboard.furnitureTextureId;
      }
    }
  }

  @override
  void undo(ProjectDocument doc) {
    if (_beforeState != null) {
      LoadTemplateCommand.applySnapshot(doc, _beforeState!);
    }
  }
}

class UpdateSunSettingsCommand extends CadCommand {
  final double? northAngleDeg;
  final double? sunTimeHours;
  @override
  final String? mergeKey;

  double? _beforeNorth;
  double? _beforeSun;

  UpdateSunSettingsCommand({
    this.northAngleDeg,
    this.sunTimeHours,
    this.mergeKey,
  });

  @override
  String get description => 'Настроить инсоляцию и север';

  @override
  void execute(ProjectDocument doc) {
    _beforeNorth ??= doc.northAngleDeg;
    _beforeSun ??= doc.sunTimeHours;
    if (northAngleDeg != null) {
      doc.northAngleDeg = northAngleDeg! % 360.0;
    }
    if (sunTimeHours != null) {
      doc.sunTimeHours = sunTimeHours!.clamp(7.0, 22.0);
    }
  }

  @override
  void undo(ProjectDocument doc) {
    if (_beforeNorth != null) doc.northAngleDeg = _beforeNorth!;
    if (_beforeSun != null) doc.sunTimeHours = _beforeSun!;
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! UpdateSunSettingsCommand ||
        mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = UpdateSunSettingsCommand(
      northAngleDeg: next.northAngleDeg ?? northAngleDeg,
      sunTimeHours: next.sunTimeHours ?? sunTimeHours,
      mergeKey: mergeKey,
    );
    merged._beforeNorth = _beforeNorth;
    merged._beforeSun = _beforeSun;
    return merged;
  }
}

class ManageCameraBookmarkCommand extends CadCommand {
  final CameraBookmark? addBookmark;
  final String? removeBookmarkId;
  List<CameraBookmark>? _beforeBookmarks;

  ManageCameraBookmarkCommand.add(CameraBookmark bookmark)
      : addBookmark = bookmark,
        removeBookmarkId = null;

  ManageCameraBookmarkCommand.remove(String id)
      : addBookmark = null,
        removeBookmarkId = id;

  @override
  String get description =>
      addBookmark != null ? 'Сохранить ракурс 3D' : 'Удалить ракурс 3D';

  @override
  void execute(ProjectDocument doc) {
    _beforeBookmarks ??= doc.cameraBookmarks.map((b) => b.clone()).toList();
    if (addBookmark != null) {
      doc.cameraBookmarks.removeWhere((b) => b.id == addBookmark!.id);
      doc.cameraBookmarks.add(addBookmark!.clone());
    } else if (removeBookmarkId != null) {
      doc.cameraBookmarks.removeWhere((b) => b.id == removeBookmarkId);
    }
  }

  @override
  void undo(ProjectDocument doc) {
    if (_beforeBookmarks != null) {
      doc.cameraBookmarks
        ..clear()
        ..addAll(_beforeBookmarks!.map((b) => b.clone()));
    }
  }
}

class ToggleLightGroupCommand extends CadCommand {
  final Set<String> targetKeys;
  final Set<String> allGroupKeys;

  Set<String>? _beforeActiveIds;
  bool? _beforeFilterActive;

  ToggleLightGroupCommand({
    String? groupKey,
    Set<String>? targetKeys,
    required this.allGroupKeys,
  }) : targetKeys = targetKeys ??
            (groupKey != null ? {groupKey} : const <String>{});

  @override
  String get description => 'Переключить группу света';

  @override
  void execute(ProjectDocument doc) {
    _beforeActiveIds ??= Set<String>.from(doc.activeLightGroupIds);
    _beforeFilterActive ??= doc.lightGroupFilterActive;

    if (!doc.lightGroupFilterActive) {
      doc.lightGroupFilterActive = true;
      doc.activeLightGroupIds
        ..clear()
        ..addAll(allGroupKeys);
    }
    if (targetKeys.isEmpty) return;
    final anyLit = targetKeys.any(doc.activeLightGroupIds.contains);
    if (anyLit) {
      doc.activeLightGroupIds.removeAll(targetKeys);
    } else {
      doc.activeLightGroupIds.addAll(targetKeys);
    }
  }

  @override
  void undo(ProjectDocument doc) {
    if (_beforeFilterActive != null) {
      doc.lightGroupFilterActive = _beforeFilterActive!;
    }
    if (_beforeActiveIds != null) {
      doc.activeLightGroupIds
        ..clear()
        ..addAll(_beforeActiveIds!);
    }
  }
}
