import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../core/units/unit_formatter.dart';
import '../../../domain/commands/cad_command.dart';
import '../../../domain/commands/wall_commands.dart';
import '../../../domain/models/wall.dart';
import '../../../domain/models/wall_layer.dart';
import '../utils/cad_ui_helpers.dart';
import '../widgets/visual_texture_selector_grid.dart';
import 'dialog_controller_scope.dart';

void showEditWallDialog(
  BuildContext context,
  AppController controller,
  int wallIndex, {
  int targetSideSign = 1,
  required void Function(Wall wall) onOpenWallTileStudio,
}) {
  final doc = controller.docStore.document;
  if (wallIndex < 0 || wallIndex >= doc.walls.length) return;
  final wall = doc.walls[wallIndex];
  final double curInternalLen = calcWallInternalLength(wall, doc.walls);
  final initialWallLenText = doc.unitFormat == UnitFormat.millimeters
      ? (curInternalLen * 1000.0).round().toString()
      : curInternalLen.toStringAsFixed(2);
  double tempThick = wall.thicknessCm;
  int activeSide = targetSideSign;
  String? tempTexA = wall.textureSideA;
  String? tempTexB = wall.textureSideB;
  final isDark = controller.uiStore.isDarkTheme;

  final List<WallLayer> tempLayersA = wall.layersSideA.isEmpty
      ? Wall.createStandardLayers()
      : wall.layersSideA.map((l) => l.clone()).toList();
  final List<WallLayer> tempLayersB = wall.layersSideB.isEmpty
      ? Wall.createStandardLayers()
      : wall.layersSideB.map((l) => l.clone()).toList();

  showDialog(
    context: context,
    builder: (context) => DialogControllerScope(
      createControllers: () =>
          [TextEditingController(text: initialWallLenText)],
      builder: (context, ctrls) {
        final wCtrl = ctrls[0];
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final currentSideTex = activeSide >= 0 ? tempTexA : tempTexB;
            final activeLayers = activeSide >= 0 ? tempLayersA : tempLayersB;
            final totalLayersMm = activeLayers
                .where((l) => l.enabled)
                .fold(0.0, (s, l) => s + l.thicknessMm);

            return AlertDialog(
              insetPadding: adaptiveDialogInsetPadding(context),
              title: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.layers_rounded, color: Color(0xFF0D99FF)),
                      SizedBox(width: 8),
                      Text(
                        'Параметры и отделка стены',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          const Color(0xFF0D9488).withValues(alpha: 0.15),
                      foregroundColor: const Color(0xFF0D9488),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(Icons.grid_view_rounded, size: 16),
                    label: Text(
                      wall.tileConfig != null
                          ? 'Плитка (${wall.tileConfig!.tileWidthMm.round()}×${wall.tileConfig!.tileHeightMm.round()})'
                          : 'Раскладка плитки',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      onOpenWallTileStudio(wall);
                    },
                  ),
                ],
              ),
              content: SizedBox(
                width: adaptiveDialogWidth(context, 540),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: wCtrl,
                              decoration: InputDecoration(
                                labelText:
                                    'Внутренний размер в свету (${doc.unitFormat == UnitFormat.millimeters ? "мм" : "м"})',
                                helperText:
                                    'Осевой размер стены: ${UnitFormatter.formatLength(wall.lengthInMeters, doc.unitFormat)}',
                                border: const OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Основа стены: ${UnitFormatter.formatCm(tempThick, doc.unitFormat)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11.5,
                                ),
                              ),
                              SizedBox(
                                width: 160,
                                child: Slider(
                                  value: tempThick,
                                  min: 5,
                                  max: 50,
                                  divisions: 45,
                                  onChanged: (v) =>
                                      setDialogState(() => tempThick = v),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            'Сторона стены:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          ChoiceChip(
                            label: const Text('Сторона (А) Внутренняя'),
                            selected: activeSide >= 0,
                            onSelected: (_) =>
                                setDialogState(() => activeSide = 1),
                          ),
                          ChoiceChip(
                            label: const Text('Сторона (Б) Обратная'),
                            selected: activeSide < 0,
                            onSelected: (_) =>
                                setDialogState(() => activeSide = -1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1E1E22)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color:
                                const Color(0xFF0D99FF).withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Row(
                                  children: [
                                    Icon(
                                      Icons.view_agenda_outlined,
                                      color: Color(0xFF0D99FF),
                                      size: 16,
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      'Слои отделки (пирог стены):',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  '+${totalLayersMm.round()} мм',
                                  style: const TextStyle(
                                    color: Color(0xFF38BDF8),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Готовые наборы отделки:',
                              style:
                                  TextStyle(fontSize: 10.5, color: Colors.grey),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              children: [
                                ActionChip(
                                  label: const Text(
                                    'Под плитку (штукатурка + клей + плитка)',
                                    style: TextStyle(fontSize: 10),
                                  ),
                                  onPressed: () {
                                    setDialogState(() {
                                      for (final l in activeLayers) {
                                        l.enabled = (l.id == 'plaster' ||
                                            l.id == 'tile_adhesive' ||
                                            l.id == 'tile');
                                      }
                                    });
                                  },
                                ),
                                ActionChip(
                                  label: const Text(
                                    'Под покраску (штукатурка + шпатлевка)',
                                    style: TextStyle(fontSize: 10),
                                  ),
                                  onPressed: () {
                                    setDialogState(() {
                                      for (final l in activeLayers) {
                                        l.enabled = (l.id == 'plaster' ||
                                            l.id == 'putty');
                                      }
                                    });
                                  },
                                ),
                                ActionChip(
                                  label: const Text(
                                    'С ГКЛ (штукатурка + гипсокартон)',
                                    style: TextStyle(fontSize: 10),
                                  ),
                                  onPressed: () {
                                    setDialogState(() {
                                      for (final l in activeLayers) {
                                        l.enabled = (l.id == 'plaster' ||
                                            l.id == 'drywall');
                                      }
                                    });
                                  },
                                ),
                                ActionChip(
                                  label: const Text(
                                    'Без отделки',
                                    style: TextStyle(fontSize: 10),
                                  ),
                                  onPressed: () {
                                    setDialogState(() {
                                      for (final l in activeLayers) {
                                        l.enabled = false;
                                      }
                                    });
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Divider(
                              color: isDark ? Colors.white12 : Colors.black12,
                              height: 1,
                            ),
                            const SizedBox(height: 6),
                            ...activeLayers.map((layer) {
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 3),
                                child: Row(
                                  children: [
                                    Checkbox(
                                      value: layer.enabled,
                                      onChanged: (v) => setDialogState(
                                        () => layer.enabled = v ?? false,
                                      ),
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    Expanded(
                                      child: Text(
                                        layer.name,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: layer.enabled
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                          color: layer.enabled
                                              ? null
                                              : Colors.grey,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${layer.thicknessMm.round()} мм',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: layer.enabled
                                            ? const Color(0xFF38BDF8)
                                            : Colors.grey,
                                      ),
                                    ),
                                    SizedBox(
                                      width: 110,
                                      child: Slider(
                                        value:
                                            layer.thicknessMm.clamp(1.0, 30.0),
                                        min: 1.0,
                                        max: 30.0,
                                        divisions: 29,
                                        onChanged: layer.enabled
                                            ? (v) => setDialogState(
                                                  () => layer.thicknessMm =
                                                      v.roundToDouble(),
                                                )
                                            : null,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Текстура лицевого слоя (нажмите на превью):',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      VisualTextureSelectorGrid(
                        assetCatalog: controller.assetCatalog,
                        isDarkTheme: isDark,
                        currentTextureId: currentSideTex,
                        onSelect: (val) {
                          setDialogState(() {
                            if (activeSide >= 0) {
                              tempTexA = val;
                            } else {
                              tempTexB = val;
                            }
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    controller.deleteWalls({wall.id});
                    Navigator.pop(context);
                  },
                  child: const Text(
                    'Удалить стену (Del)',
                    style: TextStyle(color: Colors.red),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () {
                    final nw = UnitFormatter.parseInputToMeters(
                      wCtrl.text,
                      doc.unitFormat,
                    );
                    final deltaInternalM =
                        nw > 0 ? (nw - curInternalLen) : 0.0;
                    final deltaPx = deltaInternalM * 100.0;
                    final resizeNeeded = nw > 0 && deltaPx.abs() > 0.1;

                    final updateCmd = UpdateWallPropertiesCommand(
                      wallId: wall.id,
                      thicknessCm: tempThick,
                      textureSideA: tempTexA,
                      updateTextureSideA: true,
                      textureSideB: tempTexB,
                      updateTextureSideB: true,
                      layersSideA: tempLayersA,
                      layersSideB: tempLayersB,
                    );
                    if (resizeNeeded) {
                      controller.docStore.execute(
                        CompositeCommand(
                          [
                            updateCmd,
                            ParametricResizeWallCommand(
                              wallId: wall.id,
                              deltaLenPx: deltaPx,
                              mode: 1,
                            ),
                          ],
                          description: 'Изменить параметры и длину стены',
                        ),
                      );
                    } else {
                      controller.docStore.execute(updateCmd);
                    }
                    Navigator.pop(context);
                  },
                  child: const Text('Применить'),
                ),
              ],
            );
          },
        );
      },
    ),
  );
}
