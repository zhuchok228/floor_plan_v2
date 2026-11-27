import 'package:flutter/material.dart';

import '../../app/app_controller.dart';

class MetricsPanel extends StatefulWidget {
  final AppController controller;

  const MetricsPanel({
    super.key,
    required this.controller,
  });

  @override
  State<MetricsPanel> createState() => _MetricsPanelState();
}

class _MetricsPanelState extends State<MetricsPanel> {
  bool? _expanded;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller.docStore,
        controller.assetCatalog,
        controller.uiStore,
      ]),
      builder: (context, _) {
        final isDark = controller.uiStore.isDarkTheme;
        final is3DMode = controller.uiStore.is3DMode;
        final doc = controller.docStore.document;
        final totalZonesAreaSqM =
            doc.zones.fold(0.0, (sum, z) => sum + z.areaSqM);
        final totalPerimeter =
            doc.walls.fold(0.0, (sum, w) => sum + w.lengthInMeters);
        final labels = <String, String>{
          for (final t in controller.assetCatalog.textures)
            t.id: '${t.category}: ${t.name}',
        };
        final totalWallsAreaSqM = controller.docStore
            .computeEstimate(textureLabels: labels)
            .netWallFinishAreaSqM;

        final isMobile = MediaQuery.of(context).size.width < 720;
        final isCollapsed = !(_expanded ?? !isMobile);

        // On mobile or when collapsed, render compact floating pill
        if (isCollapsed) {
          return Align(
            alignment: Alignment.topLeft,
            child: SafeArea(
              child: GestureDetector(
                onTap: () => setState(() => _expanded = true),
                child: Container(
                  margin: const EdgeInsets.only(left: 10, top: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: (isDark ? const Color(0xFF242428) : Colors.white)
                        .withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark ? const Color(0xFF38383E) : const Color(0xFFCBD5E1),
                    ),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 2)),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.analytics_outlined, color: Color(0xFF0D99FF), size: 16),
                      const SizedBox(width: 6),
                      Text(
                        '${totalZonesAreaSqM.toStringAsFixed(1)} м²',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF34D399)),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.keyboard_arrow_down, size: 16, color: isDark ? Colors.white70 : Colors.black54),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return Align(
          alignment: Alignment.topLeft,
          child: SafeArea(
            child: Container(
              width: 220,
              margin: const EdgeInsets.only(left: 10, top: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF242428).withValues(alpha: 0.96)
                    : Colors.white.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF38383E)
                      : const Color(0xFFE2E8F0),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 16,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.analytics_outlined,
                        color: Color(0xFF0D99FF),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Параметры плана',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color:
                                isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() => _expanded = false),
                        child: const Icon(Icons.close, size: 18, color: Colors.grey),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _buildExplicationItem(
                    isDark: isDark,
                    icon: Icons.crop_free_rounded,
                    label: 'Площадь пола (${doc.zones.length} зон):',
                    value: '${totalZonesAreaSqM.toStringAsFixed(2)} м²',
                    color: const Color(0xFF34D399),
                  ),
                  const SizedBox(height: 7),
                  _buildExplicationItem(
                    isDark: isDark,
                    icon: Icons.straighten_rounded,
                    label: 'Периметр стен:',
                    value: '${totalPerimeter.toStringAsFixed(2)} м',
                    color: const Color(0xFF38BDF8),
                  ),
                  const SizedBox(height: 7),
                  _buildExplicationItem(
                    isDark: isDark,
                    icon: Icons.view_quilt_outlined,
                    label:
                        'Площадь стен (H=${doc.wallHeightMeters.toStringAsFixed(1)}м):',
                    value: '${totalWallsAreaSqM.toStringAsFixed(1)} м²',
                    color: const Color(0xFFF59E0B),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: is3DMode
                          ? null
                          : () => controller.uiStore.toggleEstimateFlyout(),
                      icon: const Icon(Icons.calculate_outlined, size: 16),
                      label: const Text(
                        'Смета и расчёт',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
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

  Widget _buildExplicationItem({
    required bool isDark,
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
