import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../app/ui_interop.dart';
import '../../../domain/commands/zone_commands.dart';
import '../../../domain/models/editor_enums.dart';
import '../../../domain/models/room_zone.dart';
import '../utils/cad_ui_helpers.dart';
import '../widgets/visual_texture_selector_grid.dart';
import 'dialog_controller_scope.dart';

void showEditRoomZoneDialog(
  BuildContext context,
  AppController controller,
  int index, {
  required void Function(RoomZone zone) onOpenTileStudio,
}) {
  final doc = controller.docStore.document;
  if (index < 0 || index >= doc.zones.length) return;
  final zone = doc.zones[index];
  Color tempColor = zone.color;
  String? tempTex = zone.textureId;
  CeilingFinishType tempCeilingType = zone.ceilingType;

  showDialog(
    context: context,
    builder: (context) => DialogControllerScope(
      createControllers: () => [
        TextEditingController(text: zone.name),
        TextEditingController(
          text: zone.curtainNicheLengthM.toStringAsFixed(2),
        ),
        TextEditingController(text: zone.ceilingSpotsCutouts.toString()),
        TextEditingController(text: zone.skirtingHeightCm.toStringAsFixed(1)),
      ],
      builder: (context, ctrls) {
        final nameCtrl = ctrls[0];
        final curtainCtrl = ctrls[1];
        final spotsCtrl = ctrls[2];
        final skirtingHCtrl = ctrls[3];
        double parseNonNegDouble(TextEditingController c, double fallback) {
          final v = double.tryParse(c.text.replaceAll(',', '.').trim());
          return (v != null && v >= 0) ? v : fallback;
        }
        int parseNonNegInt(TextEditingController c, int fallback) {
          final v = int.tryParse(c.text.trim());
          return (v != null && v >= 0) ? v : fallback;
        }
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            insetPadding: adaptiveDialogInsetPadding(context),
            title: Row(
              children: [
                const Icon(
                  Icons.meeting_room_outlined,
                  color: Color(0xFF0D99FF),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Зона: ${zone.areaSqM.toStringAsFixed(2)} м²'),
                ),
              ],
            ),
            content: SizedBox(
              width: adaptiveDialogWidth(context, 480),
              child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Название помещения / зоны',
                      hintText: 'Например: Кухня, Прихожая',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Цвет зоны:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: kZonePaletteColors.map((c) {
                      final isSelected = tempColor == c;
                      return GestureDetector(
                        onTap: () => setDialogState(() => tempColor = c),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSelected
                                  ? const Color(0xFF1E293B)
                                  : Colors.black12,
                              width: isSelected ? 3.0 : 1.0,
                            ),
                          ),
                          child: isSelected
                              ? const Icon(
                                  Icons.check,
                                  size: 18,
                                  color: Colors.black87,
                                )
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Выберите текстуру пола (с превью):',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  VisualTextureSelectorGrid(
                    assetCatalog: controller.assetCatalog,
                    isDarkTheme: controller.uiStore.isDarkTheme,
                    currentTextureId: tempTex,
                    onSelect: (val) => setDialogState(() => tempTex = val),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Потолок и плинтус:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final entry in const [
                        (type: CeilingFinishType.none, label: 'Без отделки'),
                        (type: CeilingFinishType.paint, label: 'Покраска'),
                        (type: CeilingFinishType.stretch, label: 'Натяжной'),
                        (type: CeilingFinishType.drywall, label: 'ГКЛ'),
                      ])
                        ChoiceChip(
                          label: Text(entry.label),
                          selected: tempCeilingType == entry.type,
                          onSelected: (_) => setDialogState(
                            () => tempCeilingType = entry.type,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: curtainCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Ниша штор (м)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: spotsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Споты (шт)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: skirtingHCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Плинтус (см)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: const BorderSide(
                          color: Color(0xFF059669),
                          width: 1.5,
                        ),
                        foregroundColor: const Color(0xFF059669),
                      ),
                      icon: const Icon(Icons.highlight_alt_rounded),
                      label: const Text(
                        'Скорректировать границы зоны',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onPressed: () {
                        controller.docStore.execute(
                          UpdateZoneCommand(
                            zoneId: zone.id,
                            name: nameCtrl.text.trim().isEmpty
                                ? zone.name
                                : nameCtrl.text.trim(),
                            colorArgb: tempColor.toARGB32(),
                            textureId: tempTex,
                            updateTextureId: true,
                            isManuallyAdjusted: true,
                            ceilingType: tempCeilingType,
                            curtainNicheLengthM: parseNonNegDouble(
                              curtainCtrl,
                              zone.curtainNicheLengthM,
                            ),
                            ceilingSpotsCutouts: parseNonNegInt(
                              spotsCtrl,
                              zone.ceilingSpotsCutouts,
                            ),
                            skirtingHeightCm: parseNonNegDouble(
                              skirtingHCtrl,
                              zone.skirtingHeightCm,
                            ),
                          ),
                        );
                        controller.selectionStore
                            .setEditingBoundaryZoneId(zone.id);
                        controller.uiStore
                            .setSelectedTool(EditorTool.overview);
                        Navigator.pop(context);
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(
                        Icons.grid_view_rounded,
                        color: Color(0xFF0D9488),
                      ),
                      label: Text(
                        zone.tileConfig != null
                            ? 'Раскладка плитки: настроена (${zone.tileConfig!.tileWidthMm.round()}×${zone.tileConfig!.tileHeightMm.round()})'
                            : 'Умная раскладка плитки и калькулятор',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        onOpenTileStudio(zone);
                      },
                    ),
                  ),
                ],
              ),
            ),
            ),
            actions: [
              if (zone.isManuallyAdjusted)
                TextButton(
                  onPressed: () {
                    controller.docStore.execute(
                      ResetZoneToAutoCommand(zone.id),
                    );
                    Navigator.pop(context);
                  },
                  child: const Text(
                    'Сбросить по стенам',
                    style: TextStyle(color: Colors.red),
                  ),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () {
                  controller.docStore.execute(
                    UpdateZoneCommand(
                      zoneId: zone.id,
                      name: nameCtrl.text.trim().isEmpty
                          ? 'Помещение'
                          : nameCtrl.text.trim(),
                      colorArgb: tempColor.toARGB32(),
                      textureId: tempTex,
                      updateTextureId: true,
                      ceilingType: tempCeilingType,
                      curtainNicheLengthM: parseNonNegDouble(
                        curtainCtrl,
                        zone.curtainNicheLengthM,
                      ),
                      ceilingSpotsCutouts: parseNonNegInt(
                        spotsCtrl,
                        zone.ceilingSpotsCutouts,
                      ),
                      skirtingHeightCm: parseNonNegDouble(
                        skirtingHCtrl,
                        zone.skirtingHeightCm,
                      ),
                    ),
                  );
                  Navigator.pop(context);
                },
                child: const Text('Сохранить'),
              ),
            ],
          ),
        );
      },
    ),
  );
}
