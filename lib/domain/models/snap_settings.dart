import '../../core/geometry/snapping_engine.dart';

class CadSnapSettings {
  bool snapToGrid;
  double gridStepCm;
  bool snapToEndpoints;
  bool snapToWallLines;
  bool snapToWallFaces;
  bool snapToMidpoints;
  bool snapAlignmentLines;
  bool snapOrtho90;

  CadSnapSettings({
    this.snapToGrid = true,
    this.gridStepCm = 5.0,
    this.snapToEndpoints = true,
    this.snapToWallLines = true,
    this.snapToWallFaces = true,
    this.snapToMidpoints = true,
    this.snapAlignmentLines = true,
    this.snapOrtho90 = true,
  });

  SnapConfig toConfig() => SnapConfig(
        snapToGrid: snapToGrid,
        gridStepCm: gridStepCm,
        snapToEndpoints: snapToEndpoints,
        snapToWallLines: snapToWallLines,
        snapToWallFaces: snapToWallFaces,
        snapToMidpoints: snapToMidpoints,
        snapAlignmentLines: snapAlignmentLines,
        snapOrtho90: snapOrtho90,
      );

  CadSnapSettings clone() => CadSnapSettings(
        snapToGrid: snapToGrid,
        gridStepCm: gridStepCm,
        snapToEndpoints: snapToEndpoints,
        snapToWallLines: snapToWallLines,
        snapToWallFaces: snapToWallFaces,
        snapToMidpoints: snapToMidpoints,
        snapAlignmentLines: snapAlignmentLines,
        snapOrtho90: snapOrtho90,
      );

  Map<String, dynamic> toJson() => {
        'grid': snapToGrid,
        'step': gridStepCm,
        'endpoints': snapToEndpoints,
        'wallLines': snapToWallLines,
        'wallFaces': snapToWallFaces,
        'midpoints': snapToMidpoints,
        'align': snapAlignmentLines,
        'ortho90': snapOrtho90,
      };

  factory CadSnapSettings.fromJson(Map<String, dynamic> m) => CadSnapSettings(
        snapToGrid: m['grid'] as bool? ?? true,
        gridStepCm: (m['step'] as num?)?.toDouble() ?? 5.0,
        snapToEndpoints: m['endpoints'] as bool? ?? true,
        snapToWallLines: m['wallLines'] as bool? ?? true,
        snapToWallFaces: m['wallFaces'] as bool? ?? true,
        snapToMidpoints: m['midpoints'] as bool? ?? true,
        snapAlignmentLines: m['align'] as bool? ?? true,
        snapOrtho90: m['ortho90'] as bool? ?? true,
      );
}

class LayerVisibilitySettings {
  bool showFurnitureLayer;
  bool showElectricalLayer;
  bool showDimensionsLayer;
  bool showZonesLayer;
  bool showElectricalLabels;
  bool showSocketDimensions;
  bool showLightDimensions;
  bool showCableRouting;
  bool showSwitchLinks;
  bool showPlumbingLayer;
  bool showHeatedFloorLayer;
  bool showHvacLayer;

  LayerVisibilitySettings({
    this.showFurnitureLayer = true,
    this.showElectricalLayer = true,
    this.showDimensionsLayer = true,
    this.showZonesLayer = true,
    this.showElectricalLabels = true,
    this.showSocketDimensions = true,
    this.showLightDimensions = true,
    this.showCableRouting = false,
    this.showSwitchLinks = true,
    this.showPlumbingLayer = true,
    this.showHeatedFloorLayer = true,
    this.showHvacLayer = true,
  });

  LayerVisibilitySettings clone() => LayerVisibilitySettings(
        showFurnitureLayer: showFurnitureLayer,
        showElectricalLayer: showElectricalLayer,
        showDimensionsLayer: showDimensionsLayer,
        showZonesLayer: showZonesLayer,
        showElectricalLabels: showElectricalLabels,
        showSocketDimensions: showSocketDimensions,
        showLightDimensions: showLightDimensions,
        showCableRouting: showCableRouting,
        showSwitchLinks: showSwitchLinks,
        showPlumbingLayer: showPlumbingLayer,
        showHeatedFloorLayer: showHeatedFloorLayer,
        showHvacLayer: showHvacLayer,
      );

  Map<String, dynamic> toJson() => {
        'showFurniture': showFurnitureLayer,
        'showElectrical': showElectricalLayer,
        'showDimensions': showDimensionsLayer,
        'showZones': showZonesLayer,
        'showElectricalLabels': showElectricalLabels,
        'showSocketDimensions': showSocketDimensions,
        'showLightDimensions': showLightDimensions,
        'showCableRouting': showCableRouting,
        'showSwitchLinks': showSwitchLinks,
        'showPlumbing': showPlumbingLayer,
        'showHeatedFloor': showHeatedFloorLayer,
        'showHvac': showHvacLayer,
      };

  factory LayerVisibilitySettings.fromJson(Map<String, dynamic> m) =>
      LayerVisibilitySettings(
        showFurnitureLayer: m['showFurniture'] as bool? ?? true,
        showElectricalLayer: m['showElectrical'] as bool? ?? true,
        showDimensionsLayer: m['showDimensions'] as bool? ?? true,
        showZonesLayer: m['showZones'] as bool? ?? true,
        showElectricalLabels: m['showElectricalLabels'] as bool? ?? true,
        showSocketDimensions: m['showSocketDimensions'] as bool? ?? true,
        showLightDimensions: m['showLightDimensions'] as bool? ?? true,
        showCableRouting: m['showCableRouting'] as bool? ?? false,
        showSwitchLinks: m['showSwitchLinks'] as bool? ?? true,
        showPlumbingLayer: m['showPlumbing'] as bool? ?? true,
        showHeatedFloorLayer: m['showHeatedFloor'] as bool? ?? true,
        showHvacLayer: m['showHvac'] as bool? ?? true,
      );
}
