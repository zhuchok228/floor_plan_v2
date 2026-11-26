class WallFinishPreset {
  final String id;
  final String label;
  final Set<String> enabledLayerIds;

  const WallFinishPreset({
    required this.id,
    required this.label,
    required this.enabledLayerIds,
  });
}

const List<WallFinishPreset> kWallFinishPresets = [
  WallFinishPreset(
    id: 'tile_preset',
    label: 'Под плитку (штукатурка + клей + плитка)',
    enabledLayerIds: {'plaster', 'tile_adhesive', 'tile'},
  ),
  WallFinishPreset(
    id: 'paint_preset',
    label: 'Под покраску (штукатурка + шпатлевка)',
    enabledLayerIds: {'plaster', 'putty'},
  ),
  WallFinishPreset(
    id: 'drywall_preset',
    label: 'С ГКЛ (штукатурка + гипсокартон)',
    enabledLayerIds: {'plaster', 'drywall'},
  ),
  WallFinishPreset(
    id: 'bare_preset',
    label: 'Без отделки',
    enabledLayerIds: {},
  ),
];

const List<double> kWallThicknessPresetsCm = [10.0, 15.0, 20.0, 25.0, 38.0];
const List<double> kGridStepsCm = [5.0, 10.0, 20.0, 25.0, 50.0];
const List<int> kZonePaletteArgb = [
  0xFFD9B99B,
  0xFF93C5FD,
  0xFF86EFAC,
  0xFFFDE047,
  0xFFF9A8D4,
  0xFFC4B5FD,
  0xFF67E8F9,
  0xFFFDBA74,
];
