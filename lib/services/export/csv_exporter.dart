import 'dart:convert';
import 'dart:typed_data';

import '../../domain/models/editor_enums.dart';
import '../../domain/models/project_document.dart';
import '../../features/estimate/estimate_calculator.dart';

abstract final class CsvExporter {
  static String escapeCell(String raw) {
    var safe = raw;
    if (safe.isNotEmpty) {
      final first = safe[0];
      if (first == '=' ||
          first == '+' ||
          first == '-' ||
          first == '@' ||
          first == '\t' ||
          first == '\r') {
        safe = "'$safe";
      }
    }
    if (safe.contains(';') ||
        safe.contains('"') ||
        safe.contains('\n') ||
        safe.contains('\r')) {
      safe = '"${safe.replaceAll('"', '""')}"';
    }
    return safe;
  }

  static String _row(List<Object?> cells) =>
      cells.map((c) => escapeCell('${c ?? ''}')).join(';');

  static String buildCsvString(
    ProjectDocument doc,
    EstimateReport report, {
    BudgetTier tier = BudgetTier.optimal,
  }) {
    final lines = <String>[];
    lines.add(_row(['Раздел', 'Позиция', 'Количество', 'Ед. изм.', 'Примечание']));

    lines.add(_row([
      'Сводка',
      'Чистая площадь полов',
      report.netFloorAreaSqM.toStringAsFixed(2),
      'м²',
      'Помещений: ${doc.zones.length}',
    ]));
    lines.add(_row([
      'Сводка',
      'Чистая площадь отделки стен',
      report.netWallFinishAreaSqM.toStringAsFixed(2),
      'м²',
      'Внутр. стен: ${report.interiorWallsCount}, наруж.: ${report.exteriorWallsCount}',
    ]));
    lines.add(_row([
      'Сводка',
      'Чистый периметр плинтуса',
      report.ceilingSkirting.skirtingNetLengthM.toStringAsFixed(2),
      'м.п.',
      'С учётом колонн/шахт за вычетом дверей',
    ]));

    for (final e in report.floorByMaterialSqM.entries) {
      lines.add(_row([
        'Полы',
        e.key,
        e.value.toStringAsFixed(2),
        'м²',
        '',
      ]));
    }

    for (final l in report.wallLayerEstimates) {
      lines.add(_row([
        'Слои стен',
        l.name,
        l.totalAreaSqM.toStringAsFixed(2),
        'м²',
        'Объём: ${l.totalVolumeCuM.toStringAsFixed(3)} м³',
      ]));
    }

    for (final b in report.bomLines) {
      lines.add(_row([
        b.category,
        b.name,
        b.quantity == b.quantity.roundToDouble()
            ? b.quantity.toInt().toString()
            : b.quantity.toStringAsFixed(2),
        b.unit,
        b.note,
      ]));
    }

    lines.add(_row(['Проёмы', 'Двери', report.doorsCount, 'шт.', '']));
    lines.add(_row(['Проёмы', 'Окна', report.windowsCount, 'шт.', '']));
    lines.add(_row(['Электрика', 'Розетки', report.socketsCount, 'шт.', '']));
    lines.add(_row(['Электрика', 'Выключатели', report.switchesCount, 'шт.', '']));
    lines.add(_row(['Электрика', 'Светильники', report.lightsCount, 'шт.', '']));

    for (final bTier in BudgetTier.values) {
      final summary = report.budgetScenarios[bTier];
      if (summary == null) continue;
      final marker = bTier == tier ? ' (выбран)' : '';
      lines.add(_row([
        'Бюджет',
        '${summary.labelRu}$marker — Материалы',
        summary.materialsRub.toStringAsFixed(0),
        'RUB',
        '',
      ]));
      lines.add(_row([
        'Бюджет',
        '${summary.labelRu}$marker — Работы',
        summary.laborRub.toStringAsFixed(0),
        'RUB',
        '',
      ]));
      lines.add(_row([
        'Бюджет',
        '${summary.labelRu}$marker — Итого',
        summary.grandTotalRub.toStringAsFixed(0),
        'RUB',
        '',
      ]));
    }

    return lines.join('\r\n');
  }

  static Uint8List exportBomBytes(
    ProjectDocument doc,
    EstimateReport report, {
    BudgetTier tier = BudgetTier.optimal,
  }) {
    final csv = buildCsvString(doc, report, tier: tier);
    final body = utf8.encode(csv);
    return Uint8List.fromList(<int>[0xEF, 0xBB, 0xBF, ...body]);
  }
}
