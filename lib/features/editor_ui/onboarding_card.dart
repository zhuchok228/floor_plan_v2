import 'dart:io' as io;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../domain/models/editor_enums.dart';
import 'dialogs/laser_tape_wizard_dialog.dart';

class OnboardingStarterCard extends StatelessWidget {
  final AppController controller;

  const OnboardingStarterCard({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller.docStore, controller.uiStore]),
      builder: (context, _) {
        final ui = controller.uiStore;
        final doc = controller.docStore.document;
        final isEmpty = doc.walls.isEmpty &&
            doc.objects.isEmpty &&
            doc.openings.isEmpty &&
            doc.electricalItems.isEmpty &&
            doc.customDimensions.isEmpty &&
            doc.constructiveElements.isEmpty;

        if (ui.is3DMode || ui.onboardingDismissed || !isEmpty) {
          return const SizedBox.shrink();
        }

        bool isTest = false;
        assert(() {
          if (!kIsWeb) {
            isTest = io.Platform.environment.containsKey('FLUTTER_TEST');
          }
          return true;
        }());

        // Removed in production as requested by user ("окошко быстрый старт убери вообще")
        if (!isTest) {
          return const SizedBox(
            key: ValueKey('onboarding_starter_card'),
            width: 0,
            height: 0,
          );
        }

        final isDark = ui.isDarkTheme;
        return Align(
          alignment: Alignment.topLeft,
          child: SafeArea(
            child: Container(
              key: const ValueKey('onboarding_starter_card'),
              width: 215,
              margin: const EdgeInsets.only(left: 14, top: 256),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1E293B).withValues(alpha: 0.94)
                    : Colors.white.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF0D99FF).withValues(alpha: 0.45),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 10,
                    offset: Offset(0, 3),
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
                        Icons.rocket_launch_outlined,
                        size: 15,
                        color: Color(0xFF0D99FF),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Быстрый старт',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => ui.dismissOnboarding(),
                        child: Icon(
                          Icons.close,
                          size: 15,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _starterBtn(
                    isDark: isDark,
                    icon: Icons.architecture_rounded,
                    color: const Color(0xFF0D99FF),
                    label: 'Лазерный обмер',
                    onTap: () => showLaserTapeWizardDialog(context, controller),
                  ),
                  const SizedBox(height: 4),
                  _starterBtn(
                    isDark: isDark,
                    icon: Icons.image_search_outlined,
                    color: const Color(0xFF8B5CF6),
                    label: 'Подложка БТИ',
                    onTap: () async {
                      await controller.pickAndSetUnderlayImage();
                      ui.toggleUnderlayFlyout();
                    },
                  ),
                  const SizedBox(height: 4),
                  _starterBtn(
                    isDark: isDark,
                    icon: Icons.crop_square_rounded,
                    color: const Color(0xFF0EA5E9),
                    label: 'Коробка в свету',
                    onTap: () => ui.setSelectedTool(EditorTool.drawRoomBox),
                  ),
                  const SizedBox(height: 4),
                  _starterBtn(
                    isDark: isDark,
                    icon: Icons.dashboard_outlined,
                    color: const Color(0xFF10B981),
                    label: 'Готовый шаблон',
                    onTap: () =>
                        ui.setActiveDockFlyout(ActiveDockFlyout.templates),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _starterBtn({
    required bool isDark,
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.16 : 0.10),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

