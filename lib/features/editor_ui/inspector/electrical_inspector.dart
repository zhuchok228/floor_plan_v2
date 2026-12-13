import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../app/ui_interop.dart';
import '../../../core/units/unit_formatter.dart';
import '../../../domain/commands/electrical_commands.dart';
import '../../../domain/models/editor_enums.dart';
import '../../../domain/models/electrical_item.dart';
import '../../electrical_pro/electrical_pro_calculator.dart';
import '../dialogs/electrical_calculator_dialog.dart';
import '../dialogs/electrical_dialogs.dart';
import '../utils/cad_ui_helpers.dart';

class ElectricalInspectorContent extends StatelessWidget {
  final AppController controller;
  final ElectricalItem item;

  const ElectricalInspectorContent({
    super.key,
    required this.controller,
    required this.item,
  });

  @override
  Widget build(BuildContext context) {
    final doc = controller.docStore.document;
    final isDark = controller.uiStore.isDarkTheme;
    final binding = getElectricalWallBinding(
      item,
      doc.walls,
      controller.viewportStore.canvasScale,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(
                Icons.electrical_services_rounded,
                color: Color(0xFFF59E0B),
                size: 18,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (item.groupLabel.isNotEmpty)
                    Text(
                      'Группа: ${item.groupLabel}',
                      style: const TextStyle(
                        color: Color(0xFFF59E0B),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(
                Icons.tune_rounded,
                size: 18,
                color: Color(0xFF0D99FF),
              ),
              tooltip: 'Настроить группу и параметры',
              onPressed: () =>
                  showElectricalItemConfigDialog(context, controller, item),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (item.type != ElectricalType.light && binding != null) ...[
          Builder(
            builder: (_) {
              final isMm = doc.unitFormat == UnitFormat.millimeters;
              final curVal = isMm
                  ? (binding.distCm * 10.0).round()
                  : (binding.distCm / 100.0).toStringAsFixed(2);
              final unitSuffix = isMm ? 'мм' : 'м';
              final cornerName = binding.fromStart ? 'начала' : 'конца';
              return Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF28282D)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF3E3E44)
                        : const Color(0xFFCBD5E1),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Расстояние от $cornerName стены:',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '$curVal $unitSuffix',
                          style: const TextStyle(
                            color: Color(0xFF0D99FF),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                            ),
                            onPressed: () {
                              const stepCm = 5.0;
                              setElectricalItemDistanceAlongWall(
                                controller,
                                item,
                                math.max(6.0, binding.distCm - stepCm),
                                fromStart: binding.fromStart,
                              );
                            },
                            child: Text(
                              isMm ? '-50 мм' : '-5 см',
                              style: const TextStyle(fontSize: 10.5),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                            ),
                            onPressed: () {
                              const stepCm = 5.0;
                              setElectricalItemDistanceAlongWall(
                                controller,
                                item,
                                binding.distCm + stepCm,
                                fromStart: binding.fromStart,
                              );
                            },
                            child: Text(
                              isMm ? '+50 мм' : '+5 см',
                              style: const TextStyle(fontSize: 10.5),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color:
                  isDark ? const Color(0xFF28282D) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF3E3E44)
                    : const Color(0xFFCBD5E1),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Высота от пола:', style: TextStyle(fontSize: 11)),
                Text(
                  UnitFormatter.formatMm(item.heightFromFloorMm, doc.unitFormat),
                  style: const TextStyle(
                    color: Color(0xFFF59E0B),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (item.type == ElectricalType.light)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color:
                  isDark ? const Color(0xFF28282D) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF3E3E44)
                    : const Color(0xFFCBD5E1),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Расстояния до ближайших стен:',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                ...findNearestWallsForLightOnWalls(
                  item.position.toOffset,
                  doc.walls,
                ).map((wInfo) {
                  final distM = wInfo.distCm / 100.0;
                  final distStr = doc.unitFormat == UnitFormat.millimeters
                      ? '${(distM * 1000).round()} мм'
                      : '${distM.toStringAsFixed(2)} м';
                  return Text(
                    '• $distStr',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF0D99FF),
                      fontWeight: FontWeight.w600,
                    ),
                  );
                }),
              ],
            ),
          ),
        const SizedBox(height: 10),
        if (item.subType == 'electrical_panel') ...[
          Builder(
            builder: (_) {
              final load = ElectricalProCalculator.calculateDetailedLoad(doc);
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF28282D)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    buildAdaptiveKvRow(
                      label: 'Расчётная нагрузка:',
                      value:
                          '${load.calculatedPowerKw.toStringAsFixed(1)} кВт (${load.calculatedCurrentA.toStringAsFixed(1)} А)',
                    ),
                    buildAdaptiveKvRow(
                      label: 'Щит DIN:',
                      value:
                          '${load.enclosureModules} мод. (занято ${load.usedModules})',
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFF59E0B),
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                        onPressed: () => showElectricalCalculatorDialog(
                            context, controller),
                        icon: const Icon(Icons.electric_bolt_rounded, size: 16),
                        label: const Text(
                          'Собрать щиток и расчёт',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 8),
        ] else if (item.type == ElectricalType.socket) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color:
                  isDark ? const Color(0xFF28282D) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF3E3E44)
                    : const Color(0xFFCBD5E1),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Потребители:',
                      style:
                          TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '${item.totalPowerWatts.round()} Вт',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: item.totalPowerWatts > 3520 &&
                                item.subType != 'socket_power'
                            ? Colors.redAccent
                            : const Color(0xFF0D99FF),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  item.consumers.isEmpty
                      ? 'Не выбраны (нажмите ниже, чтобы добавить)'
                      : item.consumers
                          .map((c) => '${c.name} (${c.powerWatts.round()} Вт)')
                          .join(', '),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                    ),
                    onPressed: () =>
                        showElectricalItemConfigDialog(context, controller, item),
                    icon: const Icon(Icons.power_outlined, size: 15),
                    label: const Text(
                      'Потребители / мощность',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          'Линия автомата (Щит DIN):',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white70 : Colors.black87,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final preset in kElectricalCircuitPresets)
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  '${preset.code} (${preset.breakerAmps}А)',
                  style: const TextStyle(fontSize: 10),
                ),
                selected:
                    ElectricalProCalculator.inferCircuitGroupCode(item) ==
                        preset.code,
                onSelected: (_) {
                  controller.docStore.execute(
                    UpdateElectricalCommand(
                      itemId: item.id,
                      circuitGroupId: preset.code,
                    ),
                  );
                },
              ),
          ],
        ),
        if (item.type == ElectricalType.switchItem) ...[
          const SizedBox(height: 8),
          Text(
            'Связанные светильники:',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: 4),
          Builder(
            builder: (_) {
              final lights = doc.electricalItems
                  .where((e) => e.type == ElectricalType.light)
                  .toList();
              if (lights.isEmpty) {
                return Text(
                  'Нет светильников на плане',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: isDark ? Colors.white38 : Colors.black45,
                  ),
                );
              }
              return Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final lt in lights)
                    FilterChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        lt.groupLabel.isNotEmpty ? lt.groupLabel : lt.name,
                        style: const TextStyle(fontSize: 10),
                      ),
                      selected: item.linkedSwitchIds.contains(lt.id) ||
                          lt.linkedSwitchIds.contains(item.id),
                      onSelected: (sel) {
                        toggleSwitchLightLink(controller, item, lt, sel);
                      },
                    ),
                ],
              );
            },
          ),
        ] else if (item.type == ElectricalType.light) ...[
          const SizedBox(height: 8),
          Text(
            'Связанные выключатели:',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: 4),
          Builder(
            builder: (_) {
              final switches = doc.electricalItems
                  .where((e) => e.type == ElectricalType.switchItem)
                  .toList();
              if (switches.isEmpty) {
                return Text(
                  'Нет выключателей на плане',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: isDark ? Colors.white38 : Colors.black45,
                  ),
                );
              }
              return Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final sw in switches)
                    FilterChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        sw.groupLabel.isNotEmpty ? sw.groupLabel : sw.name,
                        style: const TextStyle(fontSize: 10),
                      ),
                      selected: item.linkedSwitchIds.contains(sw.id) ||
                          sw.linkedSwitchIds.contains(item.id),
                      onSelected: (sel) {
                        toggleSwitchLightLink(controller, sw, item, sel);
                      },
                    ),
                ],
              );
            },
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                ),
                onPressed: () =>
                    showElectricalItemConfigDialog(context, controller, item),
                icon: const Icon(Icons.edit_note_rounded, size: 16),
                label: const Text(
                  'Группа и параметры',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              style: IconButton.styleFrom(foregroundColor: Colors.redAccent),
              icon: const Icon(Icons.delete_outline, size: 18),
              onPressed: () {
                controller.docStore.execute(DeleteElectricalCommand({item.id}));
                controller.selectionStore.clearAll(keepBoundaryZone: true);
              },
            ),
          ],
        ),
      ],
    );
  }
}
