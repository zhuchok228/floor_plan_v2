import 'dart:math' as math;
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/vec2.dart';
import '../models/dimension_line.dart';
import '../models/editor_enums.dart';
import '../models/electrical_item.dart';
import '../models/project_document.dart';
import '../models/room_zone.dart';
import '../models/tile_layout_config.dart';
import '../models/wall.dart';
import '../models/wall_layer.dart';
import '../models/wall_opening.dart';
import 'cad_command.dart';

class AddWallCommand extends CadCommand {
  final Wall wall;
  List<RoomZone>? _beforeZones;

  AddWallCommand(this.wall);

  @override
  String get description => 'Добавить стену';

  @override
  void execute(ProjectDocument doc) {
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();
    if (!doc.walls.any((w) => w.id == wall.id)) {
      doc.walls.add(wall);
    }
    doc.rebuildAutoZones();
  }

  @override
  void undo(ProjectDocument doc) {
    doc.walls.removeWhere((w) => w.id == wall.id);
    if (_beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    } else {
      doc.rebuildAutoZones();
    }
  }
}

class AddRoomBoxCommand extends CadCommand {
  final List<Wall> roomWalls;
  List<RoomZone>? _beforeZones;

  AddRoomBoxCommand(this.roomWalls);

  factory AddRoomBoxCommand.fromInteriorRect(
    Rect2 rect, {
    double thicknessCm = 15.0,
  }) {
    final half = thicknessCm / 2.0;
    final left = rect.left - half;
    final right = rect.right + half;
    final top = rect.top - half;
    final bottom = rect.bottom + half;

    final tl = Vec2(left, top);
    final tr = Vec2(right, top);
    final br = Vec2(right, bottom);
    final bl = Vec2(left, bottom);

    return AddRoomBoxCommand([
      Wall(tl, tr, thicknessCm: thicknessCm),
      Wall(tr, br, thicknessCm: thicknessCm),
      Wall(br, bl, thicknessCm: thicknessCm),
      Wall(bl, tl, thicknessCm: thicknessCm),
    ]);
  }

  @override
  String get description => 'Добавить комнату';

  @override
  void execute(ProjectDocument doc) {
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();
    for (final rw in roomWalls) {
      if (!doc.walls.any((w) => w.id == rw.id)) {
        doc.walls.add(rw);
      }
    }
    doc.rebuildAutoZones();
  }

  @override
  void undo(ProjectDocument doc) {
    final ids = roomWalls.map((w) => w.id).toSet();
    doc.walls.removeWhere((w) => ids.contains(w.id));
    if (_beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    } else {
      doc.rebuildAutoZones();
    }
  }
}

class DeleteWallsCommand extends CadCommand {
  final Set<String> wallIds;
  List<Wall>? _removedWalls;
  List<RoomZone>? _beforeZones;

  DeleteWallsCommand(this.wallIds);

  @override
  String get description => 'Удалить стены';

  @override
  void execute(ProjectDocument doc) {
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();
    _removedWalls ??= doc.walls
        .where((w) => wallIds.contains(w.id))
        .map((w) => w.clone())
        .toList();
    doc.walls.removeWhere((w) => wallIds.contains(w.id));
    doc.rebuildAutoZones();
  }

  @override
  void undo(ProjectDocument doc) {
    if (_removedWalls != null) {
      for (final w in _removedWalls!) {
        if (!doc.walls.any((existing) => existing.id == w.id)) {
          doc.walls.add(w.clone());
        }
      }
    }
    if (_beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    } else {
      doc.rebuildAutoZones();
    }
  }
}

class UpdateWallPropertiesCommand extends CadCommand {
  final String wallId;
  final double? thicknessCm;
  final String? textureSideA;
  final bool updateTextureSideA;
  final String? textureSideB;
  final bool updateTextureSideB;
  final List<WallLayer>? layersSideA;
  final List<WallLayer>? layersSideB;
  final TileLayoutConfig? tileConfig;
  final bool updateTileConfig;
  final RenovationStatus? status;
  final double? bulgeFactor;
  @override
  final String? mergeKey;

  Wall? _beforeWall;
  List<RoomZone>? _beforeZones;

  UpdateWallPropertiesCommand({
    required this.wallId,
    this.thicknessCm,
    this.textureSideA,
    this.updateTextureSideA = false,
    this.textureSideB,
    this.updateTextureSideB = false,
    this.layersSideA,
    this.layersSideB,
    this.tileConfig,
    this.updateTileConfig = false,
    this.status,
    this.bulgeFactor,
    this.mergeKey,
  });

  @override
  String get description => 'Изменить параметры стены';

  @override
  void execute(ProjectDocument doc) {
    final wall = doc.wallById(wallId);
    if (wall == null) return;
    _beforeWall ??= wall.clone();
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();

    if (thicknessCm != null) wall.thicknessCm = thicknessCm!;
    if (updateTextureSideA) wall.textureSideA = textureSideA;
    if (updateTextureSideB) wall.textureSideB = textureSideB;
    if (layersSideA != null) {
      wall.layersSideA = layersSideA!.map((l) => l.clone()).toList();
    }
    if (layersSideB != null) {
      wall.layersSideB = layersSideB!.map((l) => l.clone()).toList();
    }
    if (updateTileConfig) wall.tileConfig = tileConfig?.clone();
    if (status != null) wall.status = status!;
    if (bulgeFactor != null) wall.bulgeFactor = bulgeFactor!;

    // Re-project hosted openings & electrical items when thickness/layers change
    for (final op in doc.openings) {
      if (op.hostWallId == wall.id) {
        op.reprojectFromWall(wall);
      }
    }
    for (final el in doc.electricalItems) {
      if (el.hostWallId == wall.id) {
        el.reprojectFromWall(wall);
      }
    }
    doc.rebuildAutoZones();
  }

  @override
  void undo(ProjectDocument doc) {
    if (_beforeWall == null) return;
    final idx = doc.walls.indexWhere((w) => w.id == wallId);
    if (idx != -1) {
      doc.walls[idx] = _beforeWall!.clone();
    }
    final restored = doc.wallById(wallId);
    if (restored != null) {
      for (final op in doc.openings) {
        if (op.hostWallId == restored.id) op.reprojectFromWall(restored);
      }
      for (final el in doc.electricalItems) {
        if (el.hostWallId == restored.id) el.reprojectFromWall(restored);
      }
    }
    if (_beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! UpdateWallPropertiesCommand ||
        next.wallId != wallId ||
        next.mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = UpdateWallPropertiesCommand(
      wallId: wallId,
      thicknessCm: next.thicknessCm ?? thicknessCm,
      textureSideA: next.updateTextureSideA ? next.textureSideA : textureSideA,
      updateTextureSideA: updateTextureSideA || next.updateTextureSideA,
      textureSideB: next.updateTextureSideB ? next.textureSideB : textureSideB,
      updateTextureSideB: updateTextureSideB || next.updateTextureSideB,
      layersSideA: next.layersSideA ?? layersSideA,
      layersSideB: next.layersSideB ?? layersSideB,
      tileConfig: next.updateTileConfig ? next.tileConfig : tileConfig,
      updateTileConfig: updateTileConfig || next.updateTileConfig,
      status: next.status ?? status,
      bulgeFactor: next.bulgeFactor ?? bulgeFactor,
      mergeKey: mergeKey,
    );
    merged._beforeWall = _beforeWall;
    merged._beforeZones = _beforeZones;
    return merged;
  }
}

typedef CornerHandle = ({String wallId, bool isStart});

class MoveCornerCommand extends CadCommand {
  static const double cornerToleranceCm = 5.0;

  final Vec2 oldCorner;
  final Vec2 newCorner;
  final List<CornerHandle>? explicitHandles;
  @override
  final String? mergeKey;

  List<CornerHandle>? _resolvedHandles;
  List<Wall>? _beforeWalls;
  List<WallOpening>? _beforeOpenings;
  List<ElectricalItem>? _beforeElectrical;
  List<CustomDimensionLine>? _beforeDimensions;
  List<RoomZone>? _beforeZones;

  MoveCornerCommand({
    required this.oldCorner,
    required this.newCorner,
    this.explicitHandles,
    this.mergeKey,
  });

  @override
  String get description => 'Переместить угол стены';

  @override
  bool get replayFromBeforeOnMerge => true;

  static List<CornerHandle> findHandlesAtCorner(
    ProjectDocument doc,
    Vec2 corner, {
    double toleranceCm = cornerToleranceCm,
  }) {
    final handles = <CornerHandle>[];
    for (final w in doc.walls) {
      if ((w.start - corner).length <= toleranceCm) {
        handles.add((wallId: w.id, isStart: true));
      }
      if ((w.end - corner).length <= toleranceCm) {
        handles.add((wallId: w.id, isStart: false));
      }
    }
    return handles;
  }

  @override
  void execute(ProjectDocument doc) {
    _beforeWalls ??= doc.walls.map((w) => w.clone()).toList();
    _beforeOpenings ??= doc.openings.map((o) => o.clone()).toList();
    _beforeElectrical ??= doc.electricalItems.map((e) => e.clone()).toList();
    _beforeDimensions ??= doc.customDimensions.map((d) => d.clone()).toList();
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();

    _resolvedHandles ??=
        explicitHandles ?? findHandlesAtCorner(doc, oldCorner);

    final affectedWallIds = _resolvedHandles!.map((h) => h.wallId).toSet();

    // Ensure hosted entities on affected walls have hostWallId/tAlongWall bound
    // against pre-move geometry before updating wall endpoints.
    final oldCornerPoints = <Vec2>[oldCorner];
    for (final handle in _resolvedHandles!) {
      final w = doc.wallById(handle.wallId);
      if (w == null) continue;
      oldCornerPoints.add(handle.isStart ? w.start : w.end);
      _bindHostedEntitiesBeforeMove(doc, w);
    }

    // Move wall endpoints
    for (final handle in _resolvedHandles!) {
      final w = doc.wallById(handle.wallId);
      if (w == null) continue;
      if (handle.isStart) {
        w.start = newCorner;
      } else {
        w.end = newCorner;
      }
    }

    // Re-project all hosted openings and electrical items on affected walls
    for (final wId in affectedWallIds) {
      final w = doc.wallById(wId);
      if (w == null) continue;
      for (final op in doc.openings) {
        if (op.hostWallId == wId) {
          op.reprojectFromWall(w);
        }
      }
      for (final el in doc.electricalItems) {
        if (el.hostWallId == wId) {
          el.reprojectFromWall(w);
        }
      }
    }

    // Update anchored CustomDimensionLines
    for (final dim in doc.customDimensions) {
      bool moved = false;
      for (final pt in oldCornerPoints) {
        if ((dim.start - pt).length <= cornerToleranceCm) {
          dim.start = newCorner;
          moved = true;
          break;
        }
      }
      if (!moved &&
          dim.hostWallId != null &&
          affectedWallIds.contains(dim.hostWallId) &&
          dim.startT != null) {
        final w = doc.wallById(dim.hostWallId!);
        if (w != null) dim.start = Vec2.lerp(w.start, w.end, dim.startT!);
      }

      bool movedEnd = false;
      for (final pt in oldCornerPoints) {
        if ((dim.end - pt).length <= cornerToleranceCm) {
          dim.end = newCorner;
          movedEnd = true;
          break;
        }
      }
      if (!movedEnd &&
          dim.hostWallId != null &&
          affectedWallIds.contains(dim.hostWallId) &&
          dim.endT != null) {
        final w = doc.wallById(dim.hostWallId!);
        if (w != null) dim.end = Vec2.lerp(w.start, w.end, dim.endT!);
      }
    }

    doc.rebuildAutoZones();
  }

  static void _bindHostedEntitiesBeforeMove(ProjectDocument doc, Wall w) {
    final wallVec = w.end - w.start;
    final wallLen = wallVec.length;
    if (wallLen < 1.0) return;
    final u = wallVec / wallLen;
    final norm = u.perp;

    for (final op in doc.openings) {
      if (op.hostWallId == w.id) {
        op.tAlongWall ??= SegmentOps.projectTOnSegment(op.position, w.start, w.end);
      } else if (op.hostWallId == null) {
        final dist = SegmentOps.distanceToSegment(op.position, w.start, w.end);
        if (dist <= w.totalEffectiveThicknessCm / 2.0 + 5.0) {
          op.hostWallId = w.id;
          op.tAlongWall = SegmentOps.projectTOnSegment(op.position, w.start, w.end);
        }
      }
    }

    for (final el in doc.electricalItems) {
      if (el.type == ElectricalType.light) continue;
      if (el.hostWallId == w.id) {
        el.tAlongWall ??= SegmentOps.projectTOnSegment(el.position, w.start, w.end);
      } else if (el.hostWallId == null) {
        final proj = SegmentOps.projectPointOnSegment(el.position, w.start, w.end);
        final dist = (el.position - proj).length;
        if (dist <= w.totalEffectiveThicknessCm / 2.0 + 14.0) {
          el.hostWallId = w.id;
          el.tAlongWall = SegmentOps.projectTOnSegment(el.position, w.start, w.end);
          el.sideSign = (el.position - proj).dot(norm) >= 0 ? 1 : -1;
        }
      }
    }
  }

  @override
  void undo(ProjectDocument doc) {
    if (_beforeWalls != null) {
      doc.walls
        ..clear()
        ..addAll(_beforeWalls!.map((w) => w.clone()));
    }
    if (_beforeOpenings != null) {
      doc.openings
        ..clear()
        ..addAll(_beforeOpenings!.map((o) => o.clone()));
    }
    if (_beforeElectrical != null) {
      doc.electricalItems
        ..clear()
        ..addAll(_beforeElectrical!.map((e) => e.clone()));
    }
    if (_beforeDimensions != null) {
      doc.customDimensions
        ..clear()
        ..addAll(_beforeDimensions!.map((d) => d.clone()));
    }
    if (_beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! MoveCornerCommand ||
        next.mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = MoveCornerCommand(
      oldCorner: oldCorner,
      newCorner: next.newCorner,
      explicitHandles: _resolvedHandles ?? next._resolvedHandles,
      mergeKey: mergeKey,
    );
    merged._resolvedHandles = _resolvedHandles ?? next._resolvedHandles;
    merged._beforeWalls = _beforeWalls;
    merged._beforeOpenings = _beforeOpenings;
    merged._beforeElectrical = _beforeElectrical;
    merged._beforeDimensions = _beforeDimensions;
    merged._beforeZones = _beforeZones;
    return merged;
  }
}

class ParametricResizeWallCommand extends CadCommand {
  final String wallId;
  final double deltaLenPx;
  final int mode; // -1 left, 0 symmetric, 1 right

  List<Wall>? _beforeWalls;
  List<WallOpening>? _beforeOpenings;
  List<ElectricalItem>? _beforeElectrical;
  List<CustomDimensionLine>? _beforeDimensions;
  List<RoomZone>? _beforeZones;

  ParametricResizeWallCommand({
    required this.wallId,
    required this.deltaLenPx,
    required this.mode,
  });

  @override
  String get description => 'Изменить длину стены';

  @override
  void execute(ProjectDocument doc) {
    if (deltaLenPx.abs() < 0.1) return;
    final wall = doc.wallById(wallId);
    if (wall == null) return;

    _beforeWalls ??= doc.walls.map((w) => w.clone()).toList();
    _beforeOpenings ??= doc.openings.map((o) => o.clone()).toList();
    _beforeElectrical ??= doc.electricalItems.map((e) => e.clone()).toList();
    _beforeDimensions ??= doc.customDimensions.map((d) => d.clone()).toList();
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();

    final wallVec = wall.end - wall.start;
    final wallLen = wallVec.length;
    if (wallLen < 1.0) return;
    final dir = wallVec / wallLen;

    final touchedWallIds = <String>{wall.id};
    final shiftedCornerPairs = <({Vec2 oldPt, Vec2 newPt})>[];

    // Pre-bind hosted openings and electrical items on all walls before shifting
    for (final w in doc.walls) {
      MoveCornerCommand._bindHostedEntitiesBeforeMove(doc, w);
    }

    void shiftEndpointAndConnected({
      required bool isStartPoint,
      required Vec2 shiftVec,
    }) {
      final oldPt = isStartPoint ? wall.start : wall.end;
      final newPt = oldPt + shiftVec;
      shiftedCornerPairs.add((oldPt: oldPt, newPt: newPt));

      final double snapThresh =
          math.max(12.0, wall.totalEffectiveThicknessCm * 1.2);

      final connected = doc.walls.where((w) {
        if (w.id == wall.id) return false;
        final dStart = (w.start - oldPt).length;
        final dEnd = (w.end - oldPt).length;
        if (dStart <= snapThresh || dEnd <= snapThresh) return true;
        final distToW = SegmentOps.distanceToSegment(oldPt, w.start, w.end);
        if (distToW <= 5.0) return true;
        return false;
      }).toList();

      for (final adj in connected) {
        final adjVec = adj.end - adj.start;
        final adjLen = adjVec.length;
        if (adjLen < 1.0) continue;
        final adjDir = adjVec / adjLen;
        final double dot = dir.dot(adjDir).abs();

        final bool adjStartMatches =
            (adj.start - oldPt).length <= (adj.end - oldPt).length;
        final Vec2 otherAdjEnd = adjStartMatches ? adj.end : adj.start;
        touchedWallIds.add(adj.id);

        if (dot < 0.35) {
          // Perpendicular wall: translate parallel by shiftVec
          shiftedCornerPairs.add((oldPt: adj.start, newPt: adj.start + shiftVec));
          shiftedCornerPairs.add((oldPt: adj.end, newPt: adj.end + shiftVec));
          adj.start += shiftVec;
          adj.end += shiftVec;

          for (final nextWall in doc.walls) {
            if (nextWall.id == adj.id || nextWall.id == wall.id) continue;
            final nextVec = nextWall.end - nextWall.start;
            final nextLen = nextVec.length;
            if (nextLen <= 1.0) continue;
            final nextDot = dir.dot(nextVec / nextLen).abs();
            if (nextDot <= 0.65) continue;

            if ((nextWall.start - otherAdjEnd).length <= snapThresh) {
              shiftedCornerPairs
                  .add((oldPt: nextWall.start, newPt: nextWall.start + shiftVec));
              nextWall.start += shiftVec;
              touchedWallIds.add(nextWall.id);
            } else if ((nextWall.end - otherAdjEnd).length <= snapThresh) {
              shiftedCornerPairs
                  .add((oldPt: nextWall.end, newPt: nextWall.end + shiftVec));
              nextWall.end += shiftVec;
              touchedWallIds.add(nextWall.id);
            }
          }
        } else {
          if (adjStartMatches) {
            adj.start = newPt;
          } else {
            adj.end = newPt;
          }
        }
      }

      if (isStartPoint) {
        wall.start = newPt;
      } else {
        wall.end = newPt;
      }
    }

    if (mode == 1) {
      shiftEndpointAndConnected(isStartPoint: false, shiftVec: dir * deltaLenPx);
    } else if (mode == -1) {
      shiftEndpointAndConnected(isStartPoint: true, shiftVec: -dir * deltaLenPx);
    } else {
      final halfDelta = deltaLenPx / 2.0;
      shiftEndpointAndConnected(isStartPoint: true, shiftVec: -dir * halfDelta);
      shiftEndpointAndConnected(isStartPoint: false, shiftVec: dir * halfDelta);
    }

    // Re-project ALL openings & electrical items on every touched wall
    for (final wId in touchedWallIds) {
      final w = doc.wallById(wId);
      if (w == null) continue;
      for (final op in doc.openings) {
        if (op.hostWallId == wId) {
          op.reprojectFromWall(w);
        }
      }
      for (final el in doc.electricalItems) {
        if (el.hostWallId == wId) {
          el.reprojectFromWall(w);
        }
      }
    }

    // Update anchored CustomDimensionLines
    for (final dim in doc.customDimensions) {
      bool movedStart = false;
      for (final pair in shiftedCornerPairs) {
        if ((dim.start - pair.oldPt).length <= 5.0) {
          dim.start = pair.newPt;
          movedStart = true;
          break;
        }
      }
      if (!movedStart &&
          dim.hostWallId != null &&
          touchedWallIds.contains(dim.hostWallId) &&
          dim.startT != null) {
        final w = doc.wallById(dim.hostWallId!);
        if (w != null) dim.start = Vec2.lerp(w.start, w.end, dim.startT!);
      }

      bool movedEnd = false;
      for (final pair in shiftedCornerPairs) {
        if ((dim.end - pair.oldPt).length <= 5.0) {
          dim.end = pair.newPt;
          movedEnd = true;
          break;
        }
      }
      if (!movedEnd &&
          dim.hostWallId != null &&
          touchedWallIds.contains(dim.hostWallId) &&
          dim.endT != null) {
        final w = doc.wallById(dim.hostWallId!);
        if (w != null) dim.end = Vec2.lerp(w.start, w.end, dim.endT!);
      }
    }

    doc.rebuildAutoZones();
  }

  @override
  void undo(ProjectDocument doc) {
    if (_beforeWalls != null) {
      doc.walls
        ..clear()
        ..addAll(_beforeWalls!.map((w) => w.clone()));
    }
    if (_beforeOpenings != null) {
      doc.openings
        ..clear()
        ..addAll(_beforeOpenings!.map((o) => o.clone()));
    }
    if (_beforeElectrical != null) {
      doc.electricalItems
        ..clear()
        ..addAll(_beforeElectrical!.map((e) => e.clone()));
    }
    if (_beforeDimensions != null) {
      doc.customDimensions
        ..clear()
        ..addAll(_beforeDimensions!.map((d) => d.clone()));
    }
    if (_beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }
}
