import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../domain/models/constructive_element.dart';
import '../domain/models/dimension_line.dart';
import '../domain/models/electrical_item.dart';
import '../domain/models/engineering_item.dart';
import '../domain/models/interior_object.dart';
import '../domain/models/project_document.dart';
import '../domain/models/room_zone.dart';
import '../domain/models/wall.dart';
import '../domain/models/wall_opening.dart';

enum SelectionEntityType {
  wall,
  opening,
  interiorObject,
  electrical,
  dimension,
  constructive,
  engineering,
  heatedFloor,
}

class SelectionStore extends ChangeNotifier {
  final Set<String> _selectedWallIds = {};
  final Set<String> _selectedOpeningIds = {};
  final Set<String> _selectedObjectIds = {};
  final Set<String> _selectedElectricalIds = {};
  final Set<String> _selectedDimensionIds = {};
  final Set<String> _selectedConstructiveIds = {};
  final Set<String> _selectedEngineeringIds = {};
  final Set<String> _selectedHeatedFloorIds = {};

  SelectionEntityType? _primaryType;
  String? _primaryId;
  int? _selectedWallSide;
  Rect? _marqueeRect;
  bool _isMarqueeLeftToRight = true;
  String? _editingBoundaryZoneId;
  int _version = 0;

  int get version => _version;
  Set<String> get selectedWallIds => Set.unmodifiable(_selectedWallIds);
  Set<String> get selectedOpeningIds => Set.unmodifiable(_selectedOpeningIds);
  Set<String> get selectedObjectIds => Set.unmodifiable(_selectedObjectIds);
  Set<String> get selectedElectricalIds =>
      Set.unmodifiable(_selectedElectricalIds);
  Set<String> get selectedDimensionIds =>
      Set.unmodifiable(_selectedDimensionIds);
  Set<String> get selectedConstructiveIds =>
      Set.unmodifiable(_selectedConstructiveIds);
  Set<String> get selectedEngineeringIds =>
      Set.unmodifiable(_selectedEngineeringIds);
  Set<String> get selectedHeatedFloorIds =>
      Set.unmodifiable(_selectedHeatedFloorIds);

  SelectionEntityType? get primaryType => _primaryType;
  String? get primaryId => _primaryId;
  int? get selectedWallSide => _selectedWallSide;
  Rect? get marqueeRect => _marqueeRect;
  bool get isMarqueeLeftToRight => _isMarqueeLeftToRight;
  String? get editingBoundaryZoneId => _editingBoundaryZoneId;

  String? get primaryWallId =>
      _primaryType == SelectionEntityType.wall ? _primaryId : null;
  String? get primaryOpeningId =>
      _primaryType == SelectionEntityType.opening ? _primaryId : null;
  String? get primaryObjectId =>
      _primaryType == SelectionEntityType.interiorObject ? _primaryId : null;
  String? get primaryElectricalId =>
      _primaryType == SelectionEntityType.electrical ? _primaryId : null;
  String? get primaryDimensionId =>
      _primaryType == SelectionEntityType.dimension ? _primaryId : null;
  String? get primaryConstructiveId =>
      _primaryType == SelectionEntityType.constructive ? _primaryId : null;
  String? get primaryEngineeringId =>
      _primaryType == SelectionEntityType.engineering ? _primaryId : null;
  String? get primaryHeatedFloorId =>
      _primaryType == SelectionEntityType.heatedFloor ? _primaryId : null;

  int get totalMultiSelectedCount =>
      _selectedWallIds.length +
      _selectedOpeningIds.length +
      _selectedObjectIds.length +
      _selectedElectricalIds.length +
      _selectedDimensionIds.length +
      _selectedConstructiveIds.length +
      _selectedEngineeringIds.length +
      _selectedHeatedFloorIds.length;

  bool get hasAnySelection =>
      _primaryId != null ||
      totalMultiSelectedCount > 0 ||
      _editingBoundaryZoneId != null;

  Wall? resolvePrimaryWall(ProjectDocument doc) {
    final id = primaryWallId;
    if (id == null) return null;
    return doc.wallById(id);
  }

  WallOpening? resolvePrimaryOpening(ProjectDocument doc) {
    final id = primaryOpeningId;
    if (id == null) return null;
    for (final op in doc.openings) {
      if (op.id == id) return op;
    }
    return null;
  }

  InteriorObject? resolvePrimaryObject(ProjectDocument doc) {
    final id = primaryObjectId;
    if (id == null) return null;
    for (final obj in doc.objects) {
      if (obj.id == id) return obj;
    }
    return null;
  }

  ElectricalItem? resolvePrimaryElectrical(ProjectDocument doc) {
    final id = primaryElectricalId;
    if (id == null) return null;
    for (final item in doc.electricalItems) {
      if (item.id == id) return item;
    }
    return null;
  }

  CustomDimensionLine? resolvePrimaryDimension(ProjectDocument doc) {
    final id = primaryDimensionId;
    if (id == null) return null;
    for (final dim in doc.customDimensions) {
      if (dim.id == id) return dim;
    }
    return null;
  }

  ConstructiveElement? resolvePrimaryConstructive(ProjectDocument doc) {
    final id = primaryConstructiveId;
    if (id == null) return null;
    return doc.constructiveById(id);
  }

  EngineeringItem? resolvePrimaryEngineering(ProjectDocument doc) {
    final id = primaryEngineeringId;
    if (id == null) return null;
    for (final e in doc.engineeringItems) {
      if (e.id == id) return e;
    }
    return null;
  }

  HeatedFloorZone? resolvePrimaryHeatedFloor(ProjectDocument doc) {
    final id = primaryHeatedFloorId;
    if (id == null) return null;
    for (final hf in doc.heatedFloorZones) {
      if (hf.id == id) return hf;
    }
    return null;
  }

  RoomZone? resolveEditingBoundaryZone(ProjectDocument doc) {
    final id = _editingBoundaryZoneId;
    if (id == null) return null;
    for (final z in doc.zones) {
      if (z.id == id) return z;
    }
    return null;
  }

  Set<Wall> resolveSelectedWalls(ProjectDocument doc) =>
      doc.walls.where((w) => _selectedWallIds.contains(w.id)).toSet();

  Set<WallOpening> resolveSelectedOpenings(ProjectDocument doc) =>
      doc.openings.where((o) => _selectedOpeningIds.contains(o.id)).toSet();

  Set<InteriorObject> resolveSelectedObjects(ProjectDocument doc) =>
      doc.objects.where((o) => _selectedObjectIds.contains(o.id)).toSet();

  Set<ElectricalItem> resolveSelectedElectrical(ProjectDocument doc) =>
      doc.electricalItems
          .where((e) => _selectedElectricalIds.contains(e.id))
          .toSet();

  Set<CustomDimensionLine> resolveSelectedDimensions(ProjectDocument doc) =>
      doc.customDimensions
          .where((d) => _selectedDimensionIds.contains(d.id))
          .toSet();

  Set<ConstructiveElement> resolveSelectedConstructives(ProjectDocument doc) =>
      doc.constructiveElements
          .where((c) => _selectedConstructiveIds.contains(c.id))
          .toSet();

  Set<EngineeringItem> resolveSelectedEngineering(ProjectDocument doc) =>
      doc.engineeringItems
          .where((e) => _selectedEngineeringIds.contains(e.id))
          .toSet();

  Set<HeatedFloorZone> resolveSelectedHeatedFloors(ProjectDocument doc) =>
      doc.heatedFloorZones
          .where((hf) => _selectedHeatedFloorIds.contains(hf.id))
          .toSet();

  void selectSingle(
    SelectionEntityType type,
    String id, {
    int? wallSide,
    bool keepBoundaryZone = false,
    bool addToSet = true,
  }) {
    _clearSetsOnly();
    _primaryType = type;
    _primaryId = id;
    _selectedWallSide = type == SelectionEntityType.wall ? (wallSide ?? 1) : null;
    if (!keepBoundaryZone) {
      _editingBoundaryZoneId = null;
    }
    if (addToSet) {
      switch (type) {
        case SelectionEntityType.wall:
          _selectedWallIds.add(id);
          break;
        case SelectionEntityType.opening:
          _selectedOpeningIds.add(id);
          break;
        case SelectionEntityType.interiorObject:
          _selectedObjectIds.add(id);
          break;
        case SelectionEntityType.electrical:
          _selectedElectricalIds.add(id);
          break;
        case SelectionEntityType.dimension:
          _selectedDimensionIds.add(id);
          break;
        case SelectionEntityType.constructive:
          _selectedConstructiveIds.add(id);
          break;
        case SelectionEntityType.engineering:
          _selectedEngineeringIds.add(id);
          break;
        case SelectionEntityType.heatedFloor:
          _selectedHeatedFloorIds.add(id);
          break;
      }
    }
    _version++;
    notifyListeners();
  }

  void setMultiSelection({
    Set<String> wallIds = const {},
    Set<String> openingIds = const {},
    Set<String> objectIds = const {},
    Set<String> electricalIds = const {},
    Set<String> dimensionIds = const {},
    Set<String> constructiveIds = const {},
    Set<String> engineeringIds = const {},
    Set<String> heatedFloorIds = const {},
    bool keepBoundaryZone = true,
    bool append = false,
  }) {
    if (!append) {
      _clearSetsOnly();
    }
    _selectedWallIds.addAll(wallIds);
    _selectedOpeningIds.addAll(openingIds);
    _selectedObjectIds.addAll(objectIds);
    _selectedElectricalIds.addAll(electricalIds);
    _selectedDimensionIds.addAll(dimensionIds);
    _selectedConstructiveIds.addAll(constructiveIds);
    _selectedEngineeringIds.addAll(engineeringIds);
    _selectedHeatedFloorIds.addAll(heatedFloorIds);

    if (!keepBoundaryZone) {
      _editingBoundaryZoneId = null;
    }

    _syncPrimaryFromSets();
    _version++;
    notifyListeners();
  }

  void _syncPrimaryFromSets() {
    _primaryType = null;
    _primaryId = null;
    _selectedWallSide = null;
    if (totalMultiSelectedCount != 1) return;
    if (_selectedObjectIds.length == 1) {
      _primaryType = SelectionEntityType.interiorObject;
      _primaryId = _selectedObjectIds.first;
    } else if (_selectedDimensionIds.length == 1) {
      _primaryType = SelectionEntityType.dimension;
      _primaryId = _selectedDimensionIds.first;
    } else if (_selectedElectricalIds.length == 1) {
      _primaryType = SelectionEntityType.electrical;
      _primaryId = _selectedElectricalIds.first;
    } else if (_selectedEngineeringIds.length == 1) {
      _primaryType = SelectionEntityType.engineering;
      _primaryId = _selectedEngineeringIds.first;
    } else if (_selectedHeatedFloorIds.length == 1) {
      _primaryType = SelectionEntityType.heatedFloor;
      _primaryId = _selectedHeatedFloorIds.first;
    } else if (_selectedWallIds.length == 1) {
      _primaryType = SelectionEntityType.wall;
      _primaryId = _selectedWallIds.first;
      _selectedWallSide = 1;
    } else if (_selectedOpeningIds.length == 1) {
      _primaryType = SelectionEntityType.opening;
      _primaryId = _selectedOpeningIds.first;
    } else if (_selectedConstructiveIds.length == 1) {
      _primaryType = SelectionEntityType.constructive;
      _primaryId = _selectedConstructiveIds.first;
    }
  }

  void updateMarquee(Rect? rect, {bool leftToRight = true}) {
    if (_marqueeRect == rect && _isMarqueeLeftToRight == leftToRight) return;
    _marqueeRect = rect;
    _isMarqueeLeftToRight = leftToRight;
    _version++;
    notifyListeners();
  }

  void setSelectedWallSide(int? side) {
    if (_selectedWallSide == side) return;
    _selectedWallSide = side;
    _version++;
    notifyListeners();
  }

  void setEditingBoundaryZoneId(String? zoneId) {
    if (_editingBoundaryZoneId == zoneId) return;
    _editingBoundaryZoneId = zoneId;
    _version++;
    notifyListeners();
  }

  void clearAll({bool keepBoundaryZone = false}) {
    final hadState = hasAnySelection || _marqueeRect != null;
    _clearSetsOnly();
    _primaryType = null;
    _primaryId = null;
    _selectedWallSide = null;
    _marqueeRect = null;
    if (!keepBoundaryZone) {
      _editingBoundaryZoneId = null;
    }
    if (hadState) {
      _version++;
      notifyListeners();
    }
  }

  void pruneMissing(ProjectDocument doc) {
    final wallSet = doc.walls.map((w) => w.id).toSet();
    final opSet = doc.openings.map((o) => o.id).toSet();
    final objSet = doc.objects.map((o) => o.id).toSet();
    final elSet = doc.electricalItems.map((e) => e.id).toSet();
    final dimSet = doc.customDimensions.map((d) => d.id).toSet();
    final consSet = doc.constructiveElements.map((c) => c.id).toSet();
    final engSet = doc.engineeringItems.map((e) => e.id).toSet();
    final hfSet = doc.heatedFloorZones.map((h) => h.id).toSet();
    final zoneSet = doc.zones.map((z) => z.id).toSet();

    bool changed = false;
    final prevCounts = (
      _selectedWallIds.length,
      _selectedOpeningIds.length,
      _selectedObjectIds.length,
      _selectedElectricalIds.length,
      _selectedDimensionIds.length,
      _selectedConstructiveIds.length,
      _selectedEngineeringIds.length,
      _selectedHeatedFloorIds.length,
    );

    _selectedWallIds.retainAll(wallSet);
    _selectedOpeningIds.retainAll(opSet);
    _selectedObjectIds.retainAll(objSet);
    _selectedElectricalIds.retainAll(elSet);
    _selectedDimensionIds.retainAll(dimSet);
    _selectedConstructiveIds.retainAll(consSet);
    _selectedEngineeringIds.retainAll(engSet);
    _selectedHeatedFloorIds.retainAll(hfSet);

    if (prevCounts !=
        (
          _selectedWallIds.length,
          _selectedOpeningIds.length,
          _selectedObjectIds.length,
          _selectedElectricalIds.length,
          _selectedDimensionIds.length,
          _selectedConstructiveIds.length,
          _selectedEngineeringIds.length,
          _selectedHeatedFloorIds.length,
        )) {
      changed = true;
    }

    if (_primaryType != null && _primaryId != null) {
      final exists = switch (_primaryType!) {
        SelectionEntityType.wall => wallSet.contains(_primaryId),
        SelectionEntityType.opening => opSet.contains(_primaryId),
        SelectionEntityType.interiorObject => objSet.contains(_primaryId),
        SelectionEntityType.electrical => elSet.contains(_primaryId),
        SelectionEntityType.dimension => dimSet.contains(_primaryId),
        SelectionEntityType.constructive => consSet.contains(_primaryId),
        SelectionEntityType.engineering => engSet.contains(_primaryId),
        SelectionEntityType.heatedFloor => hfSet.contains(_primaryId),
      };
      if (!exists) {
        _primaryType = null;
        _primaryId = null;
        _selectedWallSide = null;
        changed = true;
      }
    }

    if (_editingBoundaryZoneId != null &&
        !zoneSet.contains(_editingBoundaryZoneId)) {
      _editingBoundaryZoneId = null;
      changed = true;
    }

    if (changed) {
      _version++;
      notifyListeners();
    }
  }

  void _clearSetsOnly() {
    _selectedWallIds.clear();
    _selectedOpeningIds.clear();
    _selectedObjectIds.clear();
    _selectedElectricalIds.clear();
    _selectedDimensionIds.clear();
    _selectedConstructiveIds.clear();
    _selectedEngineeringIds.clear();
    _selectedHeatedFloorIds.clear();
  }
}
