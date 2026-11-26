import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../domain/models/editor_enums.dart';

class FilterFlyout extends StatelessWidget {
  final AppController controller;

  const FilterFlyout({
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
        final layers = doc.layerSettings;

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
                      Icons.layers_outlined,
                      color: Color(0xFF0D99FF),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Слои и видимость',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: Icon(
                    Icons.close,
                    size: 18,
                    color: isDark ? Colors.white70 : const Color(0xFF64748B),
                  ),
                  onPressed: () => controller.uiStore.toggleFilterFlyout(),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Divider(
              color: isDark ? Colors.white12 : Colors.black12,
              height: 1,
            ),
            const SizedBox(height: 8),
            Text(
              'Этап ремонта:',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white70 : const Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final item in const [
                  (phase: RenovationPhaseFilter.all, label: 'Все'),
                  (phase: RenovationPhaseFilter.beforeExisting, label: 'До'),
                  (phase: RenovationPhaseFilter.demolition, label: 'Демонтаж'),
                  (phase: RenovationPhaseFilter.montage, label: 'Монтаж'),
                  (phase: RenovationPhaseFilter.afterFinal, label: 'После'),
                ])
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(item.label, style: const TextStyle(fontSize: 10.5)),
                    selected: controller.uiStore.renovationPhaseFilter == item.phase,
                    onSelected: (_) =>
                        controller.setRenovationPhaseFilter(item.phase),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _buildLayerToggleItem(
              isDark: isDark,
              icon: Icons.chair_outlined,
              color: const Color(0xFF38BDF8),
              label: 'Мебель и декор',
              count: doc.objects.length,
              value: layers.showFurnitureLayer,
              onChanged: (v) {
                layers.showFurnitureLayer = v;
                controller.docStore.mutateAndBump();
              },
            ),
            _buildLayerToggleItem(
              isDark: isDark,
              icon: Icons.electrical_services_rounded,
              color: const Color(0xFFF59E0B),
              label: 'Электрика и розетки',
              count: doc.electricalItems.length,
              value: layers.showElectricalLayer,
              onChanged: (v) {
                layers.showElectricalLayer = v;
                controller.docStore.mutateAndBump();
              },
            ),
            if (layers.showElectricalLayer)
              Padding(
                padding: const EdgeInsets.only(left: 28, bottom: 4),
                child: Column(
                  children: [
                    CheckboxListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Подписи групп электрики',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: layers.showElectricalLabels,
                      onChanged: (v) {
                        layers.showElectricalLabels = v ?? true;
                        controller.docStore.mutateAndBump();
                      },
                    ),
                    CheckboxListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Размеры розеток/выключателей от стен',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: layers.showSocketDimensions,
                      onChanged: (v) {
                        layers.showSocketDimensions = v ?? true;
                        controller.docStore.mutateAndBump();
                      },
                    ),
                    CheckboxListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Размеры светильников до стен',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: layers.showLightDimensions,
                      onChanged: (v) {
                        layers.showLightDimensions = v ?? true;
                        controller.docStore.mutateAndBump();
                      },
                    ),
                  ],
                ),
              ),
            _buildLayerToggleItem(
              isDark: isDark,
              icon: Icons.straighten_rounded,
              color: const Color(0xFF10B981),
              label: 'Размеры стен и выноски',
              count: doc.walls.length,
              value: layers.showDimensionsLayer,
              onChanged: (v) {
                layers.showDimensionsLayer = v;
                controller.docStore.mutateAndBump();
              },
            ),
            _buildLayerToggleItem(
              isDark: isDark,
              icon: Icons.crop_free_rounded,
              color: const Color(0xFF818CF8),
              label: 'Зоны и площади комнат',
              count: doc.zones.length,
              value: layers.showZonesLayer,
              onChanged: (v) {
                layers.showZonesLayer = v;
                controller.docStore.mutateAndBump();
              },
            ),
            _buildLayerToggleItem(
              isDark: isDark,
              icon: Icons.grid_4x4_rounded,
              color: const Color(0xFF94A3B8),
              label: 'Координатная сетка CAD',
              value: controller.uiStore.showGrid,
              onChanged: (v) {
                controller.uiStore.setShowGrid(v);
                doc.snapSettings.snapToGrid = v;
                controller.docStore.mutateAndBump();
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () {
                      layers.showFurnitureLayer = true;
                      layers.showElectricalLayer = true;
                      layers.showDimensionsLayer = true;
                      layers.showZonesLayer = true;
                      controller.uiStore.setShowGrid(true);
                      doc.snapSettings.snapToGrid = true;
                      controller.docStore.mutateAndBump();
                    },
                    child: const Text('Все слои', style: TextStyle(fontSize: 11)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () {
                      layers.showFurnitureLayer = false;
                      layers.showElectricalLayer = false;
                      controller.docStore.mutateAndBump();
                    },
                    child: const Text(
                      'Только стены',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildLayerToggleItem({
    required bool isDark,
    required IconData icon,
    required Color color,
    required String label,
    int? count,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: InkWell(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: value
                    ? color
                    : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  count != null ? '$label ($count)' : label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: value ? FontWeight.bold : FontWeight.w500,
                    color: value
                        ? (isDark ? Colors.white : const Color(0xFF0F172A))
                        : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                  ),
                ),
              ),
              Switch(
                value: value,
                onChanged: onChanged,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
