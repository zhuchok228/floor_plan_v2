import 'dart:io' as io;
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;

import '../../app/app_controller.dart';
import '../../app/selection_store.dart';
import '../../app/ui_chrome_store.dart';
import '../../app/viewport_store.dart';
import '../../core/geometry/electrical_snap.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/snapping_engine.dart';
import '../../core/geometry/topology_ops.dart';
import '../../core/geometry/vec2.dart';
import '../../core/units/unit_formatter.dart';
import '../../domain/commands/cad_command.dart';
import '../../domain/commands/constructive_commands.dart';
import '../../domain/commands/document_commands.dart';
import '../../domain/commands/electrical_commands.dart';
import '../../domain/commands/engineering_commands.dart';
import '../../domain/commands/opening_commands.dart';
import '../../domain/commands/topology_commands.dart';
import '../../domain/commands/wall_commands.dart';
import '../../domain/models/constructive_element.dart';
import '../../domain/models/dimension_line.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/electrical_item.dart';
import '../../domain/models/engineering_item.dart';
import '../../domain/models/interior_object.dart';
import '../../domain/models/project_document.dart';
import '../../domain/models/room_zone.dart';
import '../../domain/models/wall.dart';
import '../../domain/models/wall_opening.dart';
import '../../features/engineering/engineering_calculator.dart';
import 'auto_pan_controller.dart';
import 'cad_2d_painter.dart';
import 'selection_hit_tester.dart';

class _DragSnapshotCommand extends CadCommand {
  @override
  final String description;
  final ProjectDocument before;
  ProjectDocument? after;

  _DragSnapshotCommand({
    required this.before,
    this.description = 'Перемещение элемента',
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

class Cad2DCanvas extends StatefulWidget {
  final AppController controller;
  final Cad2DRenderCache? renderCache;
  final void Function(int wallIndex)? onOpenQuickWallDimDialog;
  final void Function(int openingIndex)? onOpenOpeningDialog;
  final void Function(Offset worldPos)? onOpenCreateDoorDialog;
  final void Function(Offset worldPos)? onOpenCreateWindowDialog;
  final void Function(int objectIndex)? onOpenObjectDialog;
  final void Function(ElectricalItem item)? onOpenElectricalDialog;
  final void Function(ElectricalItem item)? onOpenQuickElectricalDistDialog;
  final void Function(
    ElectricalItem item,
    ({Wall wall, Offset proj, double distCm}) wallInfo,
  )? onOpenQuickLightDistDialog;
  final void Function(int zoneIndex)? onOpenZoneDialog;
  final void Function(ConstructiveElement element)? onOpenConstructiveDialog;
  final void Function(Offset globalPos, Offset worldPos, CadTapHitResult hit)?
      onShowContextMenu;
  final void Function(double worldDistCm)? onCompleteUnderlayCalibration;
  final void Function(String message)? onShowMessage;
  final void Function(Wall wall)? onOpenFreeformWallLengthDialog;

  const Cad2DCanvas({
    super.key,
    required this.controller,
    this.renderCache,
    this.onOpenQuickWallDimDialog,
    this.onOpenFreeformWallLengthDialog,
    this.onOpenOpeningDialog,
    this.onOpenCreateDoorDialog,
    this.onOpenCreateWindowDialog,
    this.onOpenObjectDialog,
    this.onOpenElectricalDialog,
    this.onOpenQuickElectricalDistDialog,
    this.onOpenQuickLightDistDialog,
    this.onOpenZoneDialog,
    this.onOpenConstructiveDialog,
    this.onShowContextMenu,
    this.onCompleteUnderlayCalibration,
    this.onShowMessage,
  });

  @override
  State<Cad2DCanvas> createState() => _Cad2DCanvasState();
}

class _Cad2DCanvasState extends State<Cad2DCanvas> {
  late final Cad2DRenderCache _ownedRenderCache;
  Cad2DRenderCache get _renderCache => widget.renderCache ?? _ownedRenderCache;

  final AutoPanController _autoPan = AutoPanController();

  int _activePointers = 0;
  bool _isMiddleMousePanning = false;
  bool _secondaryDownCancelledPreview = false;
  bool _isCurrentPointerTouch = false;
  bool _hasDraggedDuringCurrentGesture = false;
  bool _wasTwoFingerGesture = false;

  bool get _isMobileTouch {
    if (!_isCurrentPointerTouch) return false;
    bool isTest = false;
    assert(() {
      if (!kIsWeb) {
        isTest = io.Platform.environment.containsKey('FLUTTER_TEST');
      }
      return true;
    }());
    if (isTest) return false;

    return defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
  }
  Offset? _lastMiddleMousePos;
  double _baseScale = 1.0;
  Offset _baseFocalPoint = Offset.zero;
  Offset _baseCanvasOffset = Offset.zero;
  Offset? _pointerDownWorldPos;

  Offset? _draggedCornerOriginal;
  Offset? _draggedCornerInitialOriginWorld;
  List<CornerHandle> _draggedCornerHandles = [];
  String? _activeCornerMergeKey;
  WallOpening? _draggedOpening;
  InteriorObject? _draggedObject;
  Offset? _draggedObjectStartWorld;
  ConstructiveElement? _draggedConstructive;
  ElectricalItem? _draggedElectricalItem;
  EngineeringItem? _draggedEngineeringItem;
  Offset? _draggedEngineeringLastWorld;
  RoomZone? _draggedZone;
  int? _draggedZoneVertexIndex;
  Offset? _selectionMarqueeStart;
  Offset? _underlayDragStartWorld;
  Vec2? _underlayInitialOffset;

  @override
  void initState() {
    super.initState();
    _ownedRenderCache = Cad2DRenderCache();
  }

  @override
  void dispose() {
    _autoPan.dispose();
    if (widget.renderCache == null) {
      _ownedRenderCache.dispose();
    }
    super.dispose();
  }

  Offset _snapPoint(
    Offset rawWorldPoint, {
    Offset? referenceStart,
    Offset? ignorePoint,
    Set<String> ignoreWallIds = const {},
    bool allowOrtho = true,
    bool allowWallFaces = false,
    bool preferWallFaces = false,
  }) {
    final doc = widget.controller.docStore.document;
    final vp = widget.controller.viewportStore;
    final phaseFilter = widget.controller.uiStore.renovationPhaseFilter;
    final visibleWalls = doc.walls
        .where((w) => isStatusVisibleInPhase(w.status, phaseFilter))
        .map((w) => w.toGeo())
        .toList();
    final visibleOpenings = doc.openings
        .where((o) {
          if (!isStatusVisibleInPhase(o.status, phaseFilter)) return false;
          final hw = doc.resolveOpeningHostWall(o);
          if (hw != null && !isStatusVisibleInPhase(hw.status, phaseFilter)) {
            return false;
          }
          return true;
        })
        .map((o) => o.toGeo())
        .toList();
    final res = SnappingEngine.snapPoint(
      Vec2(rawWorldPoint.dx, rawWorldPoint.dy),
      config: doc.snapSettings.toConfig(),
      canvasScale: vp.canvasScale,
      walls: visibleWalls,
      openings: visibleOpenings,
      electrical: doc.electricalItems.map((e) => e.toGeo()).toList(),
      showElectrical: doc.layerSettings.showElectricalLayer,
      referenceStart:
          referenceStart != null ? Vec2(referenceStart.dx, referenceStart.dy) : null,
      ignorePoint:
          ignorePoint != null ? Vec2(ignorePoint.dx, ignorePoint.dy) : null,
      ignoreWallIds: ignoreWallIds,
      allowOrtho: allowOrtho,
      allowWallFaces: allowWallFaces,
      preferWallFaces: preferWallFaces,
    );
    vp.setSnapFeedback(
      highlight: res.highlight != null
          ? Offset(res.highlight!.x, res.highlight!.y)
          : null,
      guides: res.guides,
    );
    return Offset(res.point.x, res.point.y);
  }

  void _snapOpeningToNearestWall(WallOpening opening, Offset rawWorldPos) {
    final doc = widget.controller.docStore.document;
    final vp = widget.controller.viewportStore;
    final double snapDistance = 35.0 / vp.canvasScale;
    Wall? bestWall;
    Vec2? bestProj;
    double minDist = snapDistance;
    final rawVec = Vec2(rawWorldPos.dx, rawWorldPos.dy);
    final phaseFilter = widget.controller.uiStore.renovationPhaseFilter;

    for (final wall in doc.walls) {
      if (!isStatusVisibleInPhase(wall.status, phaseFilter)) continue;
      final proj = SegmentOps.projectPointOnSegment(rawVec, wall.start, wall.end);
      final dist = (rawVec - proj).length;
      if (dist < minDist) {
        minDist = dist;
        bestWall = wall;
        bestProj = proj;
      }
    }

    if (bestWall != null && bestProj != null) {
      opening.hostWallId = bestWall.id;
      opening.tAlongWall = SegmentOps.projectTOnSegment(
        bestProj,
        bestWall.start,
        bestWall.end,
      );
      opening.position = bestProj;
      final dir = bestWall.end - bestWall.start;
      opening.rotation = math.atan2(dir.y, dir.x);
      opening.depthCm = bestWall.thicknessCm;
    } else {
      opening.hostWallId = null;
      opening.tAlongWall = null;
      if (doc.snapSettings.snapToGrid) {
        final step = doc.snapSettings.gridStepCm;
        opening.position = Vec2(
          (rawWorldPos.dx / step).round() * step,
          (rawWorldPos.dy / step).round() * step,
        );
      } else {
        opening.position = rawVec;
      }
    }
  }

  void _moveConnectedCorner(Offset oldCorner, Offset newCorner) {
    final docStore = widget.controller.docStore;
    final handles = _draggedCornerHandles.isNotEmpty
        ? _draggedCornerHandles
        : MoveCornerCommand.findHandlesAtCorner(
            docStore.document,
            Vec2(oldCorner.dx, oldCorner.dy),
          );
    if (handles.isEmpty) return;
    docStore.execute(
      MoveCornerCommand(
        oldCorner: Vec2(oldCorner.dx, oldCorner.dy),
        newCorner: Vec2(newCorner.dx, newCorner.dy),
        explicitHandles: handles,
        mergeKey: _activeCornerMergeKey ?? 'move_corner_drag',
      ),
      deferAutosave: true,
    );
  }

  void _finishDrawingShape() {
    final vp = widget.controller.viewportStore;
    final ui = widget.controller.uiStore;
    final docStore = widget.controller.docStore;
    final doc = docStore.document;

    if (vp.previewStart == null || vp.previewEnd == null) return;
    final start = vp.previewStart!;
    final end = vp.previewEnd!;

    if (ui.selectedTool == EditorTool.drawWall) {
      if ((end - start).distance >= 5.0) {
        final newWall = Wall(
          Vec2(start.dx, start.dy),
          Vec2(end.dx, end.dy),
          thicknessCm: ui.currentThicknessCm,
        );
        docStore.execute(AddWallCommand(newWall));

        final newEndVec = Vec2(end.dx, end.dy);
        final bool closedLoop = doc.walls.any(
          (w) =>
              w.id != newWall.id &&
              ((w.start - newEndVec).length < 8.0 ||
                  (w.end - newEndVec).length < 8.0),
        );
        vp.clearPreviews();
        if (closedLoop) {
          ui.setSelectedTool(EditorTool.overview);
        }
      }
    } else if (ui.pendingEngineeringPreset != null) {
      final p = ui.pendingEngineeringPreset!;
      final isPipe = p.kind == EngineeringKind.pipeCold ||
          p.kind == EngineeringKind.pipeHot ||
          p.kind == EngineeringKind.pipeDrain50 ||
          p.kind == EngineeringKind.acDrainLine;
      if (isPipe && (end - start).distance >= 5.0) {
        final newItem = EngineeringItem(
          system: p.system,
          kind: p.kind,
          name: p.name,
          position: Vec2(start.dx, start.dy),
          endPosition: Vec2(end.dx, end.dy),
          diameterMm: p.diameterMm,
          slopeCmPerM: p.kind == EngineeringKind.pipeDrain50 ? 2.5 : 0.0,
          powerWatts: p.powerWatts,
        );
        docStore.execute(AddEngineeringItemCommand(newItem));
        widget.controller.selectionStore.selectSingle(
          SelectionEntityType.engineering,
          newItem.id,
        );
        vp.clearPreviews();
        return;
      }
    } else if (ui.selectedTool == EditorTool.drawDimension) {
      if ((end - start).distance >= 5.0) {
        docStore.execute(
          AddDimensionCommand(
            CustomDimensionLine(
              Vec2(start.dx, start.dy),
              Vec2(end.dx, end.dy),
            ),
          ),
        );
      }
    } else if (ui.selectedTool == EditorTool.drawRoomBox) {
      final rect = Rect.fromPoints(start, end);
      if (rect.width >= 20 && rect.height >= 20) {
        docStore.execute(
          AddRoomBoxCommand.fromInteriorRect(
            Rect2(rect.left, rect.top, rect.right, rect.bottom),
            thicknessCm: ui.currentThicknessCm,
          ),
        );
      }
    } else if (ui.selectedTool == EditorTool.drawHeatedFloorZone) {
      final rect = Rect.fromPoints(start, end);
      if (rect.width >= 30 && rect.height >= 30) {
        final poly = [
          Vec2(rect.left, rect.top),
          Vec2(rect.right, rect.top),
          Vec2(rect.right, rect.bottom),
          Vec2(rect.left, rect.bottom),
        ];
        final hf = EngineeringCalculator.buildCustomHeatedFloorZone(
          polygon: poly,
          name: 'Зона ТП ${doc.heatedFloorZones.length + 1}',
          objects: doc.objects,
        );
        docStore.execute(AddHeatedFloorZoneCommand(hf));
        widget.controller.selectionStore.selectSingle(
          SelectionEntityType.heatedFloor,
          hf.id,
        );
        ui.setSelectedTool(EditorTool.overview);
        vp.clearPreviews();
        widget.onShowMessage?.call(
          'Зона ТП: ${hf.activeAreaSqM.toStringAsFixed(1)} м² (${hf.pipeLengthM.toStringAsFixed(0)} м, ${hf.loopCount} конт.)',
        );
      }
    }
  }

  void _handleAutoPanTick(Offset screenPos, Offset delta) {
    final vp = widget.controller.viewportStore;
    final ui = widget.controller.uiStore;
    final docStore = widget.controller.docStore;

    vp.pan2DBy(delta);
    final worldPos = vp.screenToWorld(screenPos);

    if (_draggedZone != null && _draggedZoneVertexIndex != null) {
      final snapped = _snapPoint(
        worldPos,
        allowOrtho: false,
        allowWallFaces: false,
      );
      _draggedZone!.polygon[_draggedZoneVertexIndex!] =
          Vec2(snapped.dx, snapped.dy);
      docStore.mutateAndBump(persistNow: false);
    } else if ((ui.selectedTool == EditorTool.drawWall ||
            ui.selectedTool == EditorTool.drawDimension ||
            ui.pendingEngineeringPreset != null) &&
        vp.previewStart != null) {
      final nextEnd = _snapPoint(
        worldPos,
        referenceStart: vp.previewStart,
        ignorePoint:
            ui.selectedTool == EditorTool.drawWall ? vp.previewStart : null,
        allowWallFaces: ui.selectedTool == EditorTool.drawDimension,
        preferWallFaces: ui.selectedTool == EditorTool.drawDimension,
      );
      vp.setPreviewSegment(start: vp.previewStart, end: nextEnd);
    } else if ((ui.selectedTool == EditorTool.drawRoomBox ||
            ui.selectedTool == EditorTool.drawHeatedFloorZone) &&
        vp.previewStart != null) {
      final nextEnd = _snapPoint(
        worldPos,
        allowOrtho: false,
        allowWallFaces: false,
      );
      vp.setPreviewSegment(start: vp.previewStart, end: nextEnd);
    } else if (ui.selectedTool == EditorTool.overview &&
        _draggedCornerOriginal != null) {
      final nc = _snapPoint(
        worldPos,
        ignorePoint: _draggedCornerOriginal,
        ignoreWallIds: _draggedCornerHandles.map((h) => h.wallId).toSet(),
        allowWallFaces: false,
      );
      _moveConnectedCorner(_draggedCornerOriginal!, nc);
      _draggedCornerOriginal = nc;
    }
  }

  void _onTapCanvas(Offset screenTapPos) {
    final vp = widget.controller.viewportStore;
    final ui = widget.controller.uiStore;
    final docStore = widget.controller.docStore;
    final sel = widget.controller.selectionStore;
    final doc = docStore.document;

    final worldPos = vp.screenToWorld(screenTapPos);

    // M5: Underlay 2-point scale calibration
    if (ui.isCalibratingUnderlay || ui.selectedTool == EditorTool.calibrateUnderlay) {
      if (ui.underlayCalibPointAWorld == null) {
        ui.setUnderlayCalibPointA(worldPos);
        widget.onShowMessage?.call('Кликните вторую точку B известной стены на подложке');
      } else {
        final ptA = ui.underlayCalibPointAWorld!;
        final distCm = (worldPos - ptA).distance;
        if (distCm < 5.0) {
          widget.onShowMessage?.call('Точки A и B слишком близко друг к другу');
          return;
        }
        ui.setUnderlayCalibPointB(worldPos);
        widget.onCompleteUnderlayCalibration?.call(distCm);
      }
      return;
    }

    // M5: Topological wall tools (Split / Offset / Extend-Trim / Arc)
    if (ui.selectedTool == EditorTool.splitWall ||
        ui.selectedTool == EditorTool.offsetWall ||
        ui.selectedTool == EditorTool.extendTrimWall ||
        ui.selectedTool == EditorTool.arcWall) {
      _handleTopologyToolTap(worldPos, ui.selectedTool);
      return;
    }

    // M5: Constructive element placement (Column / Shaft / Niche / Beam)
    if (ui.selectedTool == EditorTool.addColumn ||
        ui.selectedTool == EditorTool.addShaft ||
        ui.selectedTool == EditorTool.addWallNiche ||
        ui.selectedTool == EditorTool.addCeilingBeam) {
      _placeConstructiveElement(worldPos, ui.selectedTool);
      return;
    }

    // If user tapped on a wall (or wall dimension badge) even when wall tool is active:
    // Select that wall and switch to overview/selection so the user can immediately edit its dimensions!
    if (ui.selectedTool == EditorTool.drawWall ||
        ui.selectedTool == EditorTool.drawRoomBox) {
      final hit = SelectionHitTester.hitTestTap(
        worldPos: worldPos,
        canvasScale: vp.canvasScale,
        doc: doc,
        derivedCache: _renderCache.derivedCache,
        editingBoundaryZone: sel.resolveEditingBoundaryZone(doc),
        phaseFilter: ui.renovationPhaseFilter,
      );
      if (hit is HitWallDimensionBadge) {
        vp.clearPreviews();
        sel.selectSingle(SelectionEntityType.wall, hit.wall.id, wallSide: 1);
        ui.setSelectedTool(EditorTool.overview);
        widget.onOpenQuickWallDimDialog?.call(hit.index);
        return;
      } else if (hit is HitWallBody) {
        vp.clearPreviews();
        sel.selectSingle(SelectionEntityType.wall, hit.wall.id, wallSide: 1);
        ui.setSelectedTool(EditorTool.overview);
        return;
      }
    }

    if (ui.selectedTool == EditorTool.drawWall) {
      if (_isMobileTouch) {
        vp.clearPreviews();
        return;
      }
      final snappedTap = _snapPoint(
        worldPos,
        referenceStart: vp.previewStart,
        ignorePoint: vp.previewStart,
        allowOrtho: vp.previewStart != null,
        allowWallFaces: false,
      );
      if (vp.previewStart == null) {
        vp.setPreviewSegment(start: snappedTap, end: snappedTap);
      } else {
        vp.setPreviewSegment(start: vp.previewStart, end: snappedTap);
        _finishDrawingShape();
      }
      return;
    }

    if (ui.selectedTool == EditorTool.drawRoomBox ||
        ui.selectedTool == EditorTool.drawHeatedFloorZone) {
      if (_isMobileTouch) {
        vp.clearPreviews();
        return;
      }
      final snappedTap = _snapPoint(
        worldPos,
        allowOrtho: false,
        allowWallFaces: false,
      );
      if (vp.previewStart == null) {
        vp.setPreviewSegment(start: snappedTap, end: snappedTap);
      } else {
        vp.setPreviewSegment(start: vp.previewStart, end: snappedTap);
        _finishDrawingShape();
        vp.clearPreviews();
      }
      return;
    }

    if (ui.selectedTool == EditorTool.drawDimension) {
      final snappedTap = _snapPoint(
        worldPos,
        referenceStart: vp.previewStart,
        allowOrtho: vp.previewStart != null,
        allowWallFaces: true,
        preferWallFaces: true,
      );
      if (vp.previewStart == null) {
        vp.setPreviewSegment(start: snappedTap, end: snappedTap);
      } else {
        vp.setPreviewSegment(start: vp.previewStart, end: snappedTap);
        _finishDrawingShape();
        vp.clearPreviews();
      }
      return;
    }

    if (ui.pendingEngineeringPreset != null) {
      final p = ui.pendingEngineeringPreset!;
      final isPipe = p.kind == EngineeringKind.pipeCold ||
          p.kind == EngineeringKind.pipeHot ||
          p.kind == EngineeringKind.pipeDrain50 ||
          p.kind == EngineeringKind.acDrainLine;
      if (isPipe) {
        if (vp.previewStart == null) {
          final snappedStart = _snapPoint(
            worldPos,
            allowOrtho: false,
            allowWallFaces: false,
          );
          vp.setPreviewSegment(start: snappedStart, end: snappedStart);
          widget.onShowMessage?.call('Укажите конечную точку трассы «${p.name}»');
          return;
        }
        final start = vp.previewStart!;
        final end = _snapPoint(
          worldPos,
          referenceStart: start,
          allowOrtho: true,
          allowWallFaces: false,
        );
        if ((end - start).distance >= 5.0) {
          final newItem = EngineeringItem(
            system: p.system,
            kind: p.kind,
            name: p.name,
            position: Vec2(start.dx, start.dy),
            endPosition: Vec2(end.dx, end.dy),
            diameterMm: p.diameterMm,
            slopeCmPerM: p.kind == EngineeringKind.pipeDrain50 ? 2.5 : 0.0,
            powerWatts: p.powerWatts,
          );
          docStore.execute(AddEngineeringItemCommand(newItem));
          sel.selectSingle(SelectionEntityType.engineering, newItem.id);
        }
        vp.clearPreviews();
        return;
      }

      var pos = Vec2(worldPos.dx, worldPos.dy);
      double rotDeg = 0.0;
      double watts = p.powerWatts;
      String? zoneId;
      for (final z in doc.zones) {
        if (z.containsPoint(pos)) {
          zoneId = z.id;
          if (p.kind == EngineeringKind.radiator) {
            watts = (z.areaSqM * 100.0).roundToDouble();
          }
          break;
        }
      }
      if (p.kind == EngineeringKind.radiator) {
        for (final op in doc.openings) {
          if (op.type == OpeningType.window &&
              (op.position - pos).length < 120.0) {
            pos = op.position;
            rotDeg = op.rotation * 180.0 / math.pi;
            break;
          }
        }
      }
      final newItem = EngineeringItem(
        system: p.system,
        kind: p.kind,
        name: p.name,
        position: pos,
        rotationDeg: rotDeg,
        zoneId: zoneId,
        diameterMm: p.diameterMm,
        powerWatts: watts,
      );
      docStore.execute(AddEngineeringItemCommand(newItem));
      sel.selectSingle(SelectionEntityType.engineering, newItem.id);
      ui.setPendingEngineeringPreset(null);
      ui.setSelectedTool(EditorTool.overview);
      return;
    }

    if (ui.pendingElectricalPreset != null) {
      final p = ui.pendingElectricalPreset!;
      final wallGeos = doc.walls
          .where((w) => isStatusVisibleInPhase(w.status, ui.renovationPhaseFilter))
          .map((w) => w.toGeo())
          .toList();
      final snapRes = ElectricalSnap.snapElectricalToWall(
        Vec2(worldPos.dx, worldPos.dy),
        p.type == ElectricalType.light,
        wallGeos,
        snapToGrid: doc.snapSettings.snapToGrid,
        gridStepCm: doc.snapSettings.gridStepCm,
      );
      final newItem = ElectricalItem(
        name: p.name,
        type: p.type,
        subType: p.subType,
        position: snapRes.pos,
        rotationDeg: snapRes.angleDeg,
        heightFromFloorMm: p.defaultHeightMm,
        hostWallId: snapRes.wall?.id,
        tAlongWall: snapRes.tAlongWall,
        sideSign: snapRes.sideSign,
        groupLabel: '',
        showLabel: true,
      );
      docStore.execute(AddElectricalCommand(newItem));
      sel.selectSingle(SelectionEntityType.electrical, newItem.id);
      ui.setPendingElectricalPreset(null);
      vp.setElectricalPreviewPos(null);
      ui.setSelectedTool(EditorTool.overview);
      return;
    }

    if (ui.selectedTool == EditorTool.addDoor) {
      if (ui.isCustomDoorSelected && ui.pendingDoorPreset == null) {
        widget.onOpenCreateDoorDialog?.call(worldPos);
        return;
      }
      final preset = ui.pendingDoorPreset ??
          (width: 0.80, height: 2.10, name: 'Межкомнатная дверь');
      final newDoor = WallOpening(
        type: OpeningType.door,
        subtypeName: preset.name,
        position: Vec2(worldPos.dx, worldPos.dy),
        widthMeters: preset.width,
        heightMeters: preset.height,
        sillHeightMeters: 0.0,
      );
      _snapOpeningToNearestWall(newDoor, worldPos);
      docStore.execute(AddOpeningCommand(newDoor));
      sel.selectSingle(SelectionEntityType.opening, newDoor.id);
      ui.setSelectedTool(EditorTool.overview);
      return;
    }

    if (ui.selectedTool == EditorTool.addWindow) {
      if (ui.pendingWindowPreset == null) {
        widget.onOpenCreateWindowDialog?.call(worldPos);
        return;
      }
      final p = ui.pendingWindowPreset!;
      final newWin = WallOpening(
        type: OpeningType.window,
        subtypeName: p.name,
        position: Vec2(worldPos.dx, worldPos.dy),
        widthMeters: p.width,
        heightMeters: p.height,
        sillHeightMeters: p.sill,
      );
      _snapOpeningToNearestWall(newWin, worldPos);
      docStore.execute(AddOpeningCommand(newWin));
      sel.selectSingle(SelectionEntityType.opening, newWin.id);
      ui.setSelectedTool(EditorTool.overview);
      return;
    }

    _renderCache.derivedCache.ensureUpdated(
      doc,
      docStore.revision,
      phaseFilter: ui.renovationPhaseFilter,
    );
    final editingZone = sel.resolveEditingBoundaryZone(doc);
    final hit = SelectionHitTester.hitTestTap(
      worldPos: worldPos,
      canvasScale: vp.canvasScale,
      doc: doc,
      derivedCache: _renderCache.derivedCache,
      editingBoundaryZone: editingZone,
      phaseFilter: ui.renovationPhaseFilter,
    );

    switch (hit) {
      case HitZoneVertexInsert(:final zone, :final insertAfterIndex, :final projectedPt):
        docStore.execute(
          _DragSnapshotCommand(
            before: doc.clone(),
            description: 'Добавить точку контура зоны',
          ),
          deferAutosave: true,
        );
        zone.polygon.insert(
          insertAfterIndex + 1,
          Vec2(projectedPt.dx, projectedPt.dy),
        );
        zone.isManuallyAdjusted = true;
        docStore.mutateAndBump(persistNow: true);
        break;
      case HitElectricalDistanceBadge(:final item):
        sel.selectSingle(SelectionEntityType.electrical, item.id);
        if (!_isMobileTouch) {
          widget.onOpenQuickElectricalDistDialog?.call(item);
        }
        break;
      case HitLightDistanceBadge(:final item, :final wallInfo):
        sel.selectSingle(SelectionEntityType.electrical, item.id);
        if (!_isMobileTouch) {
          widget.onOpenQuickLightDistDialog?.call(item, wallInfo);
        }
        break;
      case HitElectricalItem(:final item):
        final wasSelected = sel.selectedElectricalIds.contains(item.id);
        sel.selectSingle(SelectionEntityType.electrical, item.id);
        if (!_isMobileTouch) {
          ui.setShowPropertyInspector(true);
          if (wasSelected) {
            widget.onOpenElectricalDialog?.call(item);
          }
        }
        break;
      case HitCustomDimension(:final dimension):
        sel.selectSingle(SelectionEntityType.dimension, dimension.id);
        if (!_isMobileTouch) {
          ui.setShowPropertyInspector(true);
        }
        break;
      case HitEngineeringItem(:final item):
        sel.selectSingle(SelectionEntityType.engineering, item.id);
        if (!_isMobileTouch) {
          ui.setShowPropertyInspector(true);
        }
        break;
      case HitOpening(:final opening, :final index):
        sel.selectSingle(SelectionEntityType.opening, opening.id);
        if (!_isMobileTouch) {
          ui.setShowPropertyInspector(true);
          widget.onOpenOpeningDialog?.call(index);
        }
        break;
      case HitInteriorObject(:final object, :final index):
        sel.selectSingle(SelectionEntityType.interiorObject, object.id);
        if (!_isMobileTouch) {
          ui.setShowPropertyInspector(true);
          widget.onOpenObjectDialog?.call(index);
        }
        break;
      case HitConstructiveElement(:final element):
        sel.selectSingle(SelectionEntityType.constructive, element.id);
        if (!_isMobileTouch) {
          ui.setShowPropertyInspector(true);
          widget.onOpenConstructiveDialog?.call(element);
        }
        break;
      case HitWallDimensionBadge(:final wall, :final index):
        if (ui.isFreeformDimensioningMode) {
          widget.onOpenFreeformWallLengthDialog?.call(wall);
          break;
        }
        sel.selectSingle(SelectionEntityType.wall, wall.id, wallSide: 1);
        if (!_isMobileTouch) {
          ui.setShowPropertyInspector(true);
          widget.onOpenQuickWallDimDialog?.call(index);
        }
        break;
      case HitWallBody(:final wall):
        if (ui.isFreeformDimensioningMode) {
          widget.onOpenFreeformWallLengthDialog?.call(wall);
          break;
        }
        sel.selectSingle(SelectionEntityType.wall, wall.id, wallSide: 1);
        if (!_isMobileTouch) {
          ui.setShowPropertyInspector(true);
        }
        break;
      case HitHeatedFloorZone(:final zone):
        sel.selectSingle(SelectionEntityType.heatedFloor, zone.id);
        if (!_isMobileTouch) {
          ui.setShowPropertyInspector(true);
        }
        break;
      case HitRoomZone(:final index):
        if (!_isMobileTouch) {
          widget.onOpenZoneDialog?.call(index);
        }
        break;
      case HitEmptyCanvas():
        sel.clearAll(keepBoundaryZone: editingZone != null);
        ui.setShowPropertyInspector(false);
        break;
    }
  }

  void _onLongPressCanvas(Offset screenPos) {
    if (_activePointers >= 2 || _wasTwoFingerGesture) return;
    final vp = widget.controller.viewportStore;
    final sel = widget.controller.selectionStore;
    final docStore = widget.controller.docStore;
    final doc = docStore.document;
    final worldPos = vp.screenToWorld(screenPos);

    final hit = SelectionHitTester.hitTestTap(
      worldPos: worldPos,
      canvasScale: vp.canvasScale,
      doc: doc,
      derivedCache: _renderCache.derivedCache,
      editingBoundaryZone: sel.resolveEditingBoundaryZone(doc),
      phaseFilter: widget.controller.uiStore.renovationPhaseFilter,
    );

    final ui = widget.controller.uiStore;
    switch (hit) {
      case HitElectricalItem(:final item):
      case HitElectricalDistanceBadge(:final item):
        sel.selectSingle(SelectionEntityType.electrical, item.id);
        ui.setShowPropertyInspector(true);
        break;
      case HitLightDistanceBadge(:final item):
        sel.selectSingle(SelectionEntityType.electrical, item.id);
        ui.setShowPropertyInspector(true);
        break;
      case HitOpening(:final opening):
        sel.selectSingle(SelectionEntityType.opening, opening.id);
        ui.setShowPropertyInspector(true);
        break;
      case HitInteriorObject(:final object):
        sel.selectSingle(SelectionEntityType.interiorObject, object.id);
        ui.setShowPropertyInspector(true);
        break;
      case HitConstructiveElement(:final element):
        sel.selectSingle(SelectionEntityType.constructive, element.id);
        ui.setShowPropertyInspector(true);
        break;
      case HitHeatedFloorZone(:final zone):
        sel.selectSingle(SelectionEntityType.heatedFloor, zone.id);
        ui.setShowPropertyInspector(true);
        break;
      case HitRoomZone(:final index):
        widget.onOpenZoneDialog?.call(index);
        break;
      case HitWallBody(:final wall):
      case HitWallDimensionBadge(:final wall):
        sel.selectSingle(SelectionEntityType.wall, wall.id, wallSide: 1);
        ui.setShowPropertyInspector(true);
        final wIdx = doc.walls.indexWhere((w) => w.id == wall.id);
        if (wIdx != -1) {
          widget.onOpenQuickWallDimDialog?.call(wIdx);
        }
        break;
      default:
        break;
    }
  }

  void _handleTopologyToolTap(Offset worldPos, EditorTool tool) {
    final docStore = widget.controller.docStore;
    final doc = docStore.document;
    final vp = widget.controller.viewportStore;
    final ui = widget.controller.uiStore;
    final sel = widget.controller.selectionStore;
    final tapVec = Vec2(worldPos.dx, worldPos.dy);

    Wall? targetWall;
    double bestDist = math.max(30.0, 24.0 / vp.canvasScale);
    for (final w in doc.walls) {
      if (!isStatusVisibleInPhase(w.status, ui.renovationPhaseFilter)) continue;
      final d = TopologyOps.distanceToWall(tapVec, w.toGeo());
      if (d <= bestDist + w.thicknessCm / 2.0) {
        bestDist = d;
        targetWall = w;
      }
    }
    if (targetWall == null) {
      widget.onShowMessage?.call('Кликните по стене для применения инструмента');
      return;
    }

    switch (tool) {
      case EditorTool.splitWall:
        final res = TopologyOps.tryPlanWallSplit(
          wall: targetWall.toGeo(),
          tapWorld: tapVec,
          openings: doc.openings.map((o) => o.toGeo()).toList(),
          electrical: doc.electricalItems.map((e) => e.toGeo()).toList(),
        );
        if (res.plan == null) {
          widget.onShowMessage?.call(res.error ?? 'Невозможно разделить стену в этой точке');
          return;
        }
        docStore.execute(SplitWallCommand(wallId: targetWall.id, plan: res.plan!));
        sel.selectSingle(SelectionEntityType.wall, targetWall.id);
        ui.setSelectedTool(EditorTool.overview);
        break;
      case EditorTool.offsetWall:
        final wDir = (targetWall.end - targetWall.start).normalized;
        final proj = SegmentOps.projectPointOnSegment(
          tapVec,
          targetWall.start,
          targetWall.end,
        );
        final sideSign = (tapVec - proj).dot(wDir.perp) >= 0 ? 1.0 : -1.0;
        final offRes = TopologyOps.computeParallelOffset(
          wall: targetWall.toGeo(),
          signedOffsetCm: sideSign * 150.0,
        );
        if (offRes == null) {
          widget.onShowMessage?.call('Не удалось построить параллельную стену');
          return;
        }
        final copy = Wall(
          offRes.start,
          offRes.end,
          thicknessCm: targetWall.thicknessCm,
          bulgeFactor: offRes.bulgeFactor,
          status: RenovationStatus.newBuild,
        );
        docStore.execute(OffsetWallCommand(copy));
        sel.selectSingle(SelectionEntityType.wall, copy.id);
        ui.setSelectedTool(EditorTool.overview);
        break;
      case EditorTool.extendTrimWall:
        final res = TopologyOps.computeExtendOrTrim(
          target: targetWall.toGeo(),
          tapWorld: tapVec,
          allWalls: doc.walls
              .where((w) =>
                  isStatusVisibleInPhase(w.status, ui.renovationPhaseFilter))
              .map((w) => w.toGeo())
              .toList(),
        );
        if (res == null) {
          widget.onShowMessage?.call('Не найдена пересекающая стена для удлинения/обрезки');
          return;
        }
        docStore.execute(
          ExtendTrimWallCommand(
            wallId: targetWall.id,
            newStart: res.newStart,
            newEnd: res.newEnd,
            isTrim: res.isTrim,
          ),
        );
        sel.selectSingle(SelectionEntityType.wall, targetWall.id);
        ui.setSelectedTool(EditorTool.overview);
        break;
      case EditorTool.arcWall:
        final nextBulge = targetWall.bulgeFactor.abs() < 0.05
            ? 0.28
            : (targetWall.bulgeFactor > 0 ? -0.28 : 0.0);
        docStore.execute(
          UpdateWallPropertiesCommand(
            wallId: targetWall.id,
            bulgeFactor: nextBulge,
          ),
        );
        sel.selectSingle(SelectionEntityType.wall, targetWall.id);
        ui.setSelectedTool(EditorTool.overview);
        break;
      default:
        break;
    }
  }

  void _placeConstructiveElement(Offset worldPos, EditorTool tool) {
    final docStore = widget.controller.docStore;
    final doc = docStore.document;
    final ui = widget.controller.uiStore;
    final sel = widget.controller.selectionStore;

    final kind = switch (tool) {
      EditorTool.addColumn => ConstructiveKind.columnRect,
      EditorTool.addShaft => ConstructiveKind.shaft,
      EditorTool.addWallNiche => ConstructiveKind.wallNiche,
      EditorTool.addCeilingBeam => ConstructiveKind.ceilingBeam,
      _ => ConstructiveKind.columnRect,
    };

    Vec2 pos = Vec2(worldPos.dx, worldPos.dy);
    if (doc.snapSettings.snapToGrid) {
      final step = doc.snapSettings.gridStepCm;
      pos = Vec2(
        (pos.x / step).round() * step,
        (pos.y / step).round() * step,
      );
    }

    String? hostWallId;
    double? tAlongWall;
    double rotationDeg = 0.0;

    if (kind == ConstructiveKind.wallNiche && doc.walls.isNotEmpty) {
      Wall? bestWall;
      double bestDist = 45.0;
      for (final w in doc.walls) {
        if (!isStatusVisibleInPhase(w.status, ui.renovationPhaseFilter)) continue;
        final d = SegmentOps.distanceToSegment(pos, w.start, w.end);
        if (d < bestDist) {
          bestDist = d;
          bestWall = w;
        }
      }
      if (bestWall != null) {
        hostWallId = bestWall.id;
        tAlongWall = SegmentOps.projectTOnSegment(pos, bestWall.start, bestWall.end);
        pos = bestWall.start + (bestWall.end - bestWall.start) * tAlongWall;
        final dir = bestWall.end - bestWall.start;
        rotationDeg = math.atan2(dir.y, dir.x) * 180.0 / math.pi;
      }
    }

    final el = ConstructiveElement(
      kind: kind,
      position: pos,
      rotationDeg: rotationDeg,
      hostWallId: hostWallId,
      tAlongWall: tAlongWall,
    );
    docStore.execute(AddConstructiveCommand(el));
    sel.selectSingle(SelectionEntityType.constructive, el.id);
    ui.setSelectedTool(EditorTool.overview);
  }

  @override
  Widget build(BuildContext context) {
    final docStore = widget.controller.docStore;
    final vp = widget.controller.viewportStore;
    final sel = widget.controller.selectionStore;
    final ui = widget.controller.uiStore;
    final catalog = widget.controller.assetCatalog;

    return RepaintBoundary(
      child: Listener(
        onPointerDown: (event) {
          _activePointers++;
          _isCurrentPointerTouch = event.kind == PointerDeviceKind.touch;
          if (_activePointers >= 2) {
            _wasTwoFingerGesture = true;
            _hasDraggedDuringCurrentGesture = true;
            _draggedOpening = null;
            _draggedObject = null;
            _draggedConstructive = null;
            _draggedElectricalItem = null;
            _draggedEngineeringItem = null;
            _draggedZone = null;
            if (_hasDraggedDuringCurrentGesture) {
              ui.setShowPropertyInspector(false);
            }
            ui.setIsDraggingEntity(false);

            _draggedCornerOriginal = null;
            _draggedCornerInitialOriginWorld = null;
            _draggedCornerHandles = [];
            _pointerDownWorldPos = null;
            vp.clearPreviews();
          } else {
            _hasDraggedDuringCurrentGesture = false;
          }
          FocusManager.instance.primaryFocus?.unfocus();
          ui.closeAllFlyouts();

          _secondaryDownCancelledPreview = false;
          if (event.buttons == kPrimaryMouseButton) {
            _pointerDownWorldPos = vp.screenToWorld(event.localPosition);
          } else if (event.buttons == kSecondaryMouseButton &&
              ((ui.selectedTool == EditorTool.drawWall ||
                      ui.selectedTool == EditorTool.drawRoomBox ||
                      ui.selectedTool == EditorTool.drawHeatedFloorZone ||
                      ui.selectedTool == EditorTool.drawDimension) ||
                  ui.pendingEngineeringPreset != null) &&
              vp.previewStart != null) {
            _secondaryDownCancelledPreview = true;
            vp.clearPreviews();
            ui.setPendingEngineeringPreset(null);
          }

          if (event.buttons == kMiddleMouseButton) {
            _isMiddleMousePanning = true;
            _lastMiddleMousePos = event.localPosition;
            _pointerDownWorldPos = null;
            _draggedObject = null;
            _draggedOpening = null;
            if (_hasDraggedDuringCurrentGesture) {
              ui.setShowPropertyInspector(false);
            }
            ui.setIsDraggingEntity(false);

            _draggedCornerOriginal = null;
            _draggedCornerInitialOriginWorld = null;
            _draggedCornerHandles = [];
            vp.setPreviewSegment(start: null, end: null);
          }
        },
        onPointerMove: (event) {
          if (_isMiddleMousePanning || event.buttons == kMiddleMouseButton) {
            final prev = _lastMiddleMousePos ?? event.localPosition;
            final delta = event.localPosition - prev;
            _lastMiddleMousePos = event.localPosition;
            vp.pan2DBy(delta);
          }
        },
        onPointerUp: (_) {
          _activePointers = math.max(0, _activePointers - 1);
          if (_activePointers == 0) {
            _wasTwoFingerGesture = false;
          }
          _isMiddleMousePanning = false;
          _lastMiddleMousePos = null;
          _autoPan.stop();
        },
        onPointerCancel: (_) {
          _activePointers = math.max(0, _activePointers - 1);
          if (_activePointers == 0) {
            _wasTwoFingerGesture = false;
          }
          _isMiddleMousePanning = false;
          _secondaryDownCancelledPreview = false;
          _lastMiddleMousePos = null;
          _pointerDownWorldPos = null;
          _autoPan.stop();
          vp.clearPreviews();
        },
        onPointerHover: (event) {
          final worldPos = vp.screenToWorld(event.localPosition);
          vp.setCursorPos(screen: event.localPosition, world: worldPos);
          if (ui.selectedTool == EditorTool.drawWall && vp.previewStart != null) {
            final nextEnd = _snapPoint(
              worldPos,
              referenceStart: vp.previewStart,
              ignorePoint: vp.previewStart,
              allowOrtho: true,
              allowWallFaces: false,
            );
            vp.setPreviewSegment(start: vp.previewStart, end: nextEnd);
          } else if ((ui.selectedTool == EditorTool.drawRoomBox ||
                  ui.selectedTool == EditorTool.drawHeatedFloorZone) &&
              vp.previewStart != null) {
            final nextEnd = _snapPoint(
              worldPos,
              allowOrtho: false,
              allowWallFaces: false,
            );
            vp.setPreviewSegment(start: vp.previewStart, end: nextEnd);
          } else if (ui.selectedTool == EditorTool.drawDimension) {
            final nextEnd = _snapPoint(
              worldPos,
              referenceStart: vp.previewStart,
              allowOrtho: vp.previewStart != null,
              allowWallFaces: true,
              preferWallFaces: true,
            );
            if (vp.previewStart != null) {
              vp.setPreviewSegment(start: vp.previewStart, end: nextEnd);
            }
          } else if (ui.pendingElectricalPreset != null) {
            vp.setElectricalPreviewPos(worldPos);
          } else if (ui.pendingEngineeringPreset != null &&
              vp.previewStart != null) {
            final nextEnd = _snapPoint(
              worldPos,
              referenceStart: vp.previewStart,
              allowOrtho: true,
              allowWallFaces: false,
            );
            vp.setPreviewSegment(start: vp.previewStart, end: nextEnd);
          }
        },
        onPointerSignal: (event) {
          if (event is PointerScrollEvent) {
            final newScale = (vp.canvasScale *
                    (event.scrollDelta.dy < 0 ? 1.12 : 0.89))
                .clamp(0.25, 4.0);
            vp.zoom2DAt(
              focalScreenPos: event.localPosition,
              newScale: newScale,
            );
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            _pointerDownWorldPos = null;
            if (_wasTwoFingerGesture || _hasDraggedDuringCurrentGesture) {
              _wasTwoFingerGesture = false;
              _hasDraggedDuringCurrentGesture = false;
              ui.setIsDraggingEntity(false);
              ui.setShowPropertyInspector(false);
              return;
            }
            _onTapCanvas(details.localPosition);
          },
          onLongPressStart: (details) {
            _onLongPressCanvas(details.localPosition);
          },
          onSecondaryTapUp: (details) {
            if (_secondaryDownCancelledPreview) {
              _secondaryDownCancelledPreview = false;
              vp.clearPreviews();
              return;
            }
            if ((ui.selectedTool == EditorTool.drawWall ||
                    ui.selectedTool == EditorTool.drawRoomBox ||
                    ui.selectedTool == EditorTool.drawHeatedFloorZone ||
                    ui.selectedTool == EditorTool.drawDimension ||
                    ui.pendingEngineeringPreset != null) &&
                vp.previewStart != null) {
              vp.clearPreviews();
              ui.setPendingEngineeringPreset(null);
              return;
            }
            if (ui.isCalibratingUnderlay) {
              ui.cancelUnderlayCalibration();
              return;
            }
            if (widget.onShowContextMenu == null) return;
            final worldPos = vp.screenToWorld(details.localPosition);
            final doc = docStore.document;
            _renderCache.derivedCache.ensureUpdated(
      doc,
      docStore.revision,
      phaseFilter: ui.renovationPhaseFilter,
    );
            final hit = SelectionHitTester.hitTestTap(
              worldPos: worldPos,
              canvasScale: vp.canvasScale,
              doc: doc,
              derivedCache: _renderCache.derivedCache,
              editingBoundaryZone: sel.resolveEditingBoundaryZone(doc),
              phaseFilter: ui.renovationPhaseFilter,
            );
            widget.onShowContextMenu!(details.globalPosition, worldPos, hit);
          },
          onScaleStart: (details) {
            if (_isMiddleMousePanning) {
              _pointerDownWorldPos = null;
              return;
            }
            _baseScale = vp.canvasScale;
            _baseFocalPoint = details.localFocalPoint;
            _baseCanvasOffset = vp.canvasOffset;
            if (details.pointerCount >= 2 || _activePointers >= 2) {
              _wasTwoFingerGesture = true;
              _hasDraggedDuringCurrentGesture = true;
              _draggedOpening = null;
              _draggedObject = null;
              _draggedConstructive = null;
              _draggedElectricalItem = null;
              _draggedEngineeringItem = null;
              _draggedZone = null;
              if (_hasDraggedDuringCurrentGesture) {
              ui.setShowPropertyInspector(false);
            }
            ui.setIsDraggingEntity(false);

            _draggedCornerOriginal = null;
              _draggedCornerInitialOriginWorld = null;
              _draggedCornerHandles = [];
              _pointerDownWorldPos = null;
              vp.clearPreviews();
              return;
            }

            // BUG-24: consume exact pointerDown world coordinates (zero kTouchSlop lag)
            final worldPos =
                _pointerDownWorldPos ?? vp.screenToWorld(details.localFocalPoint);
            _pointerDownWorldPos = null;

            final doc = docStore.document;
            final editingZone = sel.resolveEditingBoundaryZone(doc);
            _renderCache.derivedCache.ensureUpdated(
      doc,
      docStore.revision,
      phaseFilter: ui.renovationPhaseFilter,
    );

            if (ui.selectedTool == EditorTool.drawWall) {
              if (vp.previewStart == null) {
                final s = _snapPoint(
                  worldPos,
                  allowOrtho: false,
                  allowWallFaces: false,
                );
                vp.setPreviewSegment(start: s, end: s);
              } else {
                final e = _snapPoint(
                  worldPos,
                  referenceStart: vp.previewStart,
                  ignorePoint: vp.previewStart,
                  allowOrtho: true,
                  allowWallFaces: false,
                );
                vp.setPreviewSegment(start: vp.previewStart, end: e);
              }
              return;
            }

            if (ui.pendingEngineeringPreset != null) {
              final p = ui.pendingEngineeringPreset!;
              final isPipe = p.kind == EngineeringKind.pipeCold ||
                  p.kind == EngineeringKind.pipeHot ||
                  p.kind == EngineeringKind.pipeDrain50 ||
                  p.kind == EngineeringKind.acDrainLine;
              if (isPipe && vp.previewStart != null) {
                final e = _snapPoint(
                  worldPos,
                  referenceStart: vp.previewStart,
                  allowOrtho: true,
                  allowWallFaces: false,
                );
                vp.setPreviewSegment(start: vp.previewStart, end: e);
                return;
              }
            }

            if (ui.selectedTool == EditorTool.drawRoomBox ||
                ui.selectedTool == EditorTool.drawHeatedFloorZone ||
                ui.selectedTool == EditorTool.drawDimension) {
              if (vp.previewStart == null) {
                final s = _snapPoint(
                  worldPos,
                  allowOrtho: false,
                  allowWallFaces: ui.selectedTool == EditorTool.drawDimension,
                  preferWallFaces: ui.selectedTool == EditorTool.drawDimension,
                );
                vp.setPreviewSegment(start: s, end: s);
              } else {
                final e = _snapPoint(
                  worldPos,
                  referenceStart: vp.previewStart,
                  allowOrtho: ui.selectedTool == EditorTool.drawDimension,
                  allowWallFaces: ui.selectedTool == EditorTool.drawDimension,
                  preferWallFaces: ui.selectedTool == EditorTool.drawDimension,
                );
                vp.setPreviewSegment(start: vp.previewStart, end: e);
              }
              return;
            }

            if (ui.selectedTool == EditorTool.overview) {
              if (ui.isMovingUnderlay &&
                  doc.underlay != null &&
                  !doc.underlay!.locked) {
                _underlayDragStartWorld = worldPos;
                _underlayInitialOffset = doc.underlay!.offsetWorld;
                return;
              }
              final dragHit = SelectionHitTester.hitTestDragStart(
                worldPos: worldPos,
                canvasScale: vp.canvasScale,
                doc: doc,
                derivedCache: _renderCache.derivedCache,
                editingBoundaryZone: editingZone,
                phaseFilter: ui.renovationPhaseFilter,
              );

              switch (dragHit) {
                case HitZoneVertexDrag(:final zone, :final vertexIndex):
                  docStore.execute(
                    _DragSnapshotCommand(
                      before: doc.clone(),
                      description: 'Редактировать контур зоны',
                    ),
                    deferAutosave: true,
                  );
                  _draggedZone = zone;
                  _draggedZoneVertexIndex = vertexIndex;
                  break;
                case HitDragElectrical(:final item):
                  if (_isMobileTouch && !sel.selectedElectricalIds.contains(item.id)) {
                    break;
                  }
                  docStore.execute(
                    _DragSnapshotCommand(
                      before: doc.clone(),
                      description: 'Переместить электрику',
                    ),
                    deferAutosave: true,
                  );
                  _draggedElectricalItem = item;
                  final keepMulti = sel.selectedElectricalIds.contains(item.id);
                  if (keepMulti) {
                    final prev = Set<String>.from(sel.selectedElectricalIds);
                    sel.setMultiSelection(electricalIds: prev);
                  } else {
                    sel.selectSingle(SelectionEntityType.electrical, item.id);
                  }
                  break;
                case HitDragOpening(:final opening):
                  if (_isMobileTouch && !sel.selectedOpeningIds.contains(opening.id)) {
                    break;
                  }
                  docStore.execute(
                    _DragSnapshotCommand(
                      before: doc.clone(),
                      description: 'Переместить проём',
                    ),
                    deferAutosave: true,
                  );
                  _draggedOpening = opening;
                  sel.selectSingle(SelectionEntityType.opening, opening.id);
                  break;
                case HitDragObject(:final object):
                  if (_isMobileTouch && !sel.selectedObjectIds.contains(object.id)) {
                    break;
                  }
                  docStore.execute(
                    _DragSnapshotCommand(
                      before: doc.clone(),
                      description: 'Переместить мебель',
                    ),
                    deferAutosave: true,
                  );
                  _draggedObject = object;
                  _draggedObjectStartWorld =
                      Offset(object.position.x, object.position.y);
                  sel.selectSingle(SelectionEntityType.interiorObject, object.id);
                  break;
                case HitDragConstructive(:final element):
                  if (_isMobileTouch && !sel.selectedConstructiveIds.contains(element.id)) {
                    break;
                  }
                  docStore.execute(
                    _DragSnapshotCommand(
                      before: doc.clone(),
                      description: 'Переместить конструктив',
                    ),
                    deferAutosave: true,
                  );
                  _draggedConstructive = element;
                  sel.selectSingle(SelectionEntityType.constructive, element.id);
                  break;
                case HitDragEngineering(:final item):
                  if (_isMobileTouch && !sel.selectedEngineeringIds.contains(item.id)) {
                    break;
                  }
                  docStore.execute(
                    _DragSnapshotCommand(
                      before: doc.clone(),
                      description: 'Переместить инженерный элемент',
                    ),
                    deferAutosave: true,
                  );
                  _draggedEngineeringItem = item;
                  _draggedEngineeringLastWorld = worldPos;
                  sel.selectSingle(SelectionEntityType.engineering, item.id);
                  break;
                case HitDragCorner(:final corner, :final handles):
                  _draggedCornerOriginal = corner;
                  _draggedCornerInitialOriginWorld = corner;
                  _draggedCornerHandles = handles;
                  _activeCornerMergeKey =
                      'move_corner_${DateTime.now().microsecondsSinceEpoch}';
                  docStore.beginTransaction(_activeCornerMergeKey!);
                  vp.setNumericDragContext(
                    originWorld: corner,
                    dirWorld: const Offset(1, 0),
                    kind: 'corner',
                    onCommit: (distCm) {
                      final dir = vp.activeNumericDragDirWorld ?? const Offset(1, 0);
                      final initialOrigin =
                          _draggedCornerInitialOriginWorld ?? corner;
                      final currentPos = _draggedCornerOriginal ?? initialOrigin;
                      final next = initialOrigin + dir * distCm;
                      _moveConnectedCorner(currentPos, next);
                      _draggedCornerOriginal = next;
                    },
                  );
                  break;
                case HitBadgeNoOp():
                  break;
                case HitStartMarquee():
                  if (!HardwareKeyboard.instance.isShiftPressed) {
                    sel.clearAll(keepBoundaryZone: true);
                  }
                  _selectionMarqueeStart = worldPos;
                  sel.updateMarquee(
                    Rect.fromPoints(worldPos, worldPos),
                    leftToRight: true,
                  );
                  break;
              }
            }
          },
          onScaleUpdate: (details) {
            if (_isMiddleMousePanning) return;

            if (details.pointerCount >= 2 || _activePointers >= 2) {
              _wasTwoFingerGesture = true;
              _hasDraggedDuringCurrentGesture = true;
              _draggedOpening = null;
              _draggedObject = null;
              _draggedConstructive = null;
              _draggedElectricalItem = null;
              _draggedEngineeringItem = null;
              _draggedZone = null;
              if (_hasDraggedDuringCurrentGesture) {
              ui.setShowPropertyInspector(false);
            }
            ui.setIsDraggingEntity(false);

            _draggedCornerOriginal = null;
              _autoPan.stop();
              vp.clearPreviews();
              final nextScale = (_baseScale * details.scale).clamp(0.25, 4.0);
              final nextOffset = details.localFocalPoint -
                  ((_baseFocalPoint - _baseCanvasOffset) / _baseScale) *
                      nextScale;
              vp.set2DTransform(offset: nextOffset, scale: nextScale);
              return;
            }

            if ((details.localFocalPoint - _baseFocalPoint).distance > 4.0) {
              _hasDraggedDuringCurrentGesture = true;
              ui.setIsDraggingEntity(true);
              ui.setShowPropertyInspector(false);
            }

            final screenPos = details.localFocalPoint;
            final worldPos = vp.screenToWorld(screenPos);
            vp.setCursorPos(screen: screenPos, world: worldPos);
            final doc = docStore.document;

            if (_underlayDragStartWorld != null &&
                _underlayInitialOffset != null &&
                doc.underlay != null) {
              final delta = worldPos - _underlayDragStartWorld!;
              doc.underlay!.offsetWorld =
                  _underlayInitialOffset! + Vec2(delta.dx, delta.dy);
              docStore.mutateAndBump(persistNow: false);
              return;
            }

            if (_draggedZone != null && _draggedZoneVertexIndex != null) {
              _autoPan.startOrUpdate(
                screenPos,
                vp.viewportSize,
                _handleAutoPanTick,
              );
              final snapped = _snapPoint(
                worldPos,
                allowOrtho: false,
                allowWallFaces: false,
              );
              _draggedZone!.polygon[_draggedZoneVertexIndex!] =
                  Vec2(snapped.dx, snapped.dy);
              _draggedZone!.isManuallyAdjusted = true;
              docStore.mutateAndBump(persistNow: false);
              return;
            }

            if ((ui.selectedTool == EditorTool.drawWall ||
                    ui.selectedTool == EditorTool.drawDimension ||
                    ui.pendingEngineeringPreset != null) &&
                vp.previewStart != null) {
              _autoPan.startOrUpdate(
                screenPos,
                vp.viewportSize,
                _handleAutoPanTick,
              );
              final nextEnd = _snapPoint(
                worldPos,
                referenceStart: vp.previewStart,
                ignorePoint: ui.selectedTool == EditorTool.drawWall
                    ? vp.previewStart
                    : null,
                allowOrtho: true,
                allowWallFaces: ui.selectedTool == EditorTool.drawDimension,
                preferWallFaces: ui.selectedTool == EditorTool.drawDimension,
              );
              vp.setPreviewSegment(start: vp.previewStart, end: nextEnd);
              return;
            }

            if ((ui.selectedTool == EditorTool.drawRoomBox ||
                    ui.selectedTool == EditorTool.drawHeatedFloorZone) &&
                vp.previewStart != null) {
              _autoPan.startOrUpdate(
                screenPos,
                vp.viewportSize,
                _handleAutoPanTick,
              );
              final nextEnd = _snapPoint(
                worldPos,
                allowOrtho: false,
                allowWallFaces: false,
              );
              vp.setPreviewSegment(start: vp.previewStart, end: nextEnd);
              return;
            }

            if (ui.selectedTool == EditorTool.overview) {
              if (_draggedOpening != null) {
                _snapOpeningToNearestWall(_draggedOpening!, worldPos);
                docStore.mutateAndBump(persistNow: false);
              } else if (_draggedObject != null) {
                final step = doc.snapSettings.gridStepCm;
                final p = doc.snapSettings.snapToGrid
                    ? Vec2(
                        (worldPos.dx / step).round() * step,
                        (worldPos.dy / step).round() * step,
                      )
                    : Vec2(worldPos.dx, worldPos.dy);
                _draggedObject!.position = p;
                if (_draggedObjectStartWorld != null) {
                  final delta = Offset(p.x, p.y) - _draggedObjectStartWorld!;
                  if (delta.distance > 1.0) {
                    final obj = _draggedObject!;
                    final origin = _draggedObjectStartWorld!;
                    vp.setNumericDragContext(
                      originWorld: origin,
                      dirWorld: delta / delta.distance,
                      kind: 'object',
                      onCommit: (distCm) {
                        final dir =
                            vp.activeNumericDragDirWorld ?? const Offset(1, 0);
                        final nextPos = origin + dir * distCm;
                        obj.position = Vec2(nextPos.dx, nextPos.dy);
                        docStore.mutateAndBump(persistNow: true);
                      },
                    );
                  }
                }
                docStore.mutateAndBump(persistNow: false);
              } else if (_draggedConstructive != null) {
                final step = doc.snapSettings.gridStepCm;
                final p = doc.snapSettings.snapToGrid
                    ? Vec2(
                        (worldPos.dx / step).round() * step,
                        (worldPos.dy / step).round() * step,
                      )
                    : Vec2(worldPos.dx, worldPos.dy);
                _draggedConstructive!.position = p;
                if (_draggedConstructive!.subtractsFloorArea) {
                  doc.rebuildAutoZones();
                }
                docStore.mutateAndBump(persistNow: false);
              } else if (_draggedEngineeringItem != null) {
                final item = _draggedEngineeringItem!;
                final step = doc.snapSettings.gridStepCm;
                final prevWorld = _draggedEngineeringLastWorld ?? worldPos;
                final rawDelta = worldPos - prevWorld;
                final delta = doc.snapSettings.snapToGrid && item.endPosition == null
                    ? Vec2(
                          (worldPos.dx / step).round() * step,
                          (worldPos.dy / step).round() * step,
                        ) -
                        item.position
                    : Vec2(rawDelta.dx, rawDelta.dy);
                if (delta.length > 1e-4) {
                  item.position = item.position + delta;
                  if (item.endPosition != null) {
                    item.endPosition = item.endPosition! + delta;
                  }
                  _draggedEngineeringLastWorld = worldPos;
                  docStore.mutateAndBump(persistNow: false);
                }
              } else if (_draggedElectricalItem != null) {
                if (_draggedElectricalItem!.type == ElectricalType.light) {
                  final step = doc.snapSettings.gridStepCm;
                  _draggedElectricalItem!.position = doc.snapSettings.snapToGrid
                      ? Vec2(
                          (worldPos.dx / step).round() * step,
                          (worldPos.dy / step).round() * step,
                        )
                      : Vec2(worldPos.dx, worldPos.dy);
                  _draggedElectricalItem!.hostWallId = null;
                  _draggedElectricalItem!.tAlongWall = null;
                } else {
                  final visibleWallGeos = doc.walls
                      .where((w) => isStatusVisibleInPhase(
                          w.status, ui.renovationPhaseFilter))
                      .map((w) => w.toGeo())
                      .toList();
                  final snapRes = ElectricalSnap.snapElectricalToWall(
                    Vec2(worldPos.dx, worldPos.dy),
                    false,
                    visibleWallGeos,
                    snapToGrid: doc.snapSettings.snapToGrid,
                    gridStepCm: doc.snapSettings.gridStepCm,
                  );
                  _draggedElectricalItem!.position = snapRes.pos;
                  _draggedElectricalItem!.rotationDeg = snapRes.angleDeg;
                  _draggedElectricalItem!.hostWallId = snapRes.wall?.id;
                  _draggedElectricalItem!.tAlongWall = snapRes.tAlongWall;
                  _draggedElectricalItem!.sideSign = snapRes.sideSign;
                }
                docStore.mutateAndBump(persistNow: false);
              } else if (_draggedCornerOriginal != null) {
                _autoPan.startOrUpdate(
                  screenPos,
                  vp.viewportSize,
                  _handleAutoPanTick,
                );
                final nc = _snapPoint(
                  worldPos,
                  ignorePoint: _draggedCornerOriginal,
                  ignoreWallIds:
                      _draggedCornerHandles.map((h) => h.wallId).toSet(),
                  allowWallFaces: false,
                );
                final initialOrigin =
                    _draggedCornerInitialOriginWorld ?? _draggedCornerOriginal!;
                final totalDelta = nc - initialOrigin;
                if (totalDelta.distance > 1.0) {
                  vp.setNumericDragContext(
                    originWorld: initialOrigin,
                    dirWorld: totalDelta / totalDelta.distance,
                    kind: 'corner',
                    onCommit: (distCm) {
                      final dir =
                          vp.activeNumericDragDirWorld ?? const Offset(1, 0);
                      final currentPos =
                          _draggedCornerOriginal ?? initialOrigin;
                      final next = initialOrigin + dir * distCm;
                      _moveConnectedCorner(currentPos, next);
                      _draggedCornerOriginal = next;
                    },
                  );
                }
                _moveConnectedCorner(_draggedCornerOriginal!, nc);
                _draggedCornerOriginal = nc;
              } else if (_selectionMarqueeStart != null) {
                sel.updateMarquee(
                  Rect.fromPoints(_selectionMarqueeStart!, worldPos),
                  leftToRight: worldPos.dx >= _selectionMarqueeStart!.dx,
                );
              } else {
                vp.set2DTransform(
                  offset: _baseCanvasOffset + (screenPos - _baseFocalPoint),
                  scale: vp.canvasScale,
                );
              }
            }
          },
          onScaleEnd: (details) {
            _pointerDownWorldPos = null;
            _autoPan.stop();

            if (_wasTwoFingerGesture || _activePointers >= 2) {
              _hasDraggedDuringCurrentGesture = true;
              _draggedOpening = null;
              _draggedObject = null;
              _draggedConstructive = null;
              _draggedElectricalItem = null;
              _draggedEngineeringItem = null;
              _draggedZone = null;
              if (_hasDraggedDuringCurrentGesture) {
              ui.setShowPropertyInspector(false);
            }
            ui.setIsDraggingEntity(false);

            _draggedCornerOriginal = null;
              _draggedCornerInitialOriginWorld = null;
              _draggedCornerHandles = [];
              _activeCornerMergeKey = null;
              _underlayDragStartWorld = null;
              _underlayInitialOffset = null;
              vp.clearPreviews();
              return;
            }

            docStore.commitTransaction();

            _finishDrawingShape();

            if (_draggedOpening != null ||
                _draggedObject != null ||
                _draggedConstructive != null ||
                _draggedCornerOriginal != null ||
                _draggedElectricalItem != null ||
                _draggedEngineeringItem != null ||
                _draggedZone != null ||
                _underlayDragStartWorld != null) {
              docStore.saveNow();
            }

            final marquee = sel.marqueeRect;
            if (marquee != null && marquee.width > 12 && marquee.height > 12) {
              final res = SelectionHitTester.computeMarqueeSelection(
                marqueeWorld: marquee,
                isLeftToRight: sel.isMarqueeLeftToRight,
                canvasScale: vp.canvasScale,
                doc: docStore.document,
                phaseFilter: ui.renovationPhaseFilter,
              );
              sel.setMultiSelection(
                wallIds: res.wallIds,
                openingIds: res.openingIds,
                objectIds: res.objectIds,
                electricalIds: res.electricalIds,
                dimensionIds: res.dimensionIds,
                constructiveIds: res.constructiveIds,
                engineeringIds: res.engineeringIds,
                heatedFloorIds: res.heatedFloorIds,
                append: HardwareKeyboard.instance.isShiftPressed,
              );
            }

            _selectionMarqueeStart = null;
            sel.updateMarquee(null, leftToRight: sel.isMarqueeLeftToRight);

            vp.clearNumericDragContext();
            if (_isMobileTouch ||
                (ui.selectedTool != EditorTool.drawWall &&
                    ui.pendingEngineeringPreset == null)) {
              vp.clearPreviews();
            } else {
              vp.clearSnapFeedback();
            }

            if (_hasDraggedDuringCurrentGesture) {
              ui.setShowPropertyInspector(false);
            }
            ui.setIsDraggingEntity(false);

            _draggedCornerOriginal = null;
            _draggedCornerInitialOriginWorld = null;
            _draggedCornerHandles = [];
            _activeCornerMergeKey = null;
            _draggedOpening = null;
            _draggedObject = null;
            _draggedObjectStartWorld = null;
            _draggedConstructive = null;
            _draggedElectricalItem = null;
            _draggedEngineeringItem = null;
            _draggedEngineeringLastWorld = null;
            _draggedZone = null;
            _draggedZoneVertexIndex = null;
            _underlayDragStartWorld = null;
            _underlayInitialOffset = null;
          },
          child: SizedBox.expand(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([docStore, ui]),
                    builder: (_, _) => CustomPaint(
                      painter: Cad2DPainter(
                        documentStore: docStore,
                        viewportStore: vp,
                        selectionStore: sel,
                        uiChromeStore: ui,
                        assetListenable: catalog,
                        resolveImage: catalog.getFullResIfLoaded,
                        assetEpochProvider: () => catalog.fullResEpoch,
                        underlayImageProvider: () =>
                            widget.controller.underlayImage,
                        underlayEpochProvider: () =>
                            widget.controller.underlayImageEpoch,
                        renderCache: _renderCache,
                      ),
                    ),
                  ),
                ),
                ListenableBuilder(
                  listenable: Listenable.merge([vp, ui, docStore]),
                  builder: (_, _) => _buildNumericHudPill(
                    vp: vp,
                    ui: ui,
                    doc: docStore.document,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNumericHudPill({
    required ViewportStore vp,
    required UiChromeStore ui,
    required ProjectDocument doc,
  }) {
    if (ui.is3DMode) return const SizedBox.shrink();
    final tool = ui.selectedTool;
    final bool hasPreview = vp.previewStart != null &&
        (tool == EditorTool.drawWall ||
            tool == EditorTool.drawRoomBox ||
            tool == EditorTool.drawHeatedFloorZone ||
            tool == EditorTool.drawDimension);
    final bool hasDrag = vp.isNumericDragActive;
    if (!hasPreview && !hasDrag) return const SizedBox.shrink();
    if (_isMobileTouch && !hasDrag) {
      final pEnd = vp.previewEnd;
      if (pEnd == null || (pEnd - vp.previewStart!).distance < 3.0) {
        return const SizedBox.shrink();
      }
    }

    final unit = doc.unitFormat;
    final unitSuffix = unit == UnitFormat.millimeters ? 'мм' : 'м';
    final int activeField = vp.numericActiveField;
    final String bufA = vp.numericPrimaryBuffer;
    final String bufB = vp.numericSecondaryBuffer;

    String primaryDisplay;
    String secondaryDisplay;
    String labelA;
    String labelB;

    if (hasDrag) {
      labelA = 'Δ';
      labelB = '';
      primaryDisplay = bufA.isNotEmpty
          ? '$bufA $unitSuffix'
          : (vp.activeNumericDragOriginWorld != null && vp.cursorWorldPos != null)
              ? UnitFormatter.formatLength(
                  (vp.cursorWorldPos! - vp.activeNumericDragOriginWorld!)
                          .distance /
                      100.0,
                  unit,
                )
              : '0 $unitSuffix';
      secondaryDisplay = '';
    } else if (tool == EditorTool.drawRoomBox ||
        tool == EditorTool.drawHeatedFloorZone) {
      labelA = 'W';
      labelB = 'H';
      final delta = (vp.previewEnd ?? vp.previewStart!) - vp.previewStart!;
      primaryDisplay = bufA.isNotEmpty
          ? '$bufA $unitSuffix'
          : UnitFormatter.formatLength(delta.dx.abs() / 100.0, unit);
      secondaryDisplay = bufB.isNotEmpty
          ? '$bufB $unitSuffix'
          : UnitFormatter.formatLength(delta.dy.abs() / 100.0, unit);
    } else {
      labelA = 'L';
      labelB = '∠';
      final delta = (vp.previewEnd ?? vp.previewStart!) - vp.previewStart!;
      final deg =
          (math.atan2(delta.dy, delta.dx) * 180.0 / math.pi).toStringAsFixed(0);
      primaryDisplay = bufA.isNotEmpty
          ? '$bufA $unitSuffix'
          : UnitFormatter.formatLength(delta.distance / 100.0, unit);
      secondaryDisplay = bufB.isNotEmpty ? '$bufB°' : '$deg°';
    }

    final anchorScreen = vp.cursorScreenPos ??
        (vp.previewEnd != null
            ? vp.previewEnd! * vp.canvasScale + vp.canvasOffset
            : const Offset(260, 200));
    final vpSize = vp.viewportSize;
    final maxLeft = math.max(24.0, (vpSize.width > 100 ? vpSize.width : 1280.0) - 230.0);
    final maxTop = math.max(70.0, (vpSize.height > 100 ? vpSize.height : 720.0) - 120.0);
    final left = (anchorScreen.dx + 18.0).clamp(16.0, maxLeft);
    final top = (anchorScreen.dy - 46.0).clamp(68.0, maxTop);

    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        child: Container(
          key: const ValueKey('numeric_hud_pill'),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A).withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: vp.hasNumericInput
                  ? const Color(0xFF0D99FF)
                  : const Color(0xFF334155),
              width: vp.hasNumericInput ? 1.5 : 1.0,
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _HudChip(
                label: labelA,
                value: primaryDisplay,
                active: activeField == 0,
              ),
              if (labelB.isNotEmpty) ...[
                const SizedBox(width: 6),
                _HudChip(
                  label: labelB,
                  value: secondaryDisplay,
                  active: activeField == 1,
                ),
              ],
              if (!_isMobileTouch) ...[
                const SizedBox(width: 6),
                const Text(
                  'Tab | Enter',
                  style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HudChip extends StatelessWidget {
  final String label;
  final String value;
  final bool active;

  const _HudChip({
    required this.label,
    required this.value,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: active
            ? const Color(0xFF0D99FF).withValues(alpha: 0.25)
            : const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: active ? const Color(0xFF38BDF8) : Colors.transparent,
        ),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          color: active ? Colors.white : const Color(0xFFCBD5E1),
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
