import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../domain/models/editor_enums.dart';
import '../../platform/platform_adapter.dart';
import '../../services/export/csv_exporter.dart';
import '../editor_ui/utils/cad_ui_helpers.dart';
import 'estimate_calculator.dart';

class EstimateFlyoutPanel extends StatelessWidget {
  final AppController controller;
  final VoidCallback onClose;
  final VoidCallback? onOpenFullModal;
  final VoidCallback? onExportPdf;

  const EstimateFlyoutPanel({
    super.key,
    required this.controller,
    required this.onClose,
    this.onOpenFullModal,
    this.onExportPdf,
  });

  Future<void> _exportCsv(
    BuildContext context,
    EstimateReport report,
    BudgetTier tier,
  ) async {
    final bytes = CsvExporter.exportBomBytes(
      controller.docStore.document,
      report,
      tier: tier,
    );
    final status = await PlatformAdapter.downloadBytes(
      bytes,
      'smeta_floor_plan.csv',
      'text/csv',
    );
    if (status != null && context.mounted) {
      showFloatingSnackBar(context, status);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = controller.uiStore.isDarkTheme;
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller.docStore,
        controller.assetCatalog,
        controller.uiStore,
      ]),
      builder: (context, _) {
        final labels = <String, String>{
          for (final t in controller.assetCatalog.textures)
            t.id: '${t.category}: ${t.name}',
        };
        final report = controller.docStore.computeEstimate(textureLabels: labels);
        final activeTier = controller.uiStore.selectedBudgetTier;
        final activeBudget = report.budgetScenarios[activeTier];

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.calculate_outlined,
                  color: Color(0xFF0D99FF),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Спецификация и смета',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.close,
                    size: 18,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: onClose,
                ),
              ],
            ),
            Divider(
              color: isDark ? Colors.white24 : const Color(0xFFE2E8F0),
              height: 12,
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  _buildEstimateRow(
                    isDark,
                    Icons.layers_outlined,
                    'Чистовой пол (нетто):',
                    '${report.netFloorAreaSqM.toStringAsFixed(2)} м²',
                  ),
                  ...report.floorByMaterialSqM.entries.map(
                    (e) => Padding(
                      padding: const EdgeInsets.only(left: 14, top: 2, bottom: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '• ${e.key}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white70 : Colors.black87,
                              ),
                            ),
                          ),
                          Text(
                            '${e.value.toStringAsFixed(2)} м²',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF34D399),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildEstimateRow(
                    isDark,
                    Icons.straighten_rounded,
                    'Плинтус напольный (net):',
                    '${report.ceilingSkirting.skirtingNetLengthM.toStringAsFixed(2)} пог. м',
                  ),
                  const SizedBox(height: 6),
                  _buildEstimateRow(
                    isDark,
                    Icons.view_quilt_outlined,
                    'Отделка стен (нетто):',
                    '${report.netWallFinishAreaSqM.toStringAsFixed(2)} м²',
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 14, top: 2, bottom: 4),
                    child: Text(
                      'Брутто: ${report.grossWallFinishAreaSqM.toStringAsFixed(2)} м² • Вычет проёмов: -${report.totalOpeningsDeductedSqM.toStringAsFixed(2)} м²\n'
                      'Стены: ${report.exteriorWallsCount} наруж. (×1), ${report.interiorWallsCount} внутр. (×2)',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ),
                  if (report.wallLayerEstimates.isNotEmpty) ...[
                    _buildEstimateRow(
                      isDark,
                      Icons.view_agenda_outlined,
                      'Материалы слоёв (пирог):',
                      '',
                    ),
                    ...report.wallLayerEstimates.map(
                      (layer) => Padding(
                        padding: const EdgeInsets.only(left: 14, top: 2, bottom: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '• ${layer.name}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: isDark ? Colors.white70 : Colors.black87,
                                ),
                              ),
                            ),
                            Text(
                              '${layer.totalAreaSqM.toStringAsFixed(1)} м² (${layer.totalVolumeCuM.toStringAsFixed(2)} м³)',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF38BDF8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  const SizedBox(height: 2),
                  _buildEstimateRow(
                    isDark,
                    Icons.door_front_door_outlined,
                    'Дверные блоки:',
                    '${report.doorsCount} шт.',
                  ),
                  const SizedBox(height: 6),
                  _buildEstimateRow(
                    isDark,
                    Icons.window_outlined,
                    'Оконные блоки:',
                    '${report.windowsCount} шт.',
                  ),
                  const SizedBox(height: 6),
                  _buildEstimateRow(
                    isDark,
                    Icons.chair_outlined,
                    'Мебель и элементы интерьера:',
                    '${report.objectsCount} шт.',
                  ),
                  if (report.socketsCount +
                          report.switchesCount +
                          report.lightsCount >
                      0) ...[
                    const SizedBox(height: 6),
                    _buildEstimateRow(
                      isDark,
                      Icons.electrical_services_rounded,
                      'Электрика (роз/выкл/свет):',
                      '${report.socketsCount}/${report.switchesCount}/${report.lightsCount}',
                    ),
                    if (report.electricalPro != null &&
                        report.electricalPro!.totalCableM > 0.01)
                      Padding(
                        padding: const EdgeInsets.only(left: 14, top: 2, bottom: 4),
                        child: Text(
                          'ВВГнг-LS 3×1.5: ${report.electricalPro!.cable3x15M.toStringAsFixed(1)} м • '
                          '3×2.5: ${report.electricalPro!.cable3x25M.toStringAsFixed(1)} м • '
                          '3×6: ${report.electricalPro!.cable3x6M.toStringAsFixed(1)} м\n'
                          'Штробы: ${report.electricalPro!.chasingMeters.toStringAsFixed(1)} м.п. • '
                          'Подрозетники: ${report.electricalPro!.backboxes.totalBackboxes} шт. • '
                          'Щит DIN: ${report.electricalPro!.dinPanel.enclosureModules} мод. (${report.electricalPro!.dinPanel.usedModules} зан.)',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                      ),
                  ],
                  if (report.demolition.hasDemolition) ...[
                    const SizedBox(height: 8),
                    _buildEstimateRow(
                      isDark,
                      Icons.construction_outlined,
                      'Демонтаж стен:',
                      '${report.demolition.volumeCuM.toStringAsFixed(2)} м³ (${report.demolition.debrisBags30Kg} меш. 30кг)',
                    ),
                  ],
                  if (report.bomLines.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _buildEstimateRow(
                      isDark,
                      Icons.inventory_2_outlined,
                      'Ведомость закупки (BOM):',
                      '${report.bomLines.length} поз.',
                    ),
                    ...report.bomLines.map(
                      (b) => Padding(
                        padding: const EdgeInsets.only(left: 14, top: 1, bottom: 1),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '• ${b.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark ? Colors.white70 : Colors.black87,
                                ),
                              ),
                            ),
                            Text(
                              '${b.quantity == b.quantity.roundToDouble() ? b.quantity.toInt() : b.quantity.toStringAsFixed(1)} ${b.unit}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF34D399),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 4,
                    children: [
                      for (final t in BudgetTier.values)
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            report.budgetScenarios[t]?.labelRu ?? t.name,
                            style: const TextStyle(fontSize: 10.5),
                          ),
                          selected: activeTier == t,
                          onSelected: (_) =>
                              controller.uiStore.setSelectedBudgetTier(t),
                        ),
                    ],
                  ),
                  if (activeBudget != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Материалы: ${activeBudget.materialsRub.toStringAsFixed(0)} ₽ • Работы: ${activeBudget.laborRub.toStringAsFixed(0)} ₽\nИтого (${activeBudget.labelRu}): ${activeBudget.grandTotalRub.toStringAsFixed(0)} ₽',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onOpenFullModal ??
                              () => showEstimateSpecificationModal(
                                    context,
                                    report: report,
                                    isDarkTheme: isDark,
                                    onExportPdf: onExportPdf,
                                    onExportCsv: () =>
                                        _exportCsv(context, report, activeTier),
                                  ),
                          icon: const Icon(Icons.table_chart_outlined, size: 15),
                          label: const Text(
                            'Ведомость',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      OutlinedButton.icon(
                        key: const ValueKey('estimate_export_csv_btn'),
                        onPressed: () => _exportCsv(context, report, activeTier),
                        icon: const Icon(Icons.table_view_outlined, size: 15),
                        label: const Text('CSV', style: TextStyle(fontSize: 11)),
                      ),
                      if (onExportPdf != null) ...[
                        const SizedBox(width: 4),
                        FilledButton.icon(
                          onPressed: onExportPdf,
                          icon: const Icon(Icons.picture_as_pdf_outlined, size: 15),
                          label: const Text('PDF', style: TextStyle(fontSize: 11)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildEstimateRow(
    bool isDark,
    IconData icon,
    String label,
    String value,
  ) {
    return Row(
      children: [
        Icon(icon, size: 16, color: const Color(0xFF0D99FF)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
        ),
        if (value.isNotEmpty) ...[
          const SizedBox(width: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Color(0xFF38BDF8),
            ),
          ),
        ],
      ],
    );
  }
}

Future<void> showEstimateSpecificationModal(
  BuildContext context, {
  required EstimateReport report,
  required bool isDarkTheme,
  VoidCallback? onExportPdf,
  VoidCallback? onExportCsv,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      insetPadding: adaptiveDialogInsetPadding(context),
      backgroundColor: isDarkTheme ? const Color(0xFF1E293B) : Colors.white,
      title: const Row(
        children: [
          Icon(Icons.assignment_outlined, color: Color(0xFF0D99FF)),
          SizedBox(width: 8),
          Expanded(child: Text('Сводная спецификация и ведомость объёмов')),
        ],
      ),
      content: SizedBox(
        width: adaptiveDialogWidth(context, 560),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Основные показатели',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                  color: isDarkTheme ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              _modalLine(
                'Чистовая площадь полов (нетто):',
                '${report.netFloorAreaSqM.toStringAsFixed(2)} м² (брутто ${report.grossFloorAreaSqM.toStringAsFixed(2)} м²)',
              ),
              _modalLine(
                'Плинтус напольный (нетто):',
                '${report.ceilingSkirting.skirtingNetLengthM.toStringAsFixed(2)} пог. м',
              ),
              _modalLine(
                'Отделка стен (нетто / брутто):',
                '${report.netWallFinishAreaSqM.toStringAsFixed(2)} / ${report.grossWallFinishAreaSqM.toStringAsFixed(2)} м²',
              ),
              _modalLine(
                'Вычет проёмов (двери/окна):',
                '-${report.totalOpeningsDeductedSqM.toStringAsFixed(2)} м²',
              ),
              _modalLine(
                'Стены (наруж. ×1 / внутр. ×2):',
                '${report.exteriorWallsCount} / ${report.interiorWallsCount}',
              ),
              _modalLine(
                'Проёмы (двери / окна):',
                '${report.doorsCount} / ${report.windowsCount} шт.',
              ),
              _modalLine(
                'Мебель / Электрика (Р/В/С):',
                '${report.objectsCount} шт. / ${report.socketsCount}-${report.switchesCount}-${report.lightsCount}',
              ),
              if (report.floorByMaterialSqM.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Напольные покрытия по зонам',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: isDarkTheme ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                ...report.floorByMaterialSqM.entries.map(
                  (e) => _modalLine(e.key, '${e.value.toStringAsFixed(2)} м²'),
                ),
              ],
              if (report.wallLayerEstimates.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Слои отделки стен («пирог»)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: isDarkTheme ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                ...report.wallLayerEstimates.map(
                  (l) => _modalLine(
                    l.name,
                    '${l.totalAreaSqM.toStringAsFixed(2)} м² (${l.totalVolumeCuM.toStringAsFixed(3)} м³)',
                  ),
                ),
              ],
              if (report.electricalPro != null &&
                  report.electricalPro!.totalCableM > 0.01) ...[
                const SizedBox(height: 12),
                Text(
                  'Электрика PRO (кабель, штробы, щит DIN)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: isDarkTheme ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                _modalLine(
                  'ВВГнг-LS 3×1.5 / 3×2.5 / 3×6 (+15%):',
                  '${report.electricalPro!.cable3x15M.toStringAsFixed(1)} / ${report.electricalPro!.cable3x25M.toStringAsFixed(1)} / ${report.electricalPro!.cable3x6M.toStringAsFixed(1)} м',
                ),
                _modalLine(
                  'Штробление / Подрозетники:',
                  '${report.electricalPro!.chasingMeters.toStringAsFixed(1)} м.п. / ${report.electricalPro!.backboxes.totalBackboxes} шт.',
                ),
                _modalLine(
                  'Щит DIN (${report.electricalPro!.dinPanel.enclosureModules} мод.):',
                  'Занято ${report.electricalPro!.dinPanel.usedModules}, резерв ${report.electricalPro!.dinPanel.reserveModules} мод.',
                ),
              ],
              if (report.bomLines.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Ведомость материалов и работ (BOM)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: isDarkTheme ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                ...report.bomLines.map(
                  (b) => _modalLine(
                    '${b.category}: ${b.name}',
                    '${b.quantity == b.quantity.roundToDouble() ? b.quantity.toInt() : b.quantity.toStringAsFixed(1)} ${b.unit}',
                  ),
                ),
              ],
              if (report.budgetScenarios.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Сценарии бюджета (Материалы + Работы)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: isDarkTheme ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                for (final b in report.budgetScenarios.values)
                  _modalLine(
                    b.labelRu,
                    '${b.grandTotalRub.toStringAsFixed(0)} ₽ (мат: ${b.materialsRub.toStringAsFixed(0)}, раб: ${b.laborRub.toStringAsFixed(0)})',
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Закрыть'),
        ),
        if (onExportCsv != null)
          OutlinedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              onExportCsv();
            },
            icon: const Icon(Icons.table_view_outlined, size: 17),
            label: const Text('Экспорт CSV'),
          ),
        if (onExportPdf != null)
          FilledButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              onExportPdf();
            },
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
            label: const Text('Экспорт PDF (ГОСТ)'),
          ),
      ],
    ),
  );
}

Widget _modalLine(String label, String value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 12))),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0D99FF),
            ),
          ),
        ),
      ],
    ),
  );
}
