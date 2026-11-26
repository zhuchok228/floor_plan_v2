import '../../core/geometry/vec2.dart';
import '../models/editor_enums.dart';
import '../models/project_document.dart';
import '../models/room_zone.dart';
import '../models/tile_layout_config.dart';
import 'cad_command.dart';

class UpdateZoneCommand extends CadCommand {
  final String zoneId;
  final String? name;
  final int? colorArgb;
  final String? textureId;
  final bool updateTextureId;
  final List<Vec2>? polygon;
  final bool? isManuallyAdjusted;
  final TileLayoutConfig? tileConfig;
  final bool updateTileConfig;
  final TileLayoutConfig? wallTileConfig;
  final bool updateWallTileConfig;
  final CeilingFinishType? ceilingType;
  final double? ceilingPricePerSqM;
  final double? curtainNicheLengthM;
  final int? ceilingSpotsCutouts;
  final double? skirtingHeightCm;
  final double? skirtingBarLengthM;
  @override
  final String? mergeKey;

  RoomZone? _before;

  UpdateZoneCommand({
    required this.zoneId,
    this.name,
    this.colorArgb,
    this.textureId,
    this.updateTextureId = false,
    this.polygon,
    this.isManuallyAdjusted,
    this.tileConfig,
    this.updateTileConfig = false,
    this.wallTileConfig,
    this.updateWallTileConfig = false,
    this.ceilingType,
    this.ceilingPricePerSqM,
    this.curtainNicheLengthM,
    this.ceilingSpotsCutouts,
    this.skirtingHeightCm,
    this.skirtingBarLengthM,
    this.mergeKey,
  });

  @override
  String get description => 'Изменить зону помещения';

  @override
  void execute(ProjectDocument doc) {
    final z = doc.zones.where((e) => e.id == zoneId).firstOrNull;
    if (z == null) return;
    _before ??= z.clone();
    if (name != null) z.name = name!;
    if (colorArgb != null) z.colorArgb = colorArgb!;
    if (updateTextureId) z.textureId = textureId;
    if (polygon != null) {
      z.polygon = List<Vec2>.from(polygon!);
      z.netFloorPolygon = List<Vec2>.from(polygon!);
    }
    if (isManuallyAdjusted != null) z.isManuallyAdjusted = isManuallyAdjusted!;
    if (updateTileConfig) z.tileConfig = tileConfig?.clone();
    if (updateWallTileConfig) z.wallTileConfig = wallTileConfig?.clone();
    if (ceilingType != null) z.ceilingType = ceilingType!;
    if (ceilingPricePerSqM != null) z.ceilingPricePerSqM = ceilingPricePerSqM!;
    if (curtainNicheLengthM != null) {
      z.curtainNicheLengthM = curtainNicheLengthM!;
    }
    if (ceilingSpotsCutouts != null) {
      z.ceilingSpotsCutouts = ceilingSpotsCutouts!;
    }
    if (skirtingHeightCm != null) z.skirtingHeightCm = skirtingHeightCm!;
    if (skirtingBarLengthM != null) z.skirtingBarLengthM = skirtingBarLengthM!;
  }

  @override
  void undo(ProjectDocument doc) {
    if (_before == null) return;
    final idx = doc.zones.indexWhere((e) => e.id == zoneId);
    if (idx != -1) {
      doc.zones[idx] = _before!.clone();
    }
  }

  @override
  CadCommand? tryMerge(CadCommand next) {
    if (next is! UpdateZoneCommand ||
        next.zoneId != zoneId ||
        next.mergeKey == null ||
        next.mergeKey != mergeKey) {
      return null;
    }
    final merged = UpdateZoneCommand(
      zoneId: zoneId,
      name: next.name ?? name,
      colorArgb: next.colorArgb ?? colorArgb,
      textureId: next.updateTextureId ? next.textureId : textureId,
      updateTextureId: updateTextureId || next.updateTextureId,
      polygon: next.polygon ?? polygon,
      isManuallyAdjusted: next.isManuallyAdjusted ?? isManuallyAdjusted,
      tileConfig: next.updateTileConfig ? next.tileConfig : tileConfig,
      updateTileConfig: updateTileConfig || next.updateTileConfig,
      wallTileConfig:
          next.updateWallTileConfig ? next.wallTileConfig : wallTileConfig,
      updateWallTileConfig: updateWallTileConfig || next.updateWallTileConfig,
      ceilingType: next.ceilingType ?? ceilingType,
      ceilingPricePerSqM: next.ceilingPricePerSqM ?? ceilingPricePerSqM,
      curtainNicheLengthM: next.curtainNicheLengthM ?? curtainNicheLengthM,
      ceilingSpotsCutouts: next.ceilingSpotsCutouts ?? ceilingSpotsCutouts,
      skirtingHeightCm: next.skirtingHeightCm ?? skirtingHeightCm,
      skirtingBarLengthM: next.skirtingBarLengthM ?? skirtingBarLengthM,
      mergeKey: mergeKey,
    );
    merged._before = _before;
    return merged;
  }
}

class ResetZoneToAutoCommand extends CadCommand {
  final String zoneId;
  List<RoomZone>? _beforeZones;

  ResetZoneToAutoCommand(this.zoneId);

  @override
  String get description => 'Сбросить границы зоны к авто-контуру';

  @override
  void execute(ProjectDocument doc) {
    _beforeZones ??= doc.zones.map((z) => z.clone()).toList();
    final z = doc.zones.where((e) => e.id == zoneId).firstOrNull;
    if (z != null) {
      z.isManuallyAdjusted = false;
    }
    doc.rebuildAutoZones();
  }

  @override
  void undo(ProjectDocument doc) {
    if (_beforeZones != null) {
      doc.zones
        ..clear()
        ..addAll(_beforeZones!.map((z) => z.clone()));
    }
  }
}
