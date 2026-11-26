import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/topology_ops.dart';
import '../../core/geometry/vec2.dart';
import '../models/editor_enums.dart';
import '../models/electrical_item.dart';
import '../models/project_document.dart';
import '../models/room_zone.dart';
import '../models/wall.dart';
import '../models/wall_opening.dart';
import 'cad_command.dart';

class SplitWallCommand extends CadCommand {
  final String wallId;
  final WallSplitPlan plan;
  final String secondWallId;

  Wall? _originalWall;
  Wall? _secondWall;
  List<WallOpening>? _beforeOpenings;
  List<ElectricalItem>? _beforeElectrical;
  List<RoomZone>? _beforeZones;

  SplitWallCommand({
    required this.wallId,
    required this.plan,
    String? secondWallId,
  }) : secondWallId = secondWallId ?? Wall(Vec2.zero, Vec2.zero).id;

  @override
  String get description => 'Разделить стену';

  @override
  void execute(ProjectDocument doc) {
    final wall = doc.wallById(wallId);
    if (wall == null) return;

    _originalWall ??= wall.clone();
    _beforeOpenings ??= doc.openings.map((o) => o.clone()).toList();
    _beforeElectrical ??= doc.electricalItems.map((e) => e.clone()).toList();
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();

    final origEnd = wall.end;
    final second = Wall(
      plan.splitPoint,
      origEnd,
      id: secondWallId,
      thicknessCm: wall.thicknessCm,
      textureSideA: wall.textureSideA,
      textureSideB: wall.textureSideB,
      layersSideA: wall.layersSideA.map((l) => l.clone()).toList(),
      layersSideB: wall.layersSideB.map((l) => l.clone()).toList(),
      tileConfig: wall.tileConfig?.clone(),
      status: wall.status,
      bulgeFactor: plan.bulgeSecond,
    );
    _secondWall = second;

    wall.end = plan.splitPoint;
    wall.bulgeFactor = plan.bulgeFirst;

    if (!doc.walls.any((w) => w.id == second.id)) {
      doc.walls.add(second);
    }

    for (final m in plan.openingMigrations) {
      final op = doc.openings.where((o) => o.id == m.openingId).firstOrNull;
      if (op == null) continue;
      op.hostWallId = m.toSecond ? second.id : wall.id;
      op.tAlongWall = m.newT;
      op.position = m.newPos;
      op.rotation = m.newRot;
    }

    for (final m in plan.electricalMigrations) {
      final el =
          doc.electricalItems.where((e) => e.id == m.electricalId).firstOrNull;
      if (el == null) continue;
      el.hostWallId = m.toSecond ? second.id : wall.id;
      el.tAlongWall = m.newT;
      el.position = m.newPos;
      el.rotationDeg = m.newRotDeg;
    }

    doc.rebuildAutoZones();
  }

  @override
  void undo(ProjectDocument doc) {
    if (_originalWall == null) return;
    doc.walls.removeWhere((w) => w.id == secondWallId);
    final idx = doc.walls.indexWhere((w) => w.id == wallId);
    if (idx != -1) {
      doc.walls[idx] = _originalWall!.clone();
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
    if (_beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }

  Wall? get createdSecondWall => _secondWall;
}

class OffsetWallCommand extends CadCommand {
  final Wall newWall;
  List<RoomZone>? _beforeZones;

  OffsetWallCommand(this.newWall);

  @override
  String get description => 'Параллельное смещение стены';

  @override
  void execute(ProjectDocument doc) {
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();
    if (!doc.walls.any((w) => w.id == newWall.id)) {
      doc.walls.add(newWall);
    }
    doc.rebuildAutoZones();
  }

  @override
  void undo(ProjectDocument doc) {
    doc.walls.removeWhere((w) => w.id == newWall.id);
    if (_beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }
}

class ExtendTrimWallCommand extends CadCommand {
  final String wallId;
  final Vec2 newStart;
  final Vec2 newEnd;
  final bool isTrim;

  Wall? _beforeWall;
  List<WallOpening>? _beforeOpenings;
  List<ElectricalItem>? _beforeElectrical;
  List<RoomZone>? _beforeZones;

  ExtendTrimWallCommand({
    required this.wallId,
    required this.newStart,
    required this.newEnd,
    required this.isTrim,
  });

  @override
  String get description =>
      isTrim ? 'Обрезать стену до пересечения' : 'Удлинить стену до пересечения';

  @override
  void execute(ProjectDocument doc) {
    final wall = doc.wallById(wallId);
    if (wall == null) return;
    _beforeWall ??= wall.clone();
    _beforeOpenings ??= doc.openings.map((o) => o.clone()).toList();
    _beforeElectrical ??= doc.electricalItems.map((e) => e.clone()).toList();
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();

    wall.start = newStart;
    wall.end = newEnd;

    // Preserve world position of hosted openings & electrical items along updated wall.
    for (final op in doc.openings) {
      if (op.hostWallId == wall.id) {
        op.tAlongWall =
            SegmentOps.projectTOnSegment(op.position, wall.start, wall.end);
        op.reprojectFromWall(wall);
      }
    }
    for (final el in doc.electricalItems) {
      if (el.hostWallId == wall.id && el.type != ElectricalType.light) {
        el.tAlongWall =
            SegmentOps.projectTOnSegment(el.position, wall.start, wall.end);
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
    if (_beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }
}

class SwapWallSidesCommand extends CadCommand {
  final String wallId;
  Wall? _beforeWall;
  List<ElectricalItem>? _beforeElectrical;
  List<RoomZone>? _beforeZones;

  SwapWallSidesCommand(this.wallId);

  @override
  String get description => 'Отзеркалить стороны А/Б стены';

  @override
  void execute(ProjectDocument doc) {
    final wall = doc.wallById(wallId);
    if (wall == null) return;
    _beforeWall ??= wall.clone();
    _beforeElectrical ??= doc.electricalItems.map((e) => e.clone()).toList();
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();

    final tmpTex = wall.textureSideA;
    wall.textureSideA = wall.textureSideB;
    wall.textureSideB = tmpTex;

    final tmpLayers = wall.layersSideA;
    wall.layersSideA = wall.layersSideB;
    wall.layersSideB = tmpLayers;

    for (final el in doc.electricalItems) {
      if (el.hostWallId == wall.id && el.type != ElectricalType.light) {
        el.sideSign = el.sideSign >= 0 ? -1 : 1;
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
    if (_beforeElectrical != null) {
      doc.electricalItems
        ..clear()
        ..addAll(_beforeElectrical!.map((e) => e.clone()));
    }
    if (_beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }
}
