import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../core/units/unit_formatter.dart';
import '../../../domain/commands/document_commands.dart';
import '../utils/cad_ui_helpers.dart';

class SettingsFlyout extends StatelessWidget {
  final AppController controller;

  const SettingsFlyout({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller.docStore, controller.uiStore]),
      builder: (_, _) {
        final isDark = controller.uiStore.isDarkTheme;
        final doc = controller.docStore.document;
        final snapConfig = doc.snapSettings;
        final layers = doc.layerSettings;

        final Color textColor =
            isDark ? Colors.white : const Color(0xFF0F172A);
        final Color subTextColor =
            isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
        final Color sectionTitleColor =
            isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
        final Color labelColor =
            isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
        final Color cardBg =
            isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
        final Color cardBorder =
            isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);

        Widget buildSegmentedBtn<T>({
          required T value,
          required T groupValue,
          required String label,
          required ValueChanged<T> onSelected,
        }) {
          final isSel = (value == groupValue);
          return Expanded(
            child: InkWell(
              onTap: () => onSelected(value),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSel ? const Color(0xFF0D99FF) : cardBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSel ? const Color(0xFF0D99FF) : cardBorder,
                    width: isSel ? 1.4 : 1.0,
                  ),
                ),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                    color: isSel ? Colors.white : labelColor,
                  ),
                ),
              ),
            ),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.settings_outlined,
                      color: Color(0xFF0D99FF),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Настройки САПР',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                        color: textColor,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: Icon(Icons.close, size: 18, color: subTextColor),
                  onPressed: () => controller.uiStore.toggleSettingsFlyout(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Divider(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              height: 1,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cardBorder),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                        size: 18,
                        color: isDark ? Colors.amberAccent : const Color(0xFF4F46E5),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Тема оформления',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: labelColor),
                      ),
                    ],
                  ),
                  InkWell(
                    onTap: () => controller.uiStore.toggleDarkTheme(),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D99FF).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF0D99FF).withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        isDark ? 'Тёмная' : 'Светлая',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0D99FF)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.straighten,
                        size: 16,
                        color: Color(0xFF0D99FF),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Единицы измерения размеров:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                          color: labelColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      buildSegmentedBtn<UnitFormat>(
                        value: UnitFormat.millimeters,
                        groupValue: doc.unitFormat,
                        label: 'Миллиметры (мм)',
                        onSelected: (u) {
                          doc.unitFormat = u;
                          controller.docStore.mutateAndBump();
                        },
                      ),
                      const SizedBox(width: 8),
                      buildSegmentedBtn<UnitFormat>(
                        value: UnitFormat.meters,
                        groupValue: doc.unitFormat,
                        label: 'Метры (м)',
                        onSelected: (u) {
                          doc.unitFormat = u;
                          controller.docStore.mutateAndBump();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    doc.unitFormat == UnitFormat.millimeters
                        ? '✓ Все размеры на чертеже отображаются в миллиметрах (напр. 1500 мм, 700 мм)'
                        : '✓ Все размеры на чертеже отображаются в метрах (напр. 1.50 м, 0.70 м)',
                    style: TextStyle(
                      fontSize: 11,
                      color: subTextColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Шаг сетки чертежа:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: labelColor,
                  ),
                ),
                Text(
                  UnitFormatter.formatCm(snapConfig.gridStepCm, doc.unitFormat),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF38BDF8),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (int i = 0; i < kGridStepsCm.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  buildSegmentedBtn<double>(
                    value: kGridStepsCm[i],
                    groupValue: snapConfig.gridStepCm,
                    label: UnitFormatter.formatCm(
                      kGridStepsCm[i],
                      doc.unitFormat,
                    ),
                    onSelected: (stepCm) {
                      snapConfig.gridStepCm = stepCm;
                      controller.docStore.mutateAndBump();
                    },
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Высота потолка:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: labelColor,
                  ),
                ),
                Text(
                  UnitFormatter.formatLength(
                    doc.wallHeightMeters,
                    doc.unitFormat,
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF38BDF8),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (int i = 0; i < [2.50, 2.70, 3.00, 3.20].length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  buildSegmentedBtn<double>(
                    value: [2.50, 2.70, 3.00, 3.20][i],
                    groupValue: doc.wallHeightMeters,
                    label: UnitFormatter.formatLength(
                      [2.50, 2.70, 3.00, 3.20][i],
                      doc.unitFormat,
                    ),
                    onSelected: (h) {
                      controller.docStore.execute(UpdateWallHeightCommand(h));
                    },
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Привязки CAD (Snapping):',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: sectionTitleColor,
              ),
            ),
            const SizedBox(height: 4),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              activeColor: const Color(0xFF0D99FF),
              checkColor: Colors.white,
              title: Text(
                'Привязка к краям (граням) стен (рулетка)',
                style: TextStyle(
                  fontSize: 12,
                  color: labelColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
              value: snapConfig.snapToWallFaces,
              onChanged: (v) {
                snapConfig.snapToWallFaces = v ?? true;
                controller.docStore.mutateAndBump();
              },
            ),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              activeColor: const Color(0xFF0D99FF),
              checkColor: Colors.white,
              title: Text(
                'Привязка к вершинам и серединам стен',
                style: TextStyle(
                  fontSize: 12,
                  color: labelColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
              value: snapConfig.snapToEndpoints && snapConfig.snapToMidpoints,
              onChanged: (v) {
                final val = v ?? true;
                snapConfig.snapToEndpoints = val;
                snapConfig.snapToMidpoints = val;
                controller.docStore.mutateAndBump();
              },
            ),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              activeColor: const Color(0xFF0D99FF),
              checkColor: Colors.white,
              title: Text(
                'Ортогональный режим (строго 90°)',
                style: TextStyle(
                  fontSize: 12,
                  color: labelColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
              value: snapConfig.snapOrtho90,
              onChanged: (v) {
                snapConfig.snapOrtho90 = v ?? true;
                controller.docStore.mutateAndBump();
              },
            ),
            const SizedBox(height: 12),
            Text(
              'Электрика и размеры (2D):',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: sectionTitleColor,
              ),
            ),
            const SizedBox(height: 4),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              activeColor: const Color(0xFF0D99FF),
              checkColor: Colors.white,
              title: Text(
                'Показать подписи групп электрики',
                style: TextStyle(
                  fontSize: 12,
                  color: labelColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
              value: layers.showElectricalLabels,
              onChanged: (v) {
                layers.showElectricalLabels = v ?? true;
                controller.docStore.mutateAndBump();
              },
            ),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              activeColor: const Color(0xFF0D99FF),
              checkColor: Colors.white,
              title: Text(
                'Размеры розеток и выключателей от стен',
                style: TextStyle(
                  fontSize: 12,
                  color: labelColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
              value: layers.showSocketDimensions,
              onChanged: (v) {
                layers.showSocketDimensions = v ?? true;
                controller.docStore.mutateAndBump();
              },
            ),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              activeColor: const Color(0xFF0D99FF),
              checkColor: Colors.white,
              title: Text(
                'Размеры светильников до ближайших стен',
                style: TextStyle(
                  fontSize: 12,
                  color: labelColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
              value: layers.showLightDimensions,
              onChanged: (v) {
                layers.showLightDimensions = v ?? true;
                controller.docStore.mutateAndBump();
              },
            ),
          ],
        );
      },
    );
  }
}
