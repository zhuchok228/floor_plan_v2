import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../app/selection_store.dart';
import '../../../core/geometry/validation_service.dart';

class ValidationPanel extends StatelessWidget {
  final AppController controller;

  const ValidationPanel({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller.docStore, controller.uiStore]),
      builder: (context, _) {
        final ui = controller.uiStore;
        final isDark = ui.isDarkTheme;
        final issues = controller.docStore.computeValidationIssues(
          phaseFilter: ui.renovationPhaseFilter,
        );
        final textCol = isDark ? Colors.white : const Color(0xFF0F172A);
        final subCol = isDark ? Colors.white70 : const Color(0xFF64748B);

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  issues.isEmpty
                      ? Icons.verified_user_outlined
                      : Icons.warning_amber_rounded,
                  color: issues.isEmpty
                      ? const Color(0xFF10B981)
                      : const Color(0xFFF59E0B),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Эргономика и ПУЭ (${issues.length})',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: textCol,
                    ),
                  ),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: Icon(Icons.close, size: 18, color: subCol),
                  onPressed: () => ui.toggleValidationFlyout(),
                ),
              ],
            ),
            const Divider(),
            if (issues.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle, color: Color(0xFF10B981), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Коллизий, узких проходов (<700 мм) и нарушений ПУЭ не найдено.',
                        style: TextStyle(fontSize: 12, color: subCol),
                      ),
                    ),
                  ],
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: issues.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final issue = issues[i];
                    final isErr = issue.severity == ValidationSeverity.error;
                    final badgeCol = isErr
                        ? const Color(0xFFEF4444)
                        : const Color(0xFFF59E0B);
                    return InkWell(
                      onTap: () => _focusIssue(issue),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: badgeCol.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: badgeCol.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  isErr ? Icons.error_outline : Icons.warning_amber_rounded,
                                  size: 16,
                                  color: badgeCol,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    issue.title,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: textCol,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              issue.description,
                              style: TextStyle(fontSize: 11, color: subCol),
                            ),
                            if (issue.fixActionCode != null &&
                                issue.fixLabel != null) ...[
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerRight,
                                child: FilledButton.tonal(
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () =>
                                      controller.applyValidationFix(issue),
                                  child: Text(
                                    issue.fixLabel!,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  void _focusIssue(ValidationIssue issue) {
    final vp = controller.viewportStore;
    final viewW = vp.viewportSize.width > 100 ? vp.viewportSize.width : 1280.0;
    final viewH = vp.viewportSize.height > 100 ? vp.viewportSize.height : 720.0;
    final target = Offset(issue.worldPosition.x, issue.worldPosition.y);
    vp.set2DTransform(
      scale: vp.canvasScale,
      offset: Offset(viewW / 2.0, viewH / 2.0) - target * vp.canvasScale,
    );

    if (issue.entityIds.isNotEmpty) {
      final firstId = issue.entityIds.first;
      final doc = controller.docStore.document;
      if (doc.openings.any((o) => o.id == firstId)) {
        controller.selectionStore.selectSingle(
          SelectionEntityType.opening,
          firstId,
        );
      } else if (doc.electricalItems.any((e) => e.id == firstId)) {
        controller.selectionStore.selectSingle(
          SelectionEntityType.electrical,
          firstId,
        );
      } else if (doc.objects.any((o) => o.id == firstId)) {
        controller.selectionStore.selectSingle(
          SelectionEntityType.interiorObject,
          firstId,
        );
      } else if (doc.engineeringItems.any((e) => e.id == firstId)) {
        controller.selectionStore.selectSingle(
          SelectionEntityType.engineering,
          firstId,
        );
      }
    }
  }
}
