import 'dart:math' as math;
import 'package:uuid/uuid.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/wall_graph.dart';
import 'camera_bookmark.dart';
import 'constructive_element.dart';
import 'custom_block.dart';
import 'dimension_line.dart';
import 'editor_enums.dart';
import 'electrical_item.dart';
import 'electrical_panel_config.dart';
import 'engineering_item.dart';
import 'interior_object.dart';
import 'project_snapshot.dart';
import 'room_zone.dart';
import 'snap_settings.dart';
import 'underlay_config.dart';
import 'wall.dart';
import 'wall_opening.dart';

class ProjectDocument {
  static const int currentSchemaVersion = 6;
  static const Uuid _uuid = Uuid();

  int schemaVersion;
  String projectId;
  DateTime modifiedAt;
  double wallHeightMeters;
  UnitFormat unitFormat;
  CadSnapSettings snapSettings;
  LayerVisibilitySettings layerSettings;
  UnderlayConfig? underlay;
  RenovationPhaseFilter renovationPhaseFilter;
  double northAngleDeg;
  double sunTimeHours;
  final Set<String> activeLightGroupIds;
  bool lightGroupFilterActive;
  String? activeMoodboardId;
  ElectricalPanelConfig electricalPanelConfig;

  final List<Wall> walls;
  final List<RoomZone> zones;
  final List<WallOpening> openings;
  final List<InteriorObject> objects;
  final List<ElectricalItem> electricalItems;
  final List<CustomDimensionLine> customDimensions;
  final List<ConstructiveElement> constructiveElements;
  final List<CameraBookmark> cameraBookmarks;
  final List<EngineeringItem> engineeringItems;
  final List<HeatedFloorZone> heatedFloorZones;
  final List<CustomBlock> customBlocks;
  final List<ProjectSnapshot> snapshots;

  ProjectDocument({
    this.schemaVersion = currentSchemaVersion,
    String? projectId,
    DateTime? modifiedAt,
    this.wallHeightMeters = 2.70,
    this.unitFormat = UnitFormat.millimeters,
    CadSnapSettings? snapSettings,
    LayerVisibilitySettings? layerSettings,
    this.underlay,
    this.renovationPhaseFilter = RenovationPhaseFilter.all,
    this.northAngleDeg = 0.0,
    double sunTimeHours = 14.0,
    Set<String>? activeLightGroupIds,
    this.lightGroupFilterActive = false,
    this.activeMoodboardId,
    ElectricalPanelConfig? electricalPanelConfig,
    List<Wall>? walls,
    List<RoomZone>? zones,
    List<WallOpening>? openings,
    List<InteriorObject>? objects,
    List<ElectricalItem>? electricalItems,
    List<CustomDimensionLine>? customDimensions,
    List<ConstructiveElement>? constructiveElements,
    List<CameraBookmark>? cameraBookmarks,
    List<EngineeringItem>? engineeringItems,
    List<HeatedFloorZone>? heatedFloorZones,
    List<CustomBlock>? customBlocks,
    List<ProjectSnapshot>? snapshots,
  })  : projectId = (projectId != null && projectId.isNotEmpty)
            ? projectId
            : _uuid.v4(),
        modifiedAt = modifiedAt ?? DateTime.now().toUtc(),
        snapSettings = snapSettings ?? CadSnapSettings(),
        layerSettings = layerSettings ?? LayerVisibilitySettings(),
        sunTimeHours = sunTimeHours.clamp(7.0, 22.0),
        activeLightGroupIds = activeLightGroupIds ?? <String>{},
        electricalPanelConfig =
            electricalPanelConfig ?? ElectricalPanelConfig(),
        walls = walls ?? [],
        zones = zones ?? [],
        openings = openings ?? [],
        objects = objects ?? [],
        electricalItems = electricalItems ?? [],
        customDimensions = customDimensions ?? [],
        constructiveElements = constructiveElements ?? [],
        cameraBookmarks = cameraBookmarks ?? [],
        engineeringItems = engineeringItems ?? [],
        heatedFloorZones = heatedFloorZones ?? [],
        customBlocks = customBlocks ?? [],
        snapshots = snapshots ?? [];

  Wall? wallById(String id) {
    for (final w in walls) {
      if (w.id == id) return w;
    }
    return null;
  }

  /// Resolves the host wall for [op] by explicit [WallOpening.hostWallId] or
  /// geometric proximity fallback when `hostWallId == null` (ADV-4).
  Wall? resolveOpeningHostWall(WallOpening op) {
    if (op.hostWallId != null) {
      final direct = wallById(op.hostWallId!);
      if (direct != null) return direct;
    }
    Wall? best;
    double bestDist = double.infinity;
    for (final w in walls) {
      final proj = SegmentOps.projectPointOnSegment(
        op.position,
        w.start,
        w.end,
      );
      final d = (proj - op.position).length;
      final threshold = math.max(15.0, w.totalEffectiveThicknessCm);
      if (d <= threshold && d < bestDist) {
        bestDist = d;
        best = w;
      }
    }
    return best;
  }

  ConstructiveElement? constructiveById(String id) {
    for (final c in constructiveElements) {
      if (c.id == id) return c;
    }
    return null;
  }

  void touch() {
    modifiedAt = DateTime.now().toUtc();
  }

  /// Pure geometric rebuild of auto-zones from [walls] and [constructiveElements]
  /// without persistence side effects.
  void rebuildAutoZones({RenovationPhaseFilter? phaseOverride}) {
    final activePhase = phaseOverride ?? renovationPhaseFilter;
    final oldById = {for (final z in zones) z.id: z};
    final visibleWalls = walls
        .where((w) => isStatusVisibleInPhase(w.status, activePhase))
        .map((w) => w.toGeo())
        .toList();
    final visibleConstructives = constructiveElements
        .where(
          (c) =>
              c.subtractsFloorArea &&
              isStatusVisibleInPhase(c.status, activePhase),
        )
        .map((c) => c.toGeo())
        .toList();

    final detected = WallGraph.rebuildAutoZones(
      walls: visibleWalls,
      existingSeeds: zones.map((z) => z.toSeed()).toList(),
      constructives: visibleConstructives,
    );

    final rebuilt = <RoomZone>[];
    for (final d in detected) {
      final old = d.matchedSeedId != null ? oldById[d.matchedSeedId] : null;
      if (old != null) {
        if (old.isManuallyAdjusted || d.isManuallyAdjusted) {
          rebuilt.add(old);
          continue;
        }
        old.name = d.name;
        old.boundaryWallIds = List<String>.from(d.boundaryWallIds);
        old.polygon = List.from(d.polygon);
        old.netFloorPolygon = List.from(d.netFloorPolygon);
        old.holes = [for (final h in d.holes) List.from(h)];
        old.isOpenContour = d.isOpenContour;
        rebuilt.add(old);
      } else {
        rebuilt.add(
          RoomZone(
            id: d.id,
            name: d.name,
            boundaryWallIds: d.boundaryWallIds,
            polygon: d.polygon,
            netFloorPolygon: d.netFloorPolygon,
            holes: d.holes,
            colorArgb: d.colorArgb,
            isManuallyAdjusted: d.isManuallyAdjusted,
            isOpenContour: d.isOpenContour,
          ),
        );
      }
    }

    zones
      ..clear()
      ..addAll(rebuilt);
  }

  ProjectDocument clone() => ProjectDocument(
        schemaVersion: schemaVersion,
        projectId: projectId,
        modifiedAt: modifiedAt,
        wallHeightMeters: wallHeightMeters,
        unitFormat: unitFormat,
        snapSettings: snapSettings.clone(),
        layerSettings: layerSettings.clone(),
        underlay: underlay?.clone(),
        renovationPhaseFilter: renovationPhaseFilter,
        northAngleDeg: northAngleDeg,
        sunTimeHours: sunTimeHours,
        activeLightGroupIds: Set<String>.from(activeLightGroupIds),
        lightGroupFilterActive: lightGroupFilterActive,
        activeMoodboardId: activeMoodboardId,
        electricalPanelConfig: electricalPanelConfig.clone(),
        walls: walls.map((w) => w.clone()).toList(),
        zones: zones.map((z) => z.clone()).toList(),
        openings: openings.map((o) => o.clone()).toList(),
        objects: objects.map((o) => o.clone()).toList(),
        electricalItems: electricalItems.map((e) => e.clone()).toList(),
        customDimensions: customDimensions.map((d) => d.clone()).toList(),
        constructiveElements:
            constructiveElements.map((c) => c.clone()).toList(),
        cameraBookmarks: cameraBookmarks.map((b) => b.clone()).toList(),
        engineeringItems: engineeringItems.map((n) => n.clone()).toList(),
        heatedFloorZones: heatedFloorZones.map((h) => h.clone()).toList(),
        customBlocks: customBlocks.map((b) => b.clone()).toList(),
        snapshots: snapshots.map((s) => s.clone()).toList(),
      );

  Map<String, dynamic> toJson({bool includeSnapshots = true}) => {
        'schemaVersion': schemaVersion,
        'version': schemaVersion,
        'projectId': projectId,
        'modifiedAt': modifiedAt.toIso8601String(),
        'wallHeight': wallHeightMeters,
        'unit': unitFormat.name,
        'showFurniture': layerSettings.showFurnitureLayer,
        'showElectrical': layerSettings.showElectricalLayer,
        'showDimensions': layerSettings.showDimensionsLayer,
        'showZones': layerSettings.showZonesLayer,
        'settings': {
          'wallHeightMeters': wallHeightMeters,
          'unit': unitFormat.name,
          'snap': snapSettings.toJson(),
          'layers': layerSettings.toJson(),
          if (renovationPhaseFilter != RenovationPhaseFilter.all)
            'phase': renovationPhaseFilter.name,
          'northAngleDeg': northAngleDeg,
          'sunTimeHours': sunTimeHours,
          if (lightGroupFilterActive) 'lightGroupFilterActive': true,
          if (activeLightGroupIds.isNotEmpty)
            'activeLightGroupIds': activeLightGroupIds.toList(),
          if (activeMoodboardId != null)
            'activeMoodboardId': activeMoodboardId,
          'electricalPanel': electricalPanelConfig.toJson(),
        },
        if (underlay != null) 'underlay': underlay!.toJson(),
        'walls': walls.map((w) => w.toJson()).toList(),
        'zones': zones.map((z) => z.toJson()).toList(),
        'openings': openings.map((o) => o.toJson()).toList(),
        'objects': objects.map((o) => o.toJson()).toList(),
        'dimensions': customDimensions.map((d) => d.toJson()).toList(),
        'electrical': electricalItems.map((e) => e.toJson()).toList(),
        if (constructiveElements.isNotEmpty)
          'constructives':
              constructiveElements.map((c) => c.toJson()).toList(),
        if (cameraBookmarks.isNotEmpty)
          'cameraBookmarks': cameraBookmarks.map((b) => b.toJson()).toList(),
        if (engineeringItems.isNotEmpty)
          'engineeringItems': engineeringItems.map((n) => n.toJson()).toList(),
        if (heatedFloorZones.isNotEmpty)
          'heatedFloorZones': heatedFloorZones.map((h) => h.toJson()).toList(),
        if (customBlocks.isNotEmpty)
          'customBlocks': customBlocks.map((b) => b.toJson()).toList(),
        if (includeSnapshots && snapshots.isNotEmpty)
          'snapshots': snapshots.map((s) => s.toJson()).toList(),
      };
}
