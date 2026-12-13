import 'dart:convert';
import '../../core/errors/cad_exceptions.dart';
import '../../domain/models/camera_bookmark.dart';
import '../../domain/models/constructive_element.dart';
import '../../domain/models/custom_block.dart';
import '../../domain/models/dimension_line.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/electrical_item.dart';
import '../../domain/models/electrical_panel_config.dart';
import '../../domain/models/engineering_item.dart';
import '../../domain/models/interior_object.dart';
import '../../domain/models/project_document.dart';
import '../../domain/models/project_snapshot.dart';
import '../../domain/models/room_zone.dart';
import '../../domain/models/snap_settings.dart';
import '../../domain/models/underlay_config.dart';
import '../../domain/models/wall.dart';
import '../../domain/models/wall_opening.dart';
import 'schema_migrator.dart';

abstract final class ProjectSerializer {
  static String encode(ProjectDocument doc, {bool pretty = false}) {
    final map = doc.toJson();
    if (pretty) {
      return const JsonEncoder.withIndent('  ').convert(map);
    }
    return jsonEncode(map);
  }

  static MigrationResult decodeToMigrationResult(String jsonStr) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonStr);
    } catch (e) {
      throw ProjectSerializationException('Invalid JSON syntax: $e');
    }
    return SchemaMigrator.migrateToV6(decoded);
  }

  static ProjectDocument decodeDocument(String jsonStr) {
    final migration = decodeToMigrationResult(jsonStr);
    final data = migration.v6Json;

    try {
      final settings = data['settings'] is Map
          ? Map<String, dynamic>.from(data['settings'] as Map)
          : <String, dynamic>{};

      final wallHeight = ((settings['wallHeightMeters'] ?? data['wallHeight']) as num?)
              ?.toDouble() ??
          2.70;
      final unitName =
          (settings['unit'] ?? data['unit'] ?? 'millimeters') as String;
      final unit = UnitFormat.values.firstWhere(
        (u) => u.name == unitName,
        orElse: () => UnitFormat.millimeters,
      );

      final snapSettings = settings['snap'] is Map
          ? CadSnapSettings.fromJson(
              Map<String, dynamic>.from(settings['snap'] as Map),
            )
          : CadSnapSettings();

      final layerSettings = settings['layers'] is Map
          ? LayerVisibilitySettings.fromJson(
              Map<String, dynamic>.from(settings['layers'] as Map),
            )
          : LayerVisibilitySettings(
              showFurnitureLayer: data['showFurniture'] as bool? ?? true,
              showElectricalLayer: data['showElectrical'] as bool? ?? true,
              showDimensionsLayer: data['showDimensions'] as bool? ?? true,
              showZonesLayer: data['showZones'] as bool? ?? true,
            );

      final walls = (data['walls'] as List)
          .map((e) => Wall.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final zones = ((data['zones'] as List?) ?? const [])
          .map((e) => RoomZone.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final openings = ((data['openings'] as List?) ?? const [])
          .map((e) => WallOpening.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final objects = ((data['objects'] as List?) ?? const [])
          .map((e) => InteriorObject.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final dimensions = ((data['dimensions'] as List?) ?? const [])
          .map(
            (e) =>
                CustomDimensionLine.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
      final electrical = ((data['electrical'] as List?) ?? const [])
          .map((e) => ElectricalItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final constructives = ((data['constructives'] as List?) ?? const [])
          .map(
            (e) => ConstructiveElement.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList();
      final underlay = data['underlay'] is Map
          ? UnderlayConfig.fromJson(
              Map<String, dynamic>.from(data['underlay'] as Map),
            )
          : null;
      final phaseName = settings['phase'] as String? ?? 'all';
      final phase = RenovationPhaseFilter.values.firstWhere(
        (p) => p.name == phaseName,
        orElse: () => RenovationPhaseFilter.all,
      );

      final modifiedAtStr = data['modifiedAt'] as String?;
      final modifiedAt = modifiedAtStr != null
          ? DateTime.tryParse(modifiedAtStr)?.toUtc()
          : null;

      final cameraBookmarks = ((data['cameraBookmarks'] as List?) ?? const [])
          .map(
            (e) => CameraBookmark.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
      final engineeringItems = ((data['engineeringItems'] as List?) ?? const [])
          .map(
            (e) => EngineeringItem.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
      final heatedFloorZones = ((data['heatedFloorZones'] as List?) ?? const [])
          .map(
            (e) => HeatedFloorZone.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
      final customBlocks = ((data['customBlocks'] as List?) ?? const [])
          .map(
            (e) => CustomBlock.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
      final snapshots = ((data['snapshots'] as List?) ?? const [])
          .map(
            (e) => ProjectSnapshot.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
      final northAngleDeg =
          (settings['northAngleDeg'] as num?)?.toDouble() ?? 0.0;
      final sunTimeHours =
          (settings['sunTimeHours'] as num?)?.toDouble() ?? 14.0;
      final lightGroupFilterActive =
          settings['lightGroupFilterActive'] as bool? ?? false;
      final activeLightGroupIds =
          ((settings['activeLightGroupIds'] as List?) ?? const [])
              .map((e) => e.toString())
              .toSet();
      final activeMoodboardId = settings['activeMoodboardId'] as String?;
      final electricalPanelConfig = settings['electricalPanel'] is Map
          ? ElectricalPanelConfig.fromJson(
              Map<String, dynamic>.from(settings['electricalPanel'] as Map),
            )
          : ElectricalPanelConfig();

      final doc = ProjectDocument(
        schemaVersion: SchemaMigrator.currentSchemaVersion,
        projectId: data['projectId'] as String?,
        modifiedAt: modifiedAt,
        wallHeightMeters: wallHeight,
        unitFormat: unit,
        snapSettings: snapSettings,
        layerSettings: layerSettings,
        underlay: underlay,
        renovationPhaseFilter: phase,
        northAngleDeg: northAngleDeg,
        sunTimeHours: sunTimeHours,
        activeLightGroupIds: activeLightGroupIds,
        lightGroupFilterActive: lightGroupFilterActive,
        activeMoodboardId: activeMoodboardId,
        electricalPanelConfig: electricalPanelConfig,
        walls: walls,
        zones: zones,
        openings: openings,
        objects: objects,
        electricalItems: electrical,
        customDimensions: dimensions,
        constructiveElements: constructives,
        cameraBookmarks: cameraBookmarks,
        engineeringItems: engineeringItems,
        heatedFloorZones: heatedFloorZones,
        customBlocks: customBlocks,
        snapshots: snapshots,
      );

      // Refresh netFloorPolygon & holes when loading legacy v<=5 projects
      if (migration.wasMigrated && walls.isNotEmpty) {
        doc.rebuildAutoZones();
      }
      return doc;
    } on CadException {
      rethrow;
    } catch (e) {
      throw ProjectSerializationException('Failed to parse project entities: $e');
    }
  }
}
