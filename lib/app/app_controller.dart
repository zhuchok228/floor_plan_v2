import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' show Offset;

import '../core/geometry/electrical_snap.dart';
import '../core/geometry/segment_ops.dart';
import '../core/geometry/validation_service.dart';
import '../core/geometry/vec2.dart';
import '../core/units/unit_formatter.dart';
import '../domain/commands/block_commands.dart';
import '../domain/commands/cad_command.dart';
import '../domain/commands/constructive_commands.dart';
import '../domain/commands/document_commands.dart';
import '../domain/commands/electrical_commands.dart';
import '../domain/commands/engineering_commands.dart';
import '../domain/commands/object_commands.dart';
import '../domain/commands/opening_commands.dart';
import '../domain/commands/wall_commands.dart';
import '../domain/models/custom_block.dart';
import '../domain/models/dimension_line.dart';
import '../domain/models/editor_enums.dart';
import '../domain/models/electrical_item.dart';
import '../domain/models/interior_object.dart';
import '../domain/models/project_document.dart';
import '../domain/models/project_snapshot.dart';
import '../domain/models/underlay_config.dart';
import '../domain/models/wall.dart';
import '../features/electrical_pro/electrical_pro_calculator.dart';
import '../features/estimate/snapshot_comparison.dart';
import '../platform/platform_adapter.dart';
import '../services/assets/asset_catalog_service.dart';
import '../services/assets/mesh_loader_service.dart';
import '../services/persistence/project_serializer.dart';
import 'document_store.dart';
import 'selection_store.dart';
import 'ui_chrome_store.dart';
import 'viewport_store.dart';

class AppController {
  final DocumentStore docStore;
  final SelectionStore selectionStore;
  final ViewportStore viewportStore;
  final UiChromeStore uiStore;
  final AssetCatalogService assetCatalog;
  final MeshLoaderService meshLoader;

  ui.Image? _underlayImage;
  String? _underlayImageKey;
  int _underlayImageEpoch = 0;
  bool _disposed = false;
  late EditorTool _lastUiTool;

  AppController({
    DocumentStore? docStore,
    SelectionStore? selectionStore,
    ViewportStore? viewportStore,
    UiChromeStore? uiStore,
    AssetCatalogService? assetCatalog,
    MeshLoaderService? meshLoader,
  })  : docStore = docStore ?? DocumentStore(),
        selectionStore = selectionStore ?? SelectionStore(),
        viewportStore = viewportStore ?? ViewportStore(),
        uiStore = uiStore ?? UiChromeStore(),
        assetCatalog = assetCatalog ?? AssetCatalogService(),
        meshLoader = meshLoader ?? MeshLoaderService() {
    _lastUiTool = this.uiStore.selectedTool;
    this.uiStore.addListener(_onUiStoreChanged);
  }

  void _onUiStoreChanged() {
    if (_disposed) return;
    if (uiStore.selectedTool != _lastUiTool) {
      _lastUiTool = uiStore.selectedTool;
      viewportStore.clearPreviews();
    }
  }

  ui.Image? get underlayImage => _underlayImage;
  int get underlayImageEpoch => _underlayImageEpoch;

  Future<void> initialize() async {
    await assetCatalog.initializeManifest();
    try {
      final outcome = await docStore.autosaveService.loadProject();
      if (outcome.document != null) {
        docStore.replaceDocument(
          outcome.document!,
          clearHistory: true,
          persistNow: false,
        );
        uiStore.setShowGrid(outcome.document!.snapSettings.snapToGrid);
        uiStore.setRenovationPhaseFilter(outcome.document!.renovationPhaseFilter);
      }
    } catch (_) {}

    preloadAssetsForDocument(docStore.document);
    await syncUnderlayImage();
    uiStore.setLoading(false);
    unawaited(loadCustomBlocksFromStorage());
  }

  static const String customBlocksStorageKey = 'floor_plan_custom_blocks_v1';

  Future<void> loadCustomBlocksFromStorage() async {
    try {
      final raw = await PlatformAdapter.loadLocalStorage(customBlocksStorageKey);
      if (raw == null || raw.isEmpty || _disposed) return;
      final list = jsonDecode(raw);
      if (list is! List) return;
      final existingIds =
          docStore.document.customBlocks.map((b) => b.id).toSet();
      bool added = false;
      for (final item in list) {
        if (item is Map) {
          final b = CustomBlock.fromJson(Map<String, dynamic>.from(item));
          if (!existingIds.contains(b.id)) {
            docStore.document.customBlocks.add(b);
            existingIds.add(b.id);
            added = true;
          }
        }
      }
      if (added && !_disposed) {
        docStore.mutateAndBump(persistNow: false);
      }
    } catch (_) {}
  }

  Future<void> _persistCustomBlocksToStorage() async {
    try {
      final encoded = jsonEncode(
        docStore.document.customBlocks.map((b) => b.toJson()).toList(),
      );
      await PlatformAdapter.saveLocalStorage(customBlocksStorageKey, encoded);
    } catch (_) {}
  }

  Future<CustomBlock?> saveSelectionAsCustomBlock(String name) async {
    final doc = docStore.document;
    final objs = selectionStore.resolveSelectedObjects(doc).toList();
    final elecs = selectionStore.resolveSelectedElectrical(doc).toList();
    if (objs.isEmpty && elecs.isEmpty) return null;

    final pts = <Vec2>[
      for (final o in objs) o.position,
      for (final e in elecs) e.position,
    ];
    final cx = pts.fold<double>(0.0, (s, p) => s + p.x) / pts.length;
    final cy = pts.fold<double>(0.0, (s, p) => s + p.y) / pts.length;
    final centroid = Vec2(cx, cy);

    final relObjs = [
      for (final o in objs)
        InteriorObject(
          category: o.category,
          name: o.name,
          position: o.position - centroid,
          widthMeters: o.widthMeters,
          depthMeters: o.depthMeters,
          heightMeters: o.heightMeters,
          rotationDeg: o.rotationDeg,
          textureId: o.textureId,
          model3dPath: o.model3dPath,
          previewImagePath: o.previewImagePath,
        ),
    ];
    final relElecs = [
      for (final e in elecs)
        ElectricalItem(
          sideSign: e.sideSign,
          circuitGroupId: e.circuitGroupId,
          name: e.name,
          type: e.type,
          subType: e.subType,
          position: e.position - centroid,
          heightFromFloorMm: e.heightFromFloorMm,
          rotationDeg: e.rotationDeg,
          groupLabel: e.groupLabel,
          showLabel: e.showLabel,
        ),
    ];

    final block = CustomBlock(
      name: name.trim().isEmpty ? 'Сборка ${doc.customBlocks.length + 1}' : name.trim(),
      objects: relObjs,
      electricalItems: relElecs,
    );
    docStore.execute(SaveCustomBlockCommand(block));
    await _persistCustomBlocksToStorage();
    return block;
  }

  void insertCustomBlock(CustomBlock block, {Vec2? center}) {
    final vp = viewportStore;
    final target = center ??
        (vp.viewportSize.width > 50
            ? Vec2(
                vp
                    .screenToWorld(
                      Offset(vp.viewportSize.width / 2, vp.viewportSize.height / 2),
                    )
                    .dx,
                vp
                    .screenToWorld(
                      Offset(vp.viewportSize.width / 2, vp.viewportSize.height / 2),
                    )
                    .dy,
              )
            : const Vec2(300, 250));
    final cmd = InsertCustomBlockCommand(block: block, targetCenter: target);
    docStore.execute(cmd);
    if (cmd.insertedObjectIds.isNotEmpty || cmd.insertedElectricalIds.isNotEmpty) {
      selectionStore.setMultiSelection(
        objectIds: cmd.insertedObjectIds.toSet(),
        electricalIds: cmd.insertedElectricalIds.toSet(),
      );
    }
  }

  ProjectSnapshot saveNamedSnapshot(String name) {
    final snap = SnapshotMetrics.createSnapshot(
      docStore.document,
      name: name.trim().isEmpty
          ? 'Вариант ${docStore.document.snapshots.length + 1}'
          : name.trim(),
    );
    docStore.execute(SaveProjectSnapshotCommand(snap));
    return snap;
  }

  void restoreProjectSnapshot(ProjectSnapshot snap) {
    final decoded = ProjectSerializer.decodeDocument(jsonEncode(snap.documentJson));
    docStore.execute(
      RestoreProjectSnapshotCommand(
        targetDocument: decoded,
        snapshotName: snap.name,
      ),
    );
    selectionStore.clearAll();
    viewportStore.clearPreviews();
    preloadAssetsForDocument(docStore.document);
    syncUnderlayImage();
  }

  void toggle3DLightForSwitch(ElectricalItem sw) {
    final doc = docStore.document;
    final allLightIds = <String>{
      for (final e in doc.electricalItems)
        if (e.type == ElectricalType.light) e.id,
    };
    if (allLightIds.isEmpty) return;

    final linkedLights =
        ElectricalProCalculator.resolveLinkedLightsForSwitch(doc, sw);
    final Set<String> targetLightIds;
    if (linkedLights.isNotEmpty) {
      targetLightIds = {for (final lt in linkedLights) lt.id};
    } else {
      final grp = ElectricalProCalculator.inferCircuitGroupCode(sw);
      targetLightIds = {
        for (final e in doc.electricalItems)
          if (e.type == ElectricalType.light &&
              ElectricalProCalculator.inferCircuitGroupCode(e) == grp)
            e.id,
      };
    }
    if (targetLightIds.isEmpty) return;

    docStore.execute(
      ToggleLightGroupCommand(
        targetKeys: targetLightIds,
        allGroupKeys: allLightIds,
      ),
    );
  }

  void preloadAssetsForDocument(ProjectDocument doc) {
    assetCatalog.preloadFullResForDocument(doc);
    meshLoader.preloadForDocument(doc);
  }

  Future<void> syncUnderlayImage() async {
    if (_disposed) return;
    final underlay = docStore.document.underlay;
    if (underlay == null || !underlay.hasImage) {
      if (_underlayImage != null || _underlayImageKey != null) {
        _underlayImage?.dispose();
        _underlayImage = null;
        _underlayImageKey = null;
        _underlayImageEpoch++;
        uiStore.bumpVersion();
      }
      return;
    }

    final nextKey = underlay.cacheKey;
    if (nextKey == _underlayImageKey && _underlayImage != null) {
      return;
    }

    try {
      final bytes = underlay.decodeBytes();
      if (bytes == null || bytes.isEmpty) return;
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (_disposed) {
        frame.image.dispose();
        return;
      }
      _underlayImage?.dispose();
      _underlayImage = frame.image;
      _underlayImageKey = nextKey;
      _underlayImageEpoch++;
      uiStore.bumpVersion();
    } catch (_) {
      // Ignore corrupt image payloads gracefully
    }
  }

  Future<bool> pickAndSetUnderlayImage() async {
    final bytes = await PlatformAdapter.pickImageBytes();
    if (bytes == null || bytes.isEmpty) return false;
    final b64 = base64Encode(bytes);
    final config = UnderlayConfig(
      base64Bytes: b64,
      sourceLabel: 'План БТИ / Фото',
      opacity: docStore.document.underlay?.opacity ?? 0.45,
      rotationDeg: 0.0,
      scaleCmPerPx: 1.0,
      offsetWorld: const Vec2(50, 50),
      locked: false,
      highContrastBw: docStore.document.underlay?.highContrastBw ?? false,
      visible: true,
    );
    docStore.execute(SetUnderlayCommand(config));
    await syncUnderlayImage();
    return true;
  }

  void updateUnderlayConfig(
    UnderlayConfig? nextConfig, {
    String? mergeKey,
  }) {
    docStore.execute(SetUnderlayCommand(nextConfig, mergeKey: mergeKey));
    syncUnderlayImage();
  }

  void setRenovationPhaseFilter(RenovationPhaseFilter phase) {
    uiStore.setRenovationPhaseFilter(phase);
    if (docStore.document.renovationPhaseFilter != phase) {
      docStore.document.renovationPhaseFilter = phase;
      docStore.document.rebuildAutoZones();
      docStore.mutateAndBump(persistNow: false);
    }
  }

  void undo() {
    if (docStore.undo()) {
      selectionStore.pruneMissing(docStore.document);
      uiStore.setShowGrid(docStore.document.snapSettings.snapToGrid);
      uiStore.setRenovationPhaseFilter(docStore.document.renovationPhaseFilter);
      syncUnderlayImage();
    }
  }

  void redo() {
    if (docStore.redo()) {
      selectionStore.pruneMissing(docStore.document);
      uiStore.setShowGrid(docStore.document.snapSettings.snapToGrid);
      uiStore.setRenovationPhaseFilter(docStore.document.renovationPhaseFilter);
      syncUnderlayImage();
    }
  }

  void loadTemplate(ProjectDocument templateDoc) {
    docStore.execute(LoadTemplateCommand(templateDoc));
    selectionStore.clearAll();
    viewportStore.clearPreviews();
    preloadAssetsForDocument(docStore.document);
    syncUnderlayImage();
    fitPlanToScreen();
  }

  void deleteWalls(Set<String> wallIds) {
    if (wallIds.isEmpty) return;
    docStore.execute(DeleteWallsCommand(wallIds));
    selectionStore.pruneMissing(docStore.document);
  }

  void deleteSelection() {
    final doc = docStore.document;
    final wallIds = <String>{...selectionStore.selectedWallIds};
    final openingIds = <String>{...selectionStore.selectedOpeningIds};
    final objectIds = <String>{...selectionStore.selectedObjectIds};
    final electricalIds = <String>{...selectionStore.selectedElectricalIds};
    final dimensionIds = <String>{...selectionStore.selectedDimensionIds};
    final constructiveIds = <String>{...selectionStore.selectedConstructiveIds};
    final engineeringIds = <String>{...selectionStore.selectedEngineeringIds};
    final heatedFloorIds = <String>{...selectionStore.selectedHeatedFloorIds};

    if (selectionStore.primaryWallId != null) {
      wallIds.add(selectionStore.primaryWallId!);
    }
    if (selectionStore.primaryOpeningId != null) {
      openingIds.add(selectionStore.primaryOpeningId!);
    }
    if (selectionStore.primaryObjectId != null) {
      objectIds.add(selectionStore.primaryObjectId!);
    }
    if (selectionStore.primaryElectricalId != null) {
      electricalIds.add(selectionStore.primaryElectricalId!);
    }
    if (selectionStore.primaryDimensionId != null) {
      dimensionIds.add(selectionStore.primaryDimensionId!);
    }
    if (selectionStore.primaryConstructiveId != null) {
      constructiveIds.add(selectionStore.primaryConstructiveId!);
    }
    if (selectionStore.primaryEngineeringId != null) {
      engineeringIds.add(selectionStore.primaryEngineeringId!);
    }
    if (selectionStore.primaryHeatedFloorId != null) {
      heatedFloorIds.add(selectionStore.primaryHeatedFloorId!);
    }

    final nonEmptyGroups = [
      wallIds.isNotEmpty,
      openingIds.isNotEmpty,
      objectIds.isNotEmpty,
      electricalIds.isNotEmpty,
      dimensionIds.isNotEmpty,
      constructiveIds.isNotEmpty,
      engineeringIds.isNotEmpty,
      heatedFloorIds.isNotEmpty,
    ].where((b) => b).length;

    if (nonEmptyGroups == 0) return;

    if (nonEmptyGroups > 1 || dimensionIds.isNotEmpty) {
      docStore.execute(
        BatchDeleteSelectionCommand(
          wallIds: wallIds,
          openingIds: openingIds,
          objectIds: objectIds,
          electricalIds: electricalIds,
          dimensionIds: dimensionIds,
          constructiveIds: constructiveIds,
          engineeringIds: engineeringIds,
          heatedFloorIds: heatedFloorIds,
        ),
      );
    } else if (wallIds.isNotEmpty) {
      docStore.execute(DeleteWallsCommand(wallIds));
    } else if (openingIds.isNotEmpty) {
      docStore.execute(BatchDeleteSelectionCommand(openingIds: openingIds));
    } else if (objectIds.isNotEmpty) {
      docStore.execute(BatchDeleteSelectionCommand(objectIds: objectIds));
    } else if (electricalIds.isNotEmpty) {
      docStore.execute(DeleteElectricalCommand(electricalIds));
    } else if (constructiveIds.isNotEmpty) {
      docStore.execute(DeleteConstructivesCommand(constructiveIds));
    } else if (engineeringIds.isNotEmpty) {
      docStore.execute(DeleteEngineeringItemsCommand(engineeringIds));
    } else if (heatedFloorIds.isNotEmpty) {
      docStore.execute(DeleteHeatedFloorZonesCommand(heatedFloorIds));
    } else {
      docStore.execute(
        BatchDeleteSelectionCommand(
          wallIds: wallIds,
          openingIds: openingIds,
          objectIds: objectIds,
          electricalIds: electricalIds,
          dimensionIds: dimensionIds,
          constructiveIds: constructiveIds,
          engineeringIds: engineeringIds,
          heatedFloorIds: heatedFloorIds,
        ),
      );
    }

    selectionStore.clearAll();
    selectionStore.pruneMissing(doc);
  }

  void applyFreeformDimensions() {
    final doc = docStore.document;
    if (doc.walls.isEmpty) return;

    final wallLengths = uiStore.freeformWallLengths;
    final walls = List<Wall>.from(doc.walls);
    if (walls.isEmpty) return;

    Vec2 curPt = walls.first.start;
    final newWalls = <Wall>[];

    for (int i = 0; i < walls.length; i++) {
      final w = walls[i];
      final targetLenCm = (wallLengths[w.id] ?? (w.lengthInMeters * 1000.0)) / 10.0;
      final curVec = w.end - w.start;
      final curLen = curVec.length;
      final dir = curLen > 0.01 ? curVec / curLen : const Vec2(1, 0);

      final endPt = curPt + dir * targetLenCm;
      final updatedWall = w.clone()
        ..start = curPt
        ..end = endPt;
      newWalls.add(updatedWall);
      curPt = endPt;
    }

    final wasClosed = (walls.last.end - walls.first.start).length < 35.0;
    if (wasClosed && newWalls.length >= 3) {
      newWalls.last.end = newWalls.first.start;
    }

    docStore.execute(
      CompositeCommand(
        [
          DeleteWallsCommand(walls.map((w) => w.id).toSet()),
          for (final nw in newWalls) AddWallCommand(nw),
        ],
        description: 'Построить чертёж по размерам свободной планировки',
      ),
    );
    docStore.document.rebuildAutoZones();
    docStore.mutateAndBump(persistNow: true);
    uiStore.cancelFreeformMode();
  }

  void clearProject() {
    docStore.execute(ClearProjectCommand());
    selectionStore.clearAll();
    viewportStore.clearPreviews();
    syncUnderlayImage();
  }

  void fitPlanToScreen() {
    if (uiStore.is3DMode) {
      viewportStore.reset3DCamera();
      return;
    }

    final doc = docStore.document;
    if (doc.walls.isEmpty &&
        doc.objects.isEmpty &&
        doc.zones.isEmpty &&
        doc.constructiveElements.isEmpty) {
      viewportStore.set2DTransform(
        offset: const Offset(120, 140),
        scale: 0.85,
      );
      return;
    }

    double minX = 999999, minY = 999999, maxX = -999999, maxY = -999999;
    for (final w in doc.walls) {
      minX = math.min(minX, math.min(w.start.x, w.end.x));
      minY = math.min(minY, math.min(w.start.y, w.end.y));
      maxX = math.max(maxX, math.max(w.start.x, w.end.x));
      maxY = math.max(maxY, math.max(w.start.y, w.end.y));
    }
    for (final o in doc.objects) {
      final hw = (o.widthMeters * 100.0) / 2.0;
      final hd = (o.depthMeters * 100.0) / 2.0;
      minX = math.min(minX, o.position.x - hw);
      minY = math.min(minY, o.position.y - hd);
      maxX = math.max(maxX, o.position.x + hw);
      maxY = math.max(maxY, o.position.y + hd);
    }
    for (final c in doc.constructiveElements) {
      minX = math.min(minX, c.position.x - c.widthCm / 2.0);
      minY = math.min(minY, c.position.y - c.depthCm / 2.0);
      maxX = math.max(maxX, c.position.x + c.widthCm / 2.0);
      maxY = math.max(maxY, c.position.y + c.depthCm / 2.0);
    }
    for (final z in doc.zones) {
      for (final p in z.polygon) {
        minX = math.min(minX, p.x);
        minY = math.min(minY, p.y);
        maxX = math.max(maxX, p.x);
        maxY = math.max(maxY, p.y);
      }
    }
    if (minX > maxX) return;

    final vp = viewportStore.viewportSize;
    final viewW = vp.width > 100 ? vp.width : 1200.0;
    final viewH = vp.height > 100 ? vp.height : 800.0;
    final contentW = math.max(100.0, maxX - minX);
    final contentH = math.max(100.0, maxY - minY);
    final nextScale =
        math.min((viewW - 260) / contentW, (viewH - 220) / contentH)
            .clamp(0.25, 2.2);
    final center = Offset((minX + maxX) / 2.0, (minY + maxY) / 2.0);
    viewportStore.set2DTransform(
      scale: nextScale,
      offset: Offset(viewW / 2.0, viewH / 2.0) - center * nextScale,
    );
  }

  void toggleGrid() {
    final next = !uiStore.showGrid;
    uiStore.setShowGrid(next);
    docStore.document.snapSettings.snapToGrid = next;
    docStore.mutateAndBump();
  }

  /// Computes live numeric preview end offset while user is typing in HUD.
  Offset? computeNumericPreviewEnd() {
    final start = viewportStore.previewStart;
    if (start == null) return null;
    final unit = docStore.document.unitFormat;
    final currentEnd = viewportStore.previewEnd ?? (start + const Offset(100, 0));

    if (uiStore.selectedTool == EditorTool.drawRoomBox) {
      final rawW = viewportStore.parseNumericPrimary();
      final rawH = viewportStore.parseNumericSecondary();
      final delta = currentEnd - start;
      final signX = delta.dx < -1e-3 ? -1.0 : 1.0;
      final signY = delta.dy < -1e-3 ? -1.0 : 1.0;
      final wCm = (rawW != null && rawW > 0)
          ? UnitFormatter.parseInputToMeters(
                viewportStore.numericPrimaryBuffer,
                unit,
              ) *
              100.0
          : math.max(10.0, delta.dx.abs());
      final hCm = (rawH != null && rawH > 0)
          ? UnitFormatter.parseInputToMeters(
                viewportStore.numericSecondaryBuffer,
                unit,
              ) *
              100.0
          : math.max(10.0, delta.dy.abs());
      return start + Offset(signX * wCm, signY * hCm);
    }

    final rawLen = viewportStore.parseNumericPrimary();
    final rawAngle = viewportStore.parseNumericSecondary();
    final delta = currentEnd - start;
    final baseLen = delta.distance > 1.0 ? delta.distance : 100.0;
    final lenCm = (rawLen != null && rawLen > 0)
        ? UnitFormatter.parseInputToMeters(
              viewportStore.numericPrimaryBuffer,
              unit,
            ) *
            100.0
        : baseLen;
    final angleRad = rawAngle != null
        ? rawAngle * math.pi / 180.0
        : (delta.distance > 1e-3 ? math.atan2(delta.dy, delta.dx) : 0.0);
    return start + Offset(math.cos(angleRad), math.sin(angleRad)) * lenCm;
  }

  bool commitNumericInput() {
    final unit = docStore.document.unitFormat;

    if (viewportStore.activeNumericDragCommit != null) {
      final parsedM = UnitFormatter.parseInputToMeters(
        viewportStore.numericPrimaryBuffer,
        unit,
      );
      if (parsedM <= 0.0) return false;
      final distCm = parsedM * 100.0;
      final commitFn = viewportStore.activeNumericDragCommit!;
      commitFn(distCm);
      viewportStore.clearNumericInput();
      return true;
    }

    final start = viewportStore.previewStart;
    if (start == null) return false;

    final tool = uiStore.selectedTool;
    if (tool == EditorTool.drawWall) {
      final parsedLenM = UnitFormatter.parseInputToMeters(
        viewportStore.numericPrimaryBuffer,
        unit,
      );
      final rawAngle = viewportStore.parseNumericSecondary();
      if (parsedLenM <= 0.0 && rawAngle == null) return false;

      final currentEnd = viewportStore.previewEnd ?? (start + const Offset(100, 0));
      final delta = currentEnd - start;
      final lenCm = parsedLenM > 0.0 ? parsedLenM * 100.0 : delta.distance;
      if (lenCm < 1.0) return false;

      final angleRad = rawAngle != null
          ? rawAngle * math.pi / 180.0
          : (delta.distance > 1e-3 ? math.atan2(delta.dy, delta.dx) : 0.0);
      final end = start + Offset(math.cos(angleRad), math.sin(angleRad)) * lenCm;

      final newWall = Wall(
        Vec2(start.dx, start.dy),
        Vec2(end.dx, end.dy),
        thicknessCm: uiStore.currentThicknessCm,
      );
      docStore.execute(AddWallCommand(newWall));

      // Check if closed loop with any existing wall endpoint
      final endVec = Vec2(end.dx, end.dy);
      final closedLoop = docStore.document.walls.any((w) {
        if (w.id == newWall.id) return false;
        return (w.start - endVec).length < 15.0 ||
            (w.end - endVec).length < 15.0;
      });
      if (closedLoop) {
        viewportStore.clearPreviews();
      } else {
        viewportStore.clearNumericInput();
        viewportStore.setPreviewSegment(
          start: end,
          end: end + Offset(math.cos(angleRad), math.sin(angleRad)) * 100.0,
        );
      }
      return true;
    }

    if (tool == EditorTool.drawRoomBox) {
      final wM = UnitFormatter.parseInputToMeters(
        viewportStore.numericPrimaryBuffer,
        unit,
      );
      final hM = UnitFormatter.parseInputToMeters(
        viewportStore.numericSecondaryBuffer,
        unit,
      );
      final currentEnd = viewportStore.previewEnd ?? (start + const Offset(100, 100));
      final delta = currentEnd - start;
      final signX = delta.dx < -1e-3 ? -1.0 : 1.0;
      final signY = delta.dy < -1e-3 ? -1.0 : 1.0;

      final wCm = wM > 0.0 ? wM * 100.0 : delta.dx.abs();
      final hCm = hM > 0.0 ? hM * 100.0 : delta.dy.abs();
      if (wCm < 10.0 || hCm < 10.0) return false;

      final end = start + Offset(signX * wCm, signY * hCm);
      final rect = Rect2.fromPoints(
        Vec2(start.dx, start.dy),
        Vec2(end.dx, end.dy),
      );
      docStore.execute(
        AddRoomBoxCommand.fromInteriorRect(
          rect,
          thicknessCm: uiStore.currentThicknessCm,
        ),
      );
      viewportStore.clearPreviews();
      return true;
    }

    if (tool == EditorTool.drawDimension) {
      final parsedLenM = UnitFormatter.parseInputToMeters(
        viewportStore.numericPrimaryBuffer,
        unit,
      );
      final rawAngle = viewportStore.parseNumericSecondary();
      if (parsedLenM <= 0.0 && rawAngle == null) return false;

      final currentEnd = viewportStore.previewEnd ?? (start + const Offset(100, 0));
      final delta = currentEnd - start;
      final lenCm = parsedLenM > 0.0 ? parsedLenM * 100.0 : delta.distance;
      if (lenCm < 1.0) return false;

      final angleRad = rawAngle != null
          ? rawAngle * math.pi / 180.0
          : (delta.distance > 1e-3 ? math.atan2(delta.dy, delta.dx) : 0.0);
      final end = start + Offset(math.cos(angleRad), math.sin(angleRad)) * lenCm;
      docStore.execute(
        AddDimensionCommand(
          CustomDimensionLine(
            Vec2(start.dx, start.dy),
            Vec2(end.dx, end.dy),
          ),
        ),
      );
      viewportStore.clearPreviews();
      return true;
    }

    return false;
  }

  /// Aligns selected InteriorObjects and/or ElectricalItems along [mode]:
  /// `'left'`, `'centerX'`, `'right'`, `'top'`, `'centerY'`, `'bottom'`.
  bool alignSelection(String mode) {
    final doc = docStore.document;
    final objs = selectionStore.resolveSelectedObjects(doc).toList();
    final elecs = selectionStore.resolveSelectedElectrical(doc).toList();
    if (objs.length + elecs.length < 2) return false;

    final xs = <double>[
      for (final o in objs) o.position.x,
      for (final e in elecs) e.position.x,
    ];
    final ys = <double>[
      for (final o in objs) o.position.y,
      for (final e in elecs) e.position.y,
    ];

    final minX = xs.reduce(math.min);
    final maxX = xs.reduce(math.max);
    final avgX = xs.reduce((a, b) => a + b) / xs.length;
    final minY = ys.reduce(math.min);
    final maxY = ys.reduce(math.max);
    final avgY = ys.reduce((a, b) => a + b) / ys.length;

    final cmds = <CadCommand>[];
    if (objs.isNotEmpty) {
      final targets = <String, ({Vec2 position, double rotationDeg})>{};
      for (final o in objs) {
        final nx = switch (mode) {
          'left' => minX,
          'centerX' => avgX,
          'right' => maxX,
          _ => o.position.x,
        };
        final ny = switch (mode) {
          'top' => minY,
          'centerY' => avgY,
          'bottom' => maxY,
          _ => o.position.y,
        };
        targets[o.id] = (position: Vec2(nx, ny), rotationDeg: o.rotationDeg);
      }
      cmds.add(TransformObjectsCommand(targets: targets));
    }

    for (final e in elecs) {
      final nx = switch (mode) {
        'left' => minX,
        'centerX' => avgX,
        'right' => maxX,
        _ => e.position.x,
      };
      final ny = switch (mode) {
        'top' => minY,
        'centerY' => avgY,
        'bottom' => maxY,
        _ => e.position.y,
      };
      cmds.add(
        UpdateElectricalCommand(
          itemId: e.id,
          position: Vec2(nx, ny),
        ),
      );
    }

    docStore.execute(
      CompositeCommand(cmds, description: 'Выровнять выделенные элементы'),
    );
    return true;
  }

  /// Evenly distributes 3+ selected items horizontally or vertically.
  bool distributeSelection({required bool horizontal}) {
    final doc = docStore.document;
    final objs = selectionStore.resolveSelectedObjects(doc).toList();
    final elecs = selectionStore.resolveSelectedElectrical(doc).toList();
    final total = objs.length + elecs.length;
    if (total < 3) return false;

    final items = <({bool isObj, String id, Vec2 pos, double rot})>[
      for (final o in objs)
        (isObj: true, id: o.id, pos: o.position, rot: o.rotationDeg),
      for (final e in elecs)
        (isObj: false, id: e.id, pos: e.position, rot: e.rotationDeg),
    ];
    items.sort((a, b) => horizontal
        ? a.pos.x.compareTo(b.pos.x)
        : a.pos.y.compareTo(b.pos.y));

    final firstVal = horizontal ? items.first.pos.x : items.first.pos.y;
    final lastVal = horizontal ? items.last.pos.x : items.last.pos.y;
    final step = (lastVal - firstVal) / (items.length - 1);

    final objTargets = <String, ({Vec2 position, double rotationDeg})>{};
    final cmds = <CadCommand>[];

    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      final targetCoord = firstVal + step * i;
      final nextPos = horizontal
          ? Vec2(targetCoord, item.pos.y)
          : Vec2(item.pos.x, targetCoord);
      if (item.isObj) {
        objTargets[item.id] = (position: nextPos, rotationDeg: item.rot);
      } else {
        cmds.add(UpdateElectricalCommand(itemId: item.id, position: nextPos));
      }
    }
    if (objTargets.isNotEmpty) {
      cmds.insert(0, TransformObjectsCommand(targets: objTargets));
    }

    docStore.execute(
      CompositeCommand(
        cmds,
        description: horizontal
            ? 'Распределить по горизонтали'
            : 'Распределить по вертикали',
      ),
    );
    return true;
  }

  /// Snaps selected furniture objects flush against their nearest wall face.
  bool snapSelectedFurnitureToWall() {
    final doc = docStore.document;
    if (doc.walls.isEmpty) return false;
    final objs = <InteriorObject>[
      ...selectionStore.resolveSelectedObjects(doc),
    ];
    final primary = selectionStore.resolvePrimaryObject(doc);
    if (primary != null && !objs.any((o) => o.id == primary.id)) {
      objs.add(primary);
    }
    if (objs.isEmpty) return false;

    final targets = <String, ({Vec2 position, double rotationDeg})>{};
    for (final obj in objs) {
      Wall? bestWall;
      Vec2? bestProj;
      double bestDist = double.infinity;

      for (final w in doc.walls) {
        if (w.status == RenovationStatus.demolish) continue;
        final proj = SegmentOps.projectPointOnSegment(obj.position, w.start, w.end);
        final d = (obj.position - proj).length;
        if (d < bestDist) {
          bestDist = d;
          bestWall = w;
          bestProj = proj;
        }
      }
      if (bestWall == null || bestProj == null) continue;

      final wVec = bestWall.end - bestWall.start;
      final wLen = wVec.length;
      if (wLen < 1.0) continue;
      final dir = wVec / wLen;
      final normA = dir.perp;
      final toObj = obj.position - bestProj;
      final sideSign = toObj.dot(normA) >= 0 ? 1.0 : -1.0;

      final wallHalf = bestWall.thicknessCm / 2.0 +
          (sideSign > 0
              ? bestWall.layersThicknessSideACm
              : bestWall.layersThicknessSideBCm);
      final objHalfDepth = (obj.depthMeters * 100.0) / 2.0;
      final newPos = bestProj + normA * (sideSign * (wallHalf + objHalfDepth));

      // Orient object front away from the wall (+local Y faces into room).
      final wallAngleDeg = math.atan2(dir.y, dir.x) * 180.0 / math.pi;
      final rotDeg = sideSign > 0 ? wallAngleDeg : (wallAngleDeg + 180.0) % 360.0;
      targets[obj.id] = (position: newPos, rotationDeg: rotDeg);
    }

    if (targets.isEmpty) return false;
    docStore.execute(
      TransformObjectsCommand(targets: targets),
    );
    return true;
  }

  /// Aligns 2–5 selected sockets/switches along host wall at exact 71 mm (7.1 cm)
  /// center-to-center modular frame spacing.
  bool assembleSocketBlock71Mm() {
    final doc = docStore.document;
    final items = selectionStore
        .resolveSelectedElectrical(doc)
        .where((e) => e.type != ElectricalType.light)
        .toList();
    if (items.length < 2 || items.length > 5 || doc.walls.isEmpty) {
      return false;
    }

    // Resolve common host wall (or nearest wall to first item).
    Wall? hostWall;
    final firstHostId = items.first.hostWallId;
    if (firstHostId != null) {
      hostWall = doc.wallById(firstHostId);
    }
    if (hostWall == null) {
      double bestDist = double.infinity;
      for (final w in doc.walls) {
        final d = SegmentOps.distanceToSegment(
          items.first.position,
          w.start,
          w.end,
        );
        if (d < bestDist) {
          bestDist = d;
          hostWall = w;
        }
      }
    }
    if (hostWall == null) return false;

    final wallLenCm = (hostWall.end - hostWall.start).length;
    if (wallLenCm < (items.length - 1) * 7.1 + 4.0) return false;

    final wallGeo = hostWall.toGeo();
    final norm = (hostWall.end - hostWall.start).normalized.perp;

    // Sort along wall parameter t.
    final withT = items.map((e) {
      final t = (e.hostWallId == hostWall!.id && e.tAlongWall != null)
          ? e.tAlongWall!
          : SegmentOps.projectTOnSegment(
              e.position,
              hostWall.start,
              hostWall.end,
            );
      return (item: e, t: t);
    }).toList()
      ..sort((a, b) => a.t.compareTo(b.t));

    final tMean = withT.fold<double>(0.0, (s, x) => s + x.t) / withT.length;
    final centerCm = tMean * wallLenCm;
    const spacingCm = 7.1; // 71 mm standard European frame pitch
    final totalSpanCm = (withT.length - 1) * spacingCm;
    final startCm = (centerCm - totalSpanCm / 2.0)
        .clamp(4.0, wallLenCm - totalSpanCm - 4.0);

    final firstProj = SegmentOps.projectPointOnSegment(
      withT.first.item.position,
      hostWall.start,
      hostWall.end,
    );
    final sideSign = withT.first.item.hostWallId == hostWall.id
        ? withT.first.item.sideSign
        : ((withT.first.item.position - firstProj).dot(norm) >= 0 ? 1 : -1);
    final targetHeightMm = withT.first.item.heightFromFloorMm;

    final cmds = <CadCommand>[];
    for (int i = 0; i < withT.length; i++) {
      final sCm = startCm + i * spacingCm;
      final t = (sCm / wallLenCm).clamp(0.01, 0.99);
      final reprojected = ElectricalSnap.reprojectElectricalOnWall(
        host: wallGeo,
        tAlongWall: t,
        sideSign: sideSign,
      );
      cmds.add(
        UpdateElectricalCommand(
          itemId: withT[i].item.id,
          hostWallId: hostWall.id,
          tAlongWall: reprojected.tAlongWall,
          sideSign: sideSign,
          position: reprojected.position,
          rotationDeg: reprojected.rotationDeg,
          heightFromFloorMm: targetHeightMm,
        ),
      );
    }

    docStore.execute(
      CompositeCommand(
        cmds,
        description: 'Собрать блок ${withT.length} постов (71 мм)',
      ),
    );
    return true;
  }

  bool applyValidationFix(ValidationIssue issue) {
    final doc = docStore.document;
    if (issue.fixActionCode == 'flip_door_vertical' &&
        issue.entityIds.isNotEmpty) {
      final doorId = issue.entityIds.first;
      final op = doc.openings.where((o) => o.id == doorId).firstOrNull;
      if (op == null) return false;
      docStore.execute(
        UpdateOpeningCommand(
          openingId: op.id,
          flipVertical: !op.flipVertical,
        ),
      );
      return true;
    }
    if (issue.fixActionCode == 'upgrade_ip44' && issue.entityIds.isNotEmpty) {
      final elId = issue.entityIds.first;
      final el = doc.electricalItems.where((e) => e.id == elId).firstOrNull;
      if (el == null) return false;
      final updated = el.clone()
        ..subType = 'socket_ip44'
        ..name = 'Розетка IP44 (влагозащищённая)';
      final before = doc.clone();
      final idx = doc.electricalItems.indexWhere((e) => e.id == elId);
      if (idx == -1) return false;
      doc.electricalItems[idx] = updated;
      docStore.execute(
        SnapshotCommand(
          before: before,
          after: doc.clone(),
          description: 'Заменить розетку на IP44',
        ),
      );
      return true;
    }
    return false;
  }

  Future<String?> exportJsonFile() async {
    final jsonStr = ProjectSerializer.encode(docStore.document, pretty: true);
    final bytes = Uint8List.fromList(utf8.encode(jsonStr));
    return PlatformAdapter.downloadBytes(
      bytes,
      'floor_plan_${DateTime.now().millisecondsSinceEpoch}.json',
      'application/json',
    );
  }

  Future<bool> importJsonFile() async {
    final content = await PlatformAdapter.pickAndReadJson();
    if (content == null) return false;
    try {
      final parsedDoc = ProjectSerializer.decodeDocument(content);
      final prevDoc = docStore.document.clone();
      docStore.execute(
        _ReplaceDocCommand(before: prevDoc, after: parsedDoc.clone()),
      );
      selectionStore.clearAll();
      viewportStore.clearPreviews();
      uiStore.setShowGrid(parsedDoc.snapSettings.snapToGrid);
      uiStore.setRenovationPhaseFilter(parsedDoc.renovationPhaseFilter);
      preloadAssetsForDocument(docStore.document);
      await syncUnderlayImage();
      return true;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _disposed = true;
    uiStore.removeListener(_onUiStoreChanged);
    _underlayImage?.dispose();
    _underlayImage = null;
    docStore.dispose();
    selectionStore.dispose();
    viewportStore.dispose();
    uiStore.dispose();
    assetCatalog.dispose();
    meshLoader.dispose();
  }
}

class _ReplaceDocCommand extends LoadTemplateCommand {
  final ProjectDocument before;

  _ReplaceDocCommand({
    required this.before,
    required ProjectDocument after,
  }) : super(after);

  @override
  String get description => 'Импорт проекта';

  @override
  void execute(ProjectDocument doc) {
    _applyFullSnapshot(doc, templateState);
  }

  @override
  void undo(ProjectDocument doc) {
    _applyFullSnapshot(doc, before);
  }

  static void _applyFullSnapshot(ProjectDocument target, ProjectDocument src) {
    LoadTemplateCommand.applySnapshot(target, src);
    target.unitFormat = src.unitFormat;
    target.snapSettings = src.snapSettings.clone();
    target.layerSettings = src.layerSettings.clone();
  }
}
