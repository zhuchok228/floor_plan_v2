import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../domain/commands/engineering_commands.dart';
import '../../../domain/models/editor_enums.dart';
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
  HeatedFloorZone? _selectedZone;

  late double _areaSqM;
  late double _furniturePct;
  late double _spacingMm;
  late double _edgeWidthM;
  late double _edgeWallLengthM;

  late int _diameterMm;
  late String _layoutScheme;
  late double _feedM;
  late double _maxLoopLenM;

  late int _coilCount;
  late double _coilLengthM;

  late double _heatLossWatts;
  late bool _autoHeatLoss;
  late double _airTempC;
  late double _maxSurfaceTempC;
  late double _floorCoverR;
  late double _deltaTK;
  late double _screedMm;
  late double _screedLambda;

  late TextEditingController _areaCtrl;
  late TextEditingController _edgeWCtrl;
  late TextEditingController _edgeLCtrl;
  late TextEditingController _maxLoopCtrl;
  late TextEditingController _coilLenCtrl;
  late TextEditingController _coilCountCtrl;
  late TextEditingController _heatLossCtrl;
  late TextEditingController _airTempCtrl;
  late TextEditingController _deltaTCtrl;
  late TextEditingController _screedCtrl;
  late TextEditingController _lambdaCtrl;

  @override
  void initState() {
    super.initState();
    final doc = widget.controller.docStore.document;
    _selectedZone = widget.initialZone ??
        (doc.heatedFloorZones.isNotEmpty ? doc.heatedFloorZones.first : null);

    _areaCtrl = TextEditingController();
    _edgeWCtrl = TextEditingController();
    _edgeLCtrl = TextEditingController();
    _maxLoopCtrl = TextEditingController();
    _coilLenCtrl = TextEditingController();
    _coilCountCtrl = TextEditingController();
    _heatLossCtrl = TextEditingController();
    _airTempCtrl = TextEditingController();
    _deltaTCtrl = TextEditingController();
    _screedCtrl = TextEditingController();
    _lambdaCtrl = TextEditingController();

    _loadFromZone(_selectedZone);
  }

  void _loadFromZone(HeatedFloorZone? hf) {
    _areaSqM = hf?.netAreaSqM ?? 20.0;
    _furniturePct = hf?.furniturePercent ?? 0.0;
    _spacingMm = hf?.pipeSpacingMm ?? 150.0;
    _edgeWidthM = hf?.edgeZoneWidthM ?? 0.0;
    _edgeWallLengthM = hf?.edgeWallLengthM ?? 0.0;

    _diameterMm = hf?.pipeDiameterMm ?? 16;
    _layoutScheme = hf?.layoutScheme ?? 'snail';
    _feedM = hf?.feedLengthM ?? 4.0;
    _maxLoopLenM = hf?.maxLoopLengthM ?? 80.0;

    _coilCount = hf?.coilCount ?? 2;
    _coilLengthM = hf?.coilLengthM ?? 100.0;

    _autoHeatLoss = (hf?.heatLossWatts ?? 0.0) <= 0.0;
    _heatLossWatts = _autoHeatLoss
        ? (_areaSqM * (1.0 - _furniturePct / 100.0) * 70.0)
        : hf!.heatLossWatts;
    _airTempC = hf?.airTempC ?? 20.0;
    _maxSurfaceTempC = hf?.maxSurfaceTempC ?? 29.0;
    _floorCoverR = hf?.floorCoverR ?? 0.01;
    _deltaTK = hf?.deltaTK ?? 7.0;
    _screedMm = hf?.screedThicknessMm ?? 45.0;
    _screedLambda = hf?.screedLambda ?? 1.2;

    _syncControllers();
  }

  void _syncControllers() {
    _areaCtrl.text = _areaSqM.toStringAsFixed(1);
    _edgeWCtrl.text = _edgeWidthM.toStringAsFixed(1);
    _edgeLCtrl.text = _edgeWallLengthM.toStringAsFixed(1);
    _maxLoopCtrl.text = _maxLoopLenM.round().toString();
    _coilLenCtrl.text = _coilLengthM.round().toString();
    _coilCountCtrl.text = _coilCount.toString();
    _heatLossCtrl.text = _heatLossWatts.round().toString();
    _airTempCtrl.text = _airTempC.toStringAsFixed(0);
    _deltaTCtrl.text = _deltaTK.toStringAsFixed(0);
    _screedCtrl.text = _screedMm.round().toString();
    _lambdaCtrl.text = _screedLambda.toStringAsFixed(1);
  }

  @override
  void dispose() {
    _areaCtrl.dispose();
    _edgeWCtrl.dispose();
    _edgeLCtrl.dispose();
    _maxLoopCtrl.dispose();
    _coilLenCtrl.dispose();
    _coilCountCtrl.dispose();
    _heatLossCtrl.dispose();
    _airTempCtrl.dispose();
    _deltaTCtrl.dispose();
    _screedCtrl.dispose();
    _lambdaCtrl.dispose();
    super.dispose();
  }

  void _onSelectZone(HeatedFloorZone? hf) {
    if (hf == null) return;
    setState(() {
      _selectedZone = hf;
      _loadFromZone(hf);
    });
  }

  HeatedFloorZone _buildPreviewDraft() {
    return HeatedFloorZone(
      id: _selectedZone?.id,
      zoneId: _selectedZone?.zoneId ?? '',
      name: _selectedZone?.name ?? 'Расчёт',
      polygon: _selectedZone?.polygon ?? const [],
      netAreaSqM: _areaSqM,
      pipeSpacingMm: _spacingMm,
      pipeDiameterMm: _diameterMm,
      feedLengthM: _feedM,
      furniturePercent: _furniturePct,
      edgeZoneWidthM: _edgeWidthM,
      edgeWallLengthM: _edgeWallLengthM,
      layoutScheme: _layoutScheme,
      maxLoopLengthM: _maxLoopLenM,
      heatLossWatts: _autoHeatLoss ? 0.0 : _heatLossWatts,
      airTempC: _airTempC,
      maxSurfaceTempC: _maxSurfaceTempC,
      floorCoverR: _floorCoverR,
      deltaTK: _deltaTK,
      screedThicknessMm: _screedMm,
      screedLambda: _screedLambda,
      coilCount: _coilCount,
      coilLengthM: _coilLengthM,
    );
  }

  double? _parseD(String raw) =>
      double.tryParse(raw.replaceAll(',', '.').trim());

  @override
  Widget build(BuildContext context) {
    final isDark = widget.controller.uiStore.isDarkTheme;
    final doc = widget.controller.docStore.document;
    final zones = doc.heatedFloorZones;
    final isCompact = isCompactScreen(context);
    final screenH = MediaQuery.sizeOf(context).height;
    final primaryColor = const Color(0xFFEA580C);
    final bgCol = isDark ? const Color(0xFF1E293B) : Colors.white;
    final cardBg =
        isDark ? const Color(0xFF0F172A).withValues(alpha: 0.65) : const Color(0xFFF8FAFC);
    final borderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textCol = isDark ? Colors.white : const Color(0xFF0F172A);
    final subCol = isDark ? Colors.white70 : const Color(0xFF475569);

    final draft = _buildPreviewDraft();
    final calc = EngineeringCalculator.calculateHeatedFloor(draft);
    final coilPlan = calc.coilPlan;

    final Color bannerColor = switch (calc.overallLevel) {
      HeatedFloorAlertLevel.danger => const Color(0xFFEF4444),
      HeatedFloorAlertLevel.warning => const Color(0xFFF59E0B),
      HeatedFloorAlertLevel.info => const Color(0xFF10B981),
    };

    return Dialog(
      backgroundColor: bgCol,
      insetPadding: adaptiveDialogInsetPadding(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: adaptiveDialogWidth(context, 560),
          maxHeight: screenH * 0.90,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: EdgeInsets.fromLTRB(
                isCompact ? 14 : 20,
                12,
                isCompact ? 8 : 12,
                10,
              ),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: borderCol)),
              ),
              child: Row(
                children: [
                  Icon(Icons.calculate_outlined, color: primaryColor, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Калькулятор водяного тёплого пола',
                          style: TextStyle(
                            fontSize: isCompact ? 15 : 16,
                            fontWeight: FontWeight.bold,
                            color: textCol,
                          ),
                        ),
                        Text(
                          'СП 60.13330.2020 · EN 1264-2 · раскрой бухт',
                          style: TextStyle(fontSize: 11, color: subCol),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, size: 20, color: subCol),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Body
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 14 : 20,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Zone selector + Custom zone draw button
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Зона укладки:',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: subCol,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.controller.uiStore
                                .setSelectedTool(EditorTool.drawHeatedFloorZone);
                            showFloatingSnackBar(
                              context,
                              'Проведите по плану, чтобы задать зону тёплого пола',
                            );
                          },
                          icon: Icon(Icons.crop_free_rounded,
                              size: 16, color: primaryColor),
                          label: Text(
                            'Нарисовать зону',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (zones.isEmpty) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: Colors.amber.withValues(alpha: 0.4)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'В проекте нет сохранённых зон ТП. Вы можете прикинуть расчёт ниже, нарисовать свою зону на плане или выбрать комнату:',
                              style: TextStyle(fontSize: 12),
                            ),
                            if (doc.zones.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final z in doc.zones)
                                    ActionChip(
                                      visualDensity: VisualDensity.compact,
                                      avatar: const Icon(Icons.add, size: 15),
                                      label: Text(z.name),
                                      onPressed: () {
                                        final hf = EngineeringCalculator
                                            .buildHeatedFloorZone(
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
                            ],
                          ],
                        ),
                      ),
                    ] else
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 2),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<HeatedFloorZone>(
                            isExpanded: true,
                            value: _selectedZone,
                            dropdownColor: bgCol,
                            items: zones
                                .map(
                                  (z) => DropdownMenuItem(
                                    value: z,
                                    child: Text(
                                      '${z.name} (${z.netAreaSqM.toStringAsFixed(1)} м²)',
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: textCol,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: _onSelectZone,
                          ),
                        ),
                      ),

                    const SizedBox(height: 14),

                    // Section 1: Геометрия помещения и раскладка
                    _sectionTitle('1. Геометрия и шаг укладки', textCol),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _areaCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Площадь зоны, м²',
                              isDense: true,
                            ),
                            onChanged: (v) {
                              final p = _parseD(v);
                              if (p != null && p >= 0.5 && p <= 500) {
                                setState(() {
                                  _areaSqM = p;
                                  if (_autoHeatLoss) {
                                    _heatLossWatts = _areaSqM *
                                        (1.0 - _furniturePct / 100.0) *
                                        70.0;
                                    _heatLossCtrl.text =
                                        _heatLossWatts.round().toString();
                                  }
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Занято мебелью: ${_furniturePct.round()}%',
                                style: TextStyle(fontSize: 11.5, color: subCol),
                              ),
                              Slider(
                                value: _furniturePct.clamp(0.0, 60.0),
                                min: 0.0,
                                max: 60.0,
                                divisions: 12,
                                onChanged: (v) => setState(() {
                                  _furniturePct = v;
                                  if (_autoHeatLoss) {
                                    _heatLossWatts = _areaSqM *
                                        (1.0 - _furniturePct / 100.0) *
                                        70.0;
                                    _heatLossCtrl.text =
                                        _heatLossWatts.round().toString();
                                  }
                                }),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Шаг укладки основной зоны:',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: subCol,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final step in [100.0, 150.0, 200.0, 250.0, 300.0])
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
                    const SizedBox(height: 10),
                    Text(
                      'Схема укладки:',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: subCol,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: const Text('Улитка (бифилярная)'),
                          selected: _layoutScheme == 'snail',
                          onSelected: (v) {
                            if (v) setState(() => _layoutScheme = 'snail');
                          },
                        ),
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: const Text('Змейка (меандр)'),
                          selected: _layoutScheme == 'serpentine',
                          onSelected: (v) {
                            if (v) setState(() => _layoutScheme = 'serpentine');
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Краевая зона у наружных стен (шаг 100 мм):',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: subCol,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _edgeWCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Ширина полосы, м (0–1)',
                              isDense: true,
                            ),
                            onChanged: (v) {
                              final p = _parseD(v);
                              if (p != null && p >= 0 && p <= 2.0) {
                                setState(() => _edgeWidthM = p);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _edgeLCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Длина наруж. стен, м',
                              isDense: true,
                            ),
                            onChanged: (v) {
                              final p = _parseD(v);
                              if (p != null && p >= 0 && p <= 100.0) {
                                setState(() => _edgeWallLengthM = p);
                              }
                            },
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),
                    // Section 2: Труба и контуры
                    _sectionTitle('2. Труба и контуры', textCol),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final d in [16, 17, 20])
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text('Ø$d × 2,0 мм'),
                            selected: _diameterMm == d,
                            onSelected: (v) {
                              if (v) {
                                setState(() {
                                  _diameterMm = d;
                                  _maxLoopLenM = switch (d) {
                                    17 => 90.0,
                                    20 => 100.0,
                                    _ => 80.0,
                                  };
                                  _maxLoopCtrl.text =
                                      _maxLoopLenM.round().toString();
                                });
                              }
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Подводка к коллектору: ${_feedM.toStringAsFixed(1)} м (учитывается ×2: подача + обратка)',
                      style: TextStyle(fontSize: 12, color: subCol),
                    ),
                    Slider(
                      value: _feedM.clamp(0.0, 25.0),
                      min: 0.0,
                      max: 25.0,
                      divisions: 50,
                      onChanged: (v) => setState(() => _feedM = v),
                    ),
                    TextField(
                      controller: _maxLoopCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Макс. длина одного контура, м (норма 80 м)',
                        isDense: true,
                      ),
                      onChanged: (v) {
                        final p = _parseD(v);
                        if (p != null && p >= 30.0 && p <= 150.0) {
                          setState(() => _maxLoopLenM = p);
                        }
                      },
                    ),

                    const SizedBox(height: 14),
                    // Section 3: Бухты трубы и раскрой
                    _sectionTitle('3. Бухты трубы и раскрой по контурам', textCol),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: _coilCount > 0
                                    ? () => setState(() {
                                          _coilCount--;
                                          _coilCountCtrl.text =
                                              _coilCount.toString();
                                        })
                                    : null,
                              ),
                              Expanded(
                                child: TextField(
                                  controller: _coilCountCtrl,
                                  textAlign: TextAlign.center,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Бухт, шт.',
                                    isDense: true,
                                  ),
                                  onChanged: (v) {
                                    final n = int.tryParse(v.trim());
                                    if (n != null && n >= 0 && n <= 100) {
                                      setState(() => _coilCount = n);
                                    }
                                  },
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.add_circle_outline),
                                onPressed: () => setState(() {
                                  _coilCount++;
                                  _coilCountCtrl.text = _coilCount.toString();
                                }),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _coilLenCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Метров в бухте',
                              isDense: true,
                            ),
                            onChanged: (v) {
                              final p = _parseD(v);
                              if (p != null && p >= 20.0 && p <= 1000.0) {
                                setState(() => _coilLengthM = p);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final presetLen in [100.0, 200.0, 240.0, 500.0])
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text('${presetLen.round()} м'),
                            selected: (_coilLengthM - presetLen).abs() < 0.5,
                            onSelected: (v) {
                              if (v) {
                                setState(() {
                                  _coilLengthM = presetLen;
                                  _coilLenCtrl.text =
                                      presetLen.round().toString();
                                });
                              }
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (coilPlan.isEnough
                                ? const Color(0xFF10B981)
                                : Colors.amber)
                            .withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: (coilPlan.isEnough
                                  ? const Color(0xFF10B981)
                                  : Colors.amber)
                              .withValues(alpha: 0.45),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            coilPlan.cannotFitSingleLoop
                                ? 'Контур больше бухты!'
                                : (coilPlan.isEnough
                                    ? 'Бухт достаточно (нужно ${coilPlan.requiredCoilCount} из $_coilCount)'
                                    : 'Нужно ${coilPlan.requiredCoilCount} бухт × ${coilPlan.coilLengthM.round()} м (не хватает ${coilPlan.missingCoils})'),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: coilPlan.isEnough
                                  ? const Color(0xFF10B981)
                                  : Colors.amber.shade700,
                            ),
                          ),
                          if (coilPlan.recommendation.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              coilPlan.recommendation,
                              style: TextStyle(fontSize: 11.5, color: subCol),
                            ),
                          ],
                          if (coilPlan.allocations.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            for (final a in coilPlan.allocations)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Text(
                                  '• Бухта №${a.coilNumber} (${a.coilLengthM.round()} м): контуры ${a.loopNumbers.map((n) => "К$n").join(" + ")} (${a.usedM.toStringAsFixed(0)} м) → остаток ${a.leftoverM.toStringAsFixed(1)} м',
                                  style: TextStyle(fontSize: 11.5, color: textCol),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 10),
                    // Section 4: Теплотехника (collapsible)
                    Theme(
                      data: Theme.of(context)
                          .copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: _sectionTitle(
                            '4. Теплотехника (СП 60 / EN 1264-2)', textCol),
                        children: [
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _heatLossCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration: const InputDecoration(
                                    labelText: 'Теплопотери, Вт',
                                    isDense: true,
                                  ),
                                  onChanged: (v) {
                                    final p = _parseD(v);
                                    if (p != null && p >= 50 && p <= 20000) {
                                      setState(() {
                                        _autoHeatLoss = false;
                                        _heatLossWatts = p;
                                      });
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _airTempCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration: const InputDecoration(
                                    labelText: 'Воздух, °C',
                                    isDense: true,
                                  ),
                                  onChanged: (v) {
                                    final p = _parseD(v);
                                    if (p != null && p >= 15 && p <= 30) {
                                      setState(() => _airTempC = p);
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<double>(
                            key: ValueKey('hf_room_${_selectedZone?.id}_$_maxSurfaceTempC'),
                            initialValue: _maxSurfaceTempC,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Тип помещения (СП 60.13330 п.14.18)',
                              isDense: true,
                            ),
                            dropdownColor: bgCol,
                            items: const [
                              DropdownMenuItem(
                                value: 29.0,
                                child: Text('Постоянное пребывание (макс. 29 °C)'),
                              ),
                              DropdownMenuItem(
                                value: 31.0,
                                child: Text('Временное / Санузел (макс. 31 °C)'),
                              ),
                              DropdownMenuItem(
                                value: 23.0,
                                child: Text('Дошкольное (макс. 23 °C)'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _maxSurfaceTempC = v);
                              }
                            },
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<double>(
                            key: ValueKey('hf_cov_${_selectedZone?.id}_$_floorCoverR'),
                            initialValue: _floorCoverR,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Напольное покрытие (EN 1264-3)',
                              isDense: true,
                            ),
                            dropdownColor: bgCol,
                            items: const [
                              DropdownMenuItem(
                                value: 0.01,
                                child: Text('Плитка / керамогранит (R=0,01)'),
                              ),
                              DropdownMenuItem(
                                value: 0.05,
                                child: Text('Тонкий ламинат (R=0,05)'),
                              ),
                              DropdownMenuItem(
                                value: 0.10,
                                child: Text('Ламинат / паркет (R=0,10)'),
                              ),
                              DropdownMenuItem(
                                value: 0.15,
                                child: Text('Ковролин / массив (R=0,15)'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _floorCoverR = v);
                            },
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _deltaTCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration: const InputDecoration(
                                    labelText: 'Перепад Δt, K',
                                    isDense: true,
                                  ),
                                  onChanged: (v) {
                                    final p = _parseD(v);
                                    if (p != null && p >= 3 && p <= 15) {
                                      setState(() => _deltaTK = p);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _screedCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration: const InputDecoration(
                                    labelText: 'Стяжка, мм',
                                    isDense: true,
                                  ),
                                  onChanged: (v) {
                                    final p = _parseD(v);
                                    if (p != null && p >= 20 && p <= 120) {
                                      setState(() => _screedMm = p);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _lambdaCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration: const InputDecoration(
                                    labelText: 'λ стяжки',
                                    isDense: true,
                                  ),
                                  onChanged: (v) {
                                    final p = _parseD(v);
                                    if (p != null && p >= 0.5 && p <= 2.5) {
                                      setState(() => _screedLambda = p);
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),

                    const SizedBox(height: 10),

                    // Headline Status & Results Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: bannerColor.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: bannerColor.withValues(alpha: 0.4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.inventory_2_outlined,
                                  color: bannerColor, size: 19),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${calc.totalPipeM.toStringAsFixed(1)} м трубы · ${calc.loops} контур(ов)',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: bannerColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (calc.fixHint != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Рекомендация: ${calc.fixHint}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: textCol,
                              ),
                            ),
                          ],
                          const Divider(height: 14),
                          buildAdaptiveKvRow(
                            label: 'Активная площадь обогрева:',
                            value: '${calc.activeAreaSqM.toStringAsFixed(2)} м²',
                            labelColor: subCol,
                            valueColor: textCol,
                          ),
                          buildAdaptiveKvRow(
                            label: 'Основная зона:',
                            value: '${calc.mainPipeM.toStringAsFixed(1)} м',
                            labelColor: subCol,
                            valueColor: textCol,
                          ),
                          if (calc.edgePipeM > 0)
                            buildAdaptiveKvRow(
                              label: 'Краевая зона (шаг 100 мм):',
                              value: '${calc.edgePipeM.toStringAsFixed(1)} м',
                              labelColor: subCol,
                              valueColor: textCol,
                            ),
                          buildAdaptiveKvRow(
                            label: 'Подводка (подача + обратка):',
                            value: '${calc.manifoldFeedM.toStringAsFixed(1)} м',
                            labelColor: subCol,
                            valueColor: textCol,
                          ),
                          buildAdaptiveKvRow(
                            label: 'Расход на 1 м²:',
                            value: '${calc.pipePerSqM.toStringAsFixed(2)} м/м²',
                            labelColor: subCol,
                            valueColor: textCol,
                          ),
                          buildAdaptiveKvRow(
                            label:
                                'Средняя длина контура (≤ ${_maxLoopLenM.round()} м):',
                            value: '${calc.loopLengthM.toStringAsFixed(1)} м',
                            labelColor: subCol,
                            valueColor: primaryColor,
                          ),
                          buildAdaptiveKvRow(
                            label: 'Объём теплоносителя:',
                            value: '${calc.waterVolumeL.toStringAsFixed(1)} л',
                            labelColor: subCol,
                            valueColor: textCol,
                          ),
                          const Divider(height: 14),
                          buildAdaptiveKvRow(
                            label: 'Теплоотдача / предел СП:',
                            value:
                                '${calc.specificFluxWPerSqM.toStringAsFixed(0)} / ${calc.maxFluxWPerSqM.toStringAsFixed(0)} Вт/м²',
                            labelColor: subCol,
                            valueColor: calc.specificFluxWPerSqM >
                                    calc.maxFluxWPerSqM
                                ? Colors.redAccent
                                : textCol,
                          ),
                          buildAdaptiveKvRow(
                            label: 'Температура поверхности / норма:',
                            value:
                                '${calc.surfaceTempC.toStringAsFixed(1)} / ${calc.maxSurfaceTempC.round()} °C',
                            labelColor: subCol,
                            valueColor: textCol,
                          ),
                          buildAdaptiveKvRow(
                            label: 'Подача / обратка теплоносителя:',
                            value:
                                '${calc.supplyTempC.toStringAsFixed(1)} / ${calc.returnTempC.toStringAsFixed(1)} °C',
                            labelColor: subCol,
                            valueColor: calc.supplyTempC > 50.0
                                ? Colors.redAccent
                                : textCol,
                          ),
                          const Divider(height: 14),
                          buildAdaptiveKvRow(
                            label: 'Расход через контур / общий:',
                            value:
                                '${calc.flowLoopLpm.toStringAsFixed(2)} / ${calc.flowTotalLpm.toStringAsFixed(2)} л/мин',
                            labelColor: subCol,
                            valueColor: textCol,
                          ),
                          buildAdaptiveKvRow(
                            label: 'Скорость / Потери давления:',
                            value:
                                '${calc.velocityMs.toStringAsFixed(2)} м/с · ${calc.pressureDropKpa.toStringAsFixed(1)} кПа',
                            labelColor: subCol,
                            valueColor: calc.pressureDropKpa > 25.0
                                ? Colors.redAccent
                                : textCol,
                          ),
                        ],
                      ),
                    ),

                    if (calc.warnings.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      for (final w in calc.warnings)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: switch (w.level) {
                                HeatedFloorAlertLevel.danger => Colors.redAccent,
                                HeatedFloorAlertLevel.warning => Colors.amber,
                                HeatedFloorAlertLevel.info => borderCol,
                              },
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                w.title,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: switch (w.level) {
                                    HeatedFloorAlertLevel.danger =>
                                      Colors.redAccent,
                                    HeatedFloorAlertLevel.warning =>
                                      Colors.amber.shade700,
                                    HeatedFloorAlertLevel.info => textCol,
                                  },
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                w.message,
                                style: TextStyle(fontSize: 11.5, color: subCol),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),

            // Footer buttons
            Container(
              padding: EdgeInsets.fromLTRB(
                isCompact ? 14 : 20,
                10,
                isCompact ? 14 : 20,
                12,
              ),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: borderCol)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Отмена'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: primaryColor),
                      onPressed: _selectedZone == null
                          ? null
                          : () {
                              widget.controller.docStore.execute(
                                UpdateHeatedFloorZoneCommand(
                                  zoneId: _selectedZone!.id,
                                  netAreaSqM: _areaSqM,
                                  pipeSpacingMm: _spacingMm,
                                  pipeDiameterMm: _diameterMm,
                                  feedLengthM: _feedM,
                                  isElectric: false,
                                  furniturePercent: _furniturePct,
                                  edgeZoneWidthM: _edgeWidthM,
                                  edgeWallLengthM: _edgeWallLengthM,
                                  layoutScheme: _layoutScheme,
                                  maxLoopLengthM: _maxLoopLenM,
                                  heatLossWatts:
                                      _autoHeatLoss ? 0.0 : _heatLossWatts,
                                  airTempC: _airTempC,
                                  maxSurfaceTempC: _maxSurfaceTempC,
                                  floorCoverR: _floorCoverR,
                                  deltaTK: _deltaTK,
                                  screedThicknessMm: _screedMm,
                                  screedLambda: _screedLambda,
                                  coilCount: _coilCount,
                                  coilLengthM: _coilLengthM,
                                ),
                              );
                              Navigator.of(context).pop();
                              showFloatingSnackBar(
                                context,
                                'Сохранено: ${calc.totalPipeM.toStringAsFixed(1)} м, ${calc.loops} конт. (шаг ${_spacingMm.round()} мм)',
                              );
                            },
                      child: const Text('Применить'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String text, Color color) => Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      );
}
