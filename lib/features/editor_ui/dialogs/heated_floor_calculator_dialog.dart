import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../domain/commands/engineering_commands.dart';
import '../../../domain/models/engineering_item.dart';
import '../../engineering/engineering_calculator.dart';
import '../utils/cad_ui_helpers.dart';

Future<void> showHeatedFloorCalculatorDialog(
  BuildContext context,
  AppController controller, {
  HeatedFloorZone? initialZone,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _HeatedFloorCalculatorDialog(
      controller: controller,
      initialZone: initialZone,
    ),
  );
}

class _HeatedFloorCalculatorDialog extends StatefulWidget {
  final AppController controller;
  final HeatedFloorZone? initialZone;

  const _HeatedFloorCalculatorDialog({
    required this.controller,
    this.initialZone,
  });

  @override
  State<_HeatedFloorCalculatorDialog> createState() =>
      _HeatedFloorCalculatorDialogState();
}

class _HeatedFloorCalculatorDialogState
    extends State<_HeatedFloorCalculatorDialog> {
  late HeatedFloorZone? _selectedZone;
  late double _spacingMm;
  late int _diameterMm;
  late double _feedM;
  late bool _isElectric;
  late double _wattagePerSqM;

  @override
  void initState() {
    super.initState();
    final doc = widget.controller.docStore.document;
    _selectedZone = widget.initialZone ??
        (doc.heatedFloorZones.isNotEmpty ? doc.heatedFloorZones.first : null);

    _spacingMm = _selectedZone?.pipeSpacingMm ?? 150.0;
    _diameterMm = _selectedZone?.pipeDiameterMm ?? 16;
    _feedM = _selectedZone?.feedLengthM ?? 4.0;
    _isElectric = _selectedZone?.isElectric ?? false;
    _wattagePerSqM = _selectedZone?.wattagePerSqM ?? 150.0;
  }

  void _onSelectZone(HeatedFloorZone? hf) {
    if (hf == null) return;
    setState(() {
      _selectedZone = hf;
      _spacingMm = hf.pipeSpacingMm;
      _diameterMm = hf.pipeDiameterMm;
      _feedM = hf.feedLengthM;
      _isElectric = hf.isElectric;
      _wattagePerSqM = hf.wattagePerSqM;
    });
  }

  double _calcPipeLength(double netArea) {
    if (netArea <= 0.0) return 0.0;
    final stepM = _spacingMm / 1000.0;
    // Snail spiral layout: room pipe length + 10% reserve for turns + feed lines to manifold
    return (netArea / stepM * 1.10 + _feedM * 2.0);
  }

  int _calcLoops(double length) {
    if (length <= 0) return 1;
    return (length / 80.0).ceil().clamp(1, 12);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.controller.uiStore.isDarkTheme;
    final doc = widget.controller.docStore.document;
    final zones = doc.heatedFloorZones;
    final primaryColor = const Color(0xFFEA580C);

    final netArea = _selectedZone?.netAreaSqM ?? 0.0;
    final totalPipeM = _calcPipeLength(netArea);
    final loops = _calcLoops(totalPipeM);
    final totalWatts = (netArea * _wattagePerSqM).round();

    return AlertDialog(
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      title: Row(
        children: [
          Icon(Icons.calculate_outlined, color: primaryColor, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Калькулятор тёплого пола',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (zones.isEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                  ),
                  child: const Text(
                    'В проекте ещё нет контуров тёплого пола. Выберите комнату внизу для автоматического создания:',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(height: 10),
                if (doc.zones.isEmpty)
                  const Text('Создайте стены и комнату, чтобы добавить тёплый пол.', style: TextStyle(fontSize: 12))
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final z in doc.zones)
                        ActionChip(
                          avatar: const Icon(Icons.add, size: 16),
                          label: Text(z.name),
                          onPressed: () {
                            final hf = EngineeringCalculator.buildHeatedFloorZone(
                              z,
                              doc.objects,
                            );
                            widget.controller.docStore.execute(
                              AddHeatedFloorZoneCommand(hf),
                            );
                            _onSelectZone(hf);
                          },
                        ),
                    ],
                  ),
                const SizedBox(height: 12),
              ] else ...[
                Text(
                  'Выбор контура / помещения:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<HeatedFloorZone>(
                      isExpanded: true,
                      value: _selectedZone,
                      dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                      items: zones
                          .map(
                            (z) => DropdownMenuItem(
                              value: z,
                              child: Text(
                                '${z.name} (${z.netAreaSqM.toStringAsFixed(1)} м²)',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _onSelectZone,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Схема укладки водяного пола
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.16 : 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.waves_rounded, color: Color(0xFFEF4444), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Водяной тёплый пол (укладка «улиткой»)',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                          Text(
                            'Равномерный прогрев: чередование подачи и обратки',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? Colors.white70 : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Шаг укладки
              Text(
                'Шаг укладки трубы:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final step in [100.0, 150.0, 200.0])
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text('${step.round()} мм'),
                      selected: _spacingMm == step,
                      onSelected: (v) {
                        if (v) setState(() => _spacingMm = step);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Диаметр трубы
              Text(
                'Диаметр трубы:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final d in [16, 20])
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text('Ø$d мм'),
                      selected: _diameterMm == d,
                      onSelected: (v) {
                        if (v) setState(() => _diameterMm = d);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Подводка к коллектору
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Подводка к коллектору / шкафу: ${_feedM.toStringAsFixed(1)} м',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  SizedBox(
                    width: 140,
                    child: Slider(
                      value: _feedM,
                      min: 0.0,
                      max: 20.0,
                      divisions: 40,
                      onChanged: (v) => setState(() => _feedM = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Карточка расчёта
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: primaryColor.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.inventory_2_outlined, color: primaryColor, size: 18),
                        const SizedBox(width: 6),
                        Text(
                          'Результаты расчёта трубы:',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: primaryColor,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Чистая площадь обогрева:'),
                        Text(
                          '${netArea.toStringAsFixed(2)} м²',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(!_isElectric ? 'Расход трубы (с запасом 12%):' : 'Длина кабеля:'),
                        Text(
                          '${totalPipeM.toStringAsFixed(1)} м',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: primaryColor,
                          ),
                        ),
                      ],
                    ),
                    if (!_isElectric) ...[
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Рекомендуемо контуров (до 80м):'),
                          Text(
                            '$loops ${loops == 1 ? "контур" : (loops < 5 ? "контура" : "контуров")}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Расчётная теплоотдача:'),
                        Text(
                          '$totalWatts Вт (${_wattagePerSqM.round()} Вт/м²)',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: primaryColor),
          onPressed: _selectedZone == null
              ? null
              : () {
                  widget.controller.docStore.execute(
                    UpdateHeatedFloorZoneCommand(
                      zoneId: _selectedZone!.id,
                      pipeSpacingMm: _spacingMm,
                      pipeDiameterMm: _diameterMm,
                      feedLengthM: _feedM,
                      isElectric: _isElectric,
                      wattagePerSqM: _wattagePerSqM,
                    ),
                  );
                  Navigator.of(context).pop();
                  showFloatingSnackBar(
                    context,
                    'Параметры тёплого пола сохранены: ${totalPipeM.toStringAsFixed(1)} м трубы (${_spacingMm.round()} мм шаг)',
                  );
                },
          child: const Text('Применить к проекту'),
        ),
      ],
    );
  }
}
