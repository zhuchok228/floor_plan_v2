import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../domain/commands/electrical_commands.dart';
import '../../../domain/models/editor_enums.dart';
import '../../../domain/models/electrical_panel_config.dart';
import '../../electrical_pro/electrical_pro_calculator.dart';
import '../utils/cad_ui_helpers.dart';

Future<void> showElectricalCalculatorDialog(
  BuildContext context,
  AppController controller,
) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _ElectricalCalculatorDialog(controller: controller),
  );
}

class _ElectricalCalculatorDialog extends StatefulWidget {
  final AppController controller;

  const _ElectricalCalculatorDialog({required this.controller});

  @override
  State<_ElectricalCalculatorDialog> createState() =>
      _ElectricalCalculatorDialogState();
}

class _ElectricalCalculatorDialogState
    extends State<_ElectricalCalculatorDialog> {
  void _updatePanelConfig(void Function(ElectricalPanelConfig cfg) mutate) {
    final next = widget.controller.docStore.document.electricalPanelConfig.clone();
    mutate(next);
    widget.controller.docStore.execute(UpdateElectricalPanelConfigCommand(next));
  }

  Future<void> _openEditLineDialog(
    BuildContext context,
    ElectricalCircuitLineReport line, {
    bool isNew = false,
  }) async {
    final isDark = widget.controller.uiStore.isDarkTheme;
    final cfg = widget.controller.docStore.document.electricalPanelConfig;
    final existingCustom =
        cfg.customGroups.where((g) => g.id == line.id).firstOrNull;

    final nameCtrl = TextEditingController(text: line.name);
    final codeCtrl = TextEditingController(text: line.code);
    final manualWCtrl = TextEditingController(
      text: (existingCustom?.manualPowerWatts ??
              (line.itemIds.isEmpty ? line.totalWatts : 0.0))
          .round()
          .toString(),
    );

    int breakerAmps = line.breakerAmps;
    String breakerCurve = line.breakerCurve;
    String cableGauge = line.cableGauge;
    int rcdMa = line.rcdMa;
    bool isRcbo = line.isRcbo;
    bool isUnint = line.isUninterruptible;
    bool isWet = line.isWetZone;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          insetPadding: adaptiveDialogInsetPadding(ctx),
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          title: Text(
            isNew ? 'Новая линия в щите' : 'Настройка линии ${line.code}',
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
          ),
          content: SizedBox(
            width: adaptiveDialogWidth(ctx, 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 84,
                        child: TextField(
                          controller: codeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Код',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Название линии',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (line.itemIds.isEmpty) ...[
                    TextField(
                      controller: manualWCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Расчётная мощность (Вт)',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const Text(
                    'Номинал автомата:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final a in [10, 16, 20, 25, 32, 40])
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text('$a А'),
                          selected: breakerAmps == a,
                          onSelected: (_) => setDlg(() => breakerAmps = a),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Кабель ВВГнг-LS:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final g in ['3×1.5', '3×2.5', '3×4', '3×6', '3×10'])
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(g),
                          selected: cableGauge == g,
                          onSelected: (_) => setDlg(() => cableGauge = g),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('Характеристика:', style: TextStyle(fontSize: 12)),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: const Text('B'),
                        selected: breakerCurve == 'B',
                        onSelected: (_) => setDlg(() => breakerCurve = 'B'),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: const Text('C'),
                        selected: breakerCurve == 'C',
                        onSelected: (_) => setDlg(() => breakerCurve = 'C'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Дифзащита (УЗО / Диф):',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final ma in [0, 30, 10])
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(ma == 0 ? 'Без УЗО' : '$ma мА'),
                          selected: rcdMa == ma,
                          onSelected: (_) => setDlg(() => rcdMa = ma),
                        ),
                    ],
                  ),
                  if (rcdMa > 0)
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Отдельный дифавтомат (2P)',
                        style: TextStyle(fontSize: 12.5),
                      ),
                      value: isRcbo,
                      onChanged: (v) => setDlg(() => isRcbo = v),
                    ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Неотключаемая линия (24/7)',
                      style: TextStyle(fontSize: 12.5),
                    ),
                    value: isUnint,
                    onChanged: (v) => setDlg(() => isUnint = v),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Влажная зона',
                      style: TextStyle(fontSize: 12.5),
                    ),
                    value: isWet,
                    onChanged: (v) => setDlg(() => isWet = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            if (!isNew && existingCustom != null)
              TextButton(
                onPressed: () {
                  _updatePanelConfig((c) {
                    c.customGroups.removeWhere((g) => g.id == existingCustom.id);
                  });
                  Navigator.pop(ctx, false);
                },
                child: const Text(
                  'Удалить',
                  style: TextStyle(color: Colors.redAccent),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final parsedW =
          double.tryParse(manualWCtrl.text.replaceAll(',', '.').trim()) ?? 0.0;
      final group = ElectricalPanelGroup(
        id: existingCustom?.id,
        code: codeCtrl.text.trim().isEmpty ? line.code : codeCtrl.text.trim(),
        name: nameCtrl.text.trim().isEmpty ? line.name : nameCtrl.text.trim(),
        breakerAmps: breakerAmps,
        breakerCurve: breakerCurve,
        cableGauge: cableGauge,
        rcdMa: rcdMa,
        isRcbo: isRcbo,
        isUninterruptible: isUnint,
        isWetZone: isWet,
        manualPowerWatts: line.itemIds.isEmpty ? parsedW : 0.0,
        assignedItemIds: List<String>.from(line.itemIds),
      );
      _updatePanelConfig((c) {
        final idx = existingCustom != null
            ? c.customGroups.indexWhere((g) => g.id == existingCustom.id)
            : -1;
        if (idx >= 0) {
          c.customGroups[idx] = group;
        } else {
          c.customGroups.add(group);
        }
      });
    }

    nameCtrl.dispose();
    codeCtrl.dispose();
    manualWCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.controller.uiStore.isDarkTheme;
    final isCompact = isCompactScreen(context);
    final screenH = MediaQuery.sizeOf(context).height;
    final bgCol = isDark ? const Color(0xFF1E293B) : Colors.white;
    final cardBg = isDark
        ? const Color(0xFF0F172A).withValues(alpha: 0.65)
        : const Color(0xFFF8FAFC);
    final borderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textCol = isDark ? Colors.white : const Color(0xFF0F172A);
    final subCol = isDark ? Colors.white70 : const Color(0xFF475569);
    const accent = Color(0xFFF59E0B);

    return ListenableBuilder(
      listenable: widget.controller.docStore,
      builder: (context, _) {
        final doc = widget.controller.docStore.document;
        final report = ElectricalProCalculator.calculateDetailedLoad(doc);
        final cfg = report.panelConfig;

        return Dialog(
          backgroundColor: bgCol,
          insetPadding: adaptiveDialogInsetPadding(context),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: adaptiveDialogWidth(context, 680),
              maxHeight: screenH * 0.92,
            ),
            child: DefaultTabController(
              length: 3,
              child: Column(
                children: [
                  // Header
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      isCompact ? 14 : 20,
                      12,
                      isCompact ? 8 : 12,
                      8,
                    ),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: borderCol)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.electric_bolt_rounded,
                              color: accent,
                              size: 22,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Калькулятор электрики и щит',
                                    style: TextStyle(
                                      fontSize: isCompact ? 15 : 16.5,
                                      fontWeight: FontWeight.bold,
                                      color: textCol,
                                    ),
                                  ),
                                  Text(
                                    '1 фаза 230 В · ПУЭ-7 / СП 256 · ввод ${cfg.inputBreakerAmps} А',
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
                        const TabBar(
                          indicatorColor: accent,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                          tabs: [
                            Tab(text: 'Нагрузки и линии'),
                            Tab(text: 'Сборка щита'),
                            Tab(text: 'Смета и кабель'),
                          ],
                        ),
                      ],
                    ),
                  ),

                  Expanded(
                    child: TabBarView(
                      children: [
                        _buildLoadsTab(
                          context,
                          report,
                          isDark,
                          cardBg,
                          borderCol,
                          textCol,
                          subCol,
                        ),
                        _buildPanelTab(
                          context,
                          report,
                          isDark,
                          cardBg,
                          borderCol,
                          textCol,
                          subCol,
                        ),
                        _buildBomTab(
                          context,
                          report,
                          isDark,
                          cardBg,
                          borderCol,
                          textCol,
                          subCol,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLoadsTab(
    BuildContext context,
    ElectricalLoadReport report,
    bool isDark,
    Color cardBg,
    Color borderCol,
    Color textCol,
    Color subCol,
  ) {
    final cfg = report.panelConfig;
    final overInput = report.calculatedPowerKw > report.inputLimitKw + 0.05;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: overInput ? Colors.redAccent : borderCol,
              ),
            ),
            child: Column(
              children: [
                buildAdaptiveKvRow(
                  label: 'Установленная мощность:',
                  value: '${report.installedPowerKw.toStringAsFixed(2)} кВт',
                  labelColor: subCol,
                  valueColor: textCol,
                ),
                buildAdaptiveKvRow(
                  label:
                      'Расчётная (Кс=${cfg.demandFactor.toStringAsFixed(2)}):',
                  value:
                      '${report.calculatedPowerKw.toStringAsFixed(2)} кВт (${report.calculatedCurrentA.toStringAsFixed(1)} А)',
                  labelColor: subCol,
                  valueColor:
                      overInput ? Colors.redAccent : const Color(0xFF10B981),
                ),
                buildAdaptiveKvRow(
                  label: 'Вводной автомат 2P:',
                  value:
                      'C${cfg.inputBreakerAmps} А (лимит ${report.inputLimitKw.toStringAsFixed(1)} кВт)',
                  labelColor: subCol,
                  valueColor: textCol,
                ),
                buildAdaptiveKvRow(
                  label: 'Корпус щита (DIN):',
                  value:
                      '${report.enclosureModules} мод. (занято ${report.usedModules}, запас ${report.reserveModules})',
                  labelColor: subCol,
                  valueColor: const Color(0xFF0D99FF),
                ),
              ],
            ),
          ),
          if (!report.hasExplicitPanel) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.electrical_services_rounded, size: 17),
                label: const Text('Установить электрощиток на план'),
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.controller.uiStore.setPendingElectricalPreset((
                    type: ElectricalType.socket,
                    subType: 'electrical_panel',
                    name: 'Электрощиток',
                    defaultHeightMm: 1500.0,
                  ));
                  widget.controller.uiStore
                      .setSelectedTool(EditorTool.overview);
                  showFloatingSnackBar(
                    context,
                    'Кликните на стене у входа, чтобы установить электрощиток',
                  );
                },
              ),
            ),
          ],
          if (report.alerts.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Проверки по ПУЭ / СП 256:',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: textCol,
              ),
            ),
            const SizedBox(height: 6),
            for (final a in report.alerts)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: switch (a.level) {
                    ElectricalAlertLevel.danger =>
                      Colors.redAccent.withValues(alpha: 0.12),
                    ElectricalAlertLevel.warning =>
                      Colors.amber.withValues(alpha: 0.12),
                    ElectricalAlertLevel.info =>
                      const Color(0xFF0D99FF).withValues(alpha: 0.10),
                  },
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: switch (a.level) {
                      ElectricalAlertLevel.danger => Colors.redAccent,
                      ElectricalAlertLevel.warning => Colors.amber,
                      ElectricalAlertLevel.info => const Color(0xFF0D99FF),
                    },
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.title,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: switch (a.level) {
                          ElectricalAlertLevel.danger => Colors.redAccent,
                          ElectricalAlertLevel.warning => Colors.amber.shade700,
                          ElectricalAlertLevel.info => const Color(0xFF0D99FF),
                        },
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      a.message,
                      style: TextStyle(fontSize: 11.5, color: subCol),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Группы и линии (${report.lines.length}):',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: textCol,
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.add_circle_outline, size: 17),
                label: const Text('Добавить линию'),
                onPressed: () {
                  final nextCode = 'Д${report.lines.length + 1}';
                  _openEditLineDialog(
                    context,
                    ElectricalCircuitLineReport(
                      id: '',
                      code: nextCode,
                      name: 'Доп. линия',
                      isCustom: true,
                      isLighting: false,
                      isUninterruptible: false,
                      isWetZone: false,
                      isRcbo: false,
                      rcdMa: 30,
                      itemIds: const [],
                      consumerSummary: const [],
                      totalWatts: 1500,
                      designCurrentA: 6.5,
                      breakerAmps: 16,
                      breakerCurve: 'C',
                      cableGauge: '3×2.5',
                      cableLengthM: 0,
                      voltageDropPercent: 0,
                      isOverloaded: false,
                      hasCableMismatch: false,
                      hasVoltageDropWarning: false,
                      hasVoltageDropDanger: false,
                    ),
                    isNew: true,
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (report.lines.isEmpty)
            Text(
              'Разместите розетки и светильники на плане (и выберите потребителей в настройках розетки) или добавьте линию вручную.',
              style: TextStyle(fontSize: 12, color: subCol),
            )
          else
            for (final line in report.lines)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (line.isOverloaded || line.hasCableMismatch)
                        ? Colors.redAccent
                        : (line.isUninterruptible
                            ? const Color(0xFF10B981).withValues(alpha: 0.6)
                            : borderCol),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: (line.isUninterruptible
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF0D99FF))
                                .withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            line.code,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: line.isUninterruptible
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFF0D99FF),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            line.name,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: textCol,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: Icon(Icons.edit_outlined, size: 17, color: subCol),
                          tooltip: 'Изменить автомат / кабель',
                          onPressed: () => _openEditLineDialog(context, line),
                        ),
                      ],
                    ),
                    if (line.consumerSummary.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        line.consumerSummary.join(', '),
                        style: TextStyle(fontSize: 11, color: subCol),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _specPill(
                          '${line.breakerCurve}${line.breakerAmps} А',
                          line.isOverloaded ? Colors.redAccent : const Color(0xFF0D99FF),
                        ),
                        _specPill(
                          'ВВГнг ${line.cableGauge}',
                          line.hasCableMismatch ? Colors.redAccent : subCol,
                        ),
                        if (line.rcdMa > 0)
                          _specPill(
                            '${line.isRcbo ? "Диф" : "УЗО"} ${line.rcdMa} мА',
                            const Color(0xFF06B6D4),
                          ),
                        if (line.isUninterruptible)
                          _specPill('24/7', const Color(0xFF10B981)),
                        _specPill(
                          '${line.totalWatts.round()} Вт (${line.designCurrentA.toStringAsFixed(1)} А)',
                          textCol,
                        ),
                        if (line.cableLengthM > 0)
                          _specPill(
                            '~${line.cableLengthM.toStringAsFixed(1)} м · ΔU ${line.voltageDropPercent.toStringAsFixed(1)}%',
                            line.hasVoltageDropDanger
                                ? Colors.redAccent
                                : (line.hasVoltageDropWarning
                                    ? Colors.amber.shade700
                                    : subCol),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildPanelTab(
    BuildContext context,
    ElectricalLoadReport report,
    bool isDark,
    Color cardBg,
    Color borderCol,
    Color textCol,
    Color subCol,
  ) {
    final cfg = report.panelConfig;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderCol),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Параметры ввода и автоматики (1Ф 230 В):',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: textCol,
                  ),
                ),
                const SizedBox(height: 8),
                Text('Вводной автомат:', style: TextStyle(fontSize: 11.5, color: subCol)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final a in [25, 32, 40, 50, 63])
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text('$a А'),
                        selected: cfg.inputBreakerAmps == a,
                        onSelected: (_) =>
                            _updatePanelConfig((c) => c.inputBreakerAmps = a),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Коэффициент спроса (одновременности) Кс: ${cfg.demandFactor.toStringAsFixed(2)}',
                  style: TextStyle(fontSize: 11.5, color: subCol),
                ),
                Slider(
                  value: cfg.demandFactor.clamp(0.4, 1.0),
                  min: 0.4,
                  max: 1.0,
                  divisions: 12,
                  onChanged: (v) => _updatePanelConfig((c) => c.demandFactor = v),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Реле напряжения (защита от скачков и обрыва нуля)',
                    style: TextStyle(fontSize: 12.5, color: textCol),
                  ),
                  value: cfg.hasVoltageRelay,
                  onChanged: (v) =>
                      _updatePanelConfig((c) => c.hasVoltageRelay = v),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Мастер-выключатель + неотключаемая линия (24/7)',
                    style: TextStyle(fontSize: 12.5, color: textCol),
                  ),
                  subtitle: Text(
                    'Холодильник, роутер и защита от протечек ставятся ДО мастер-выключателя',
                    style: TextStyle(fontSize: 10.5, color: subCol),
                  ),
                  value: cfg.hasMasterSwitch,
                  onChanged: (v) =>
                      _updatePanelConfig((c) => c.hasMasterSwitch = v),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text('Ширина DIN-рейки:', style: TextStyle(fontSize: 11.5, color: subCol)),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('12 мод.'),
                      selected: cfg.modulesPerRow == 12,
                      onSelected: (_) =>
                          _updatePanelConfig((c) => c.modulesPerRow = 12),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('18 мод.'),
                      selected: cfg.modulesPerRow == 18,
                      onSelected: (_) =>
                          _updatePanelConfig((c) => c.modulesPerRow = 18),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),
          Text(
            'Схема компоновки щита (${report.enclosureModules} модулей · занято ${report.usedModules} · резерв ${report.reserveModules}):',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: textCol,
            ),
          ),
          const SizedBox(height: 8),

          // Visual DIN enclosure
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderCol, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final rail in report.dinRails) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4, top: 4),
                    child: Text(
                      'DIN-рейка ${rail.railIndex} (${rail.capacityModules} мод.)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: subCol,
                      ),
                    ),
                  ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1E293B)
                            : const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          for (final tile in rail.tiles)
                            _buildDinModuleTile(tile, isDark, textCol),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDinModuleTile(
    DinModuleTile tile,
    bool isDark,
    Color textCol,
  ) {
    final double width = tile.modules * 38.0 - 3.0;
    final accent = Color(tile.colorArgb);
    if (tile.isReserve) {
      return Container(
        width: width,
        height: 64,
        margin: const EdgeInsets.symmetric(horizontal: 1.5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: isDark ? Colors.white24 : Colors.black26,
            style: BorderStyle.solid,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          'Рез.',
          style: TextStyle(
            fontSize: 8.5,
            color: isDark ? Colors.white30 : Colors.black38,
          ),
        ),
      );
    }

    return Container(
      width: width,
      height: 64,
      margin: const EdgeInsets.symmetric(horizontal: 1.5),
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF334155) : Colors.white,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: accent, width: 1.4),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            tile.code,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.bold,
              color: accent,
            ),
          ),
          Container(
            width: double.infinity,
            height: 8,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Column(
            children: [
              Text(
                tile.shortLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w600,
                  color: textCol,
                ),
              ),
              Text(
                tile.subLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 8,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBomTab(
    BuildContext context,
    ElectricalLoadReport report,
    bool isDark,
    Color cardBg,
    Color borderCol,
    Color textCol,
    Color subCol,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Спецификация щита:',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: textCol,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderCol),
            ),
            child: Column(
              children: [
                for (final item in report.bom)
                  buildAdaptiveKvRow(
                    label: '${item.title} (${item.spec}):',
                    value: '${item.quantity} ${item.unit}',
                    labelColor: subCol,
                    valueColor: textCol,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Кабель ВВГнг-LS (с запасом 15% от щитка) и монтаж:',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: textCol,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderCol),
            ),
            child: Column(
              children: [
                if (report.cable3x15M > 0)
                  buildAdaptiveKvRow(
                    label: 'ВВГнг-LS 3×1.5 (свет):',
                    value: '${report.cable3x15M.toStringAsFixed(1)} м',
                    labelColor: subCol,
                    valueColor: textCol,
                  ),
                if (report.cable3x25M > 0)
                  buildAdaptiveKvRow(
                    label: 'ВВГнг-LS 3×2.5 (розетки):',
                    value: '${report.cable3x25M.toStringAsFixed(1)} м',
                    labelColor: subCol,
                    valueColor: textCol,
                  ),
                if (report.cable3x4M > 0)
                  buildAdaptiveKvRow(
                    label: 'ВВГнг-LS 3×4.0 (силовая):',
                    value: '${report.cable3x4M.toStringAsFixed(1)} м',
                    labelColor: subCol,
                    valueColor: textCol,
                  ),
                if (report.cable3x6M > 0)
                  buildAdaptiveKvRow(
                    label: 'ВВГнг-LS 3×6.0 (плита):',
                    value: '${report.cable3x6M.toStringAsFixed(1)} м',
                    labelColor: subCol,
                    valueColor: textCol,
                  ),
                if (report.cable3x10M > 0)
                  buildAdaptiveKvRow(
                    label: 'ВВГнг-LS 3×10.0:',
                    value: '${report.cable3x10M.toStringAsFixed(1)} м',
                    labelColor: subCol,
                    valueColor: textCol,
                  ),
                buildAdaptiveKvRow(
                  label: 'Штробление стен:',
                  value: '${report.chasingM.toStringAsFixed(1)} м',
                  labelColor: subCol,
                  valueColor: textCol,
                ),
                buildAdaptiveKvRow(
                  label: 'Подразетники / точки:',
                  value: '${report.backboxes.totalBackboxes} шт.',
                  labelColor: subCol,
                  valueColor: textCol,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _specPill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      );
}
