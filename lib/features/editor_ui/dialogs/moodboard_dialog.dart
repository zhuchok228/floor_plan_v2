import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../domain/commands/document_commands.dart';
import '../../../domain/presets/style_moodboards.dart';
import '../utils/cad_ui_helpers.dart';

Future<void> showMoodboardDialog(
  BuildContext context,
  AppController controller, {
  String? targetZoneId,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _MoodboardDialog(
      controller: controller,
      targetZoneId: targetZoneId,
    ),
  );
}

class _MoodboardDialog extends StatelessWidget {
  final AppController controller;
  final String? targetZoneId;

  const _MoodboardDialog({
    required this.controller,
    this.targetZoneId,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = controller.uiStore.isDarkTheme;
    final doc = controller.docStore.document;
    final activeId = doc.activeMoodboardId;
    final zones = doc.zones;

    return AlertDialog(
      insetPadding: adaptiveDialogInsetPadding(context),
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      title: Row(
        children: [
          const Icon(Icons.palette_outlined, color: Color(0xFF0D99FF)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Палитра стилей (Moodboards)',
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
        width: adaptiveDialogWidth(context, 580),
        height: math.min(420.0, MediaQuery.sizeOf(context).height * 0.65),
        child: GridView.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.55,
          ),
          itemCount: kStyleMoodboards.length,
          itemBuilder: (ctx, i) {
            final mb = kStyleMoodboards[i];
            final isActive = mb.id == activeId;
            return InkWell(
              key: ValueKey('moodboard_card_${mb.id}'),
              onTap: () {
                controller.docStore.execute(
                  ApplyMoodboardCommand(mb, targetZoneId: targetZoneId),
                );
                controller.preloadAssetsForDocument(controller.docStore.document);
                Navigator.of(ctx).pop();
                showFloatingSnackBar(
                  context,
                  'Применён стиль «${mb.nameRu}» (${zones.isEmpty ? "стены и мебель" : "${zones.length} зон"})',
                );
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF0F172A)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isActive
                        ? Color(mb.accentColorArgb)
                        : (isDark ? Colors.white12 : const Color(0xFFCBD5E1)),
                    width: isActive ? 2.0 : 1.0,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _swatch(Color(mb.accentColorArgb)),
                        const SizedBox(width: 4),
                        _swatch(Color(mb.secondaryColorArgb)),
                        const SizedBox(width: 4),
                        _swatch(Color(mb.zoneColorArgb)),
                        const Spacer(),
                        if (isActive)
                          Icon(
                            Icons.check_circle,
                            size: 16,
                            color: Color(mb.accentColorArgb),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      mb.nameRu,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Expanded(
                      child: Text(
                        mb.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark
                              ? Colors.white60
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                    Text(
                      'Пол: ${mb.floorTextureId.split('/').last.replaceAll('.jpg', '')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9.5,
                        color: Color(0xFF38BDF8),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Закрыть'),
        ),
      ],
    );
  }

  Widget _swatch(Color c) => Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: Colors.white24),
        ),
      );
}
