import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../utils/cad_ui_helpers.dart';

class UnderlayFlyout extends StatelessWidget {
  final AppController controller;

  const UnderlayFlyout({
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
        final underlay = controller.docStore.document.underlay;
        final textCol = isDark ? Colors.white : const Color(0xFF0F172A);
        final subCol = isDark ? Colors.white70 : const Color(0xFF64748B);

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.image_search_outlined,
                  color: Color(0xFF8B5CF6),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Подложка БТИ / Фото',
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
                  onPressed: () => ui.toggleUnderlayFlyout(),
                ),
              ],
            ),
            const Divider(),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('underlay_upload_btn'),
                onPressed: () async {
                  final ok = await controller.pickAndSetUnderlayImage();
                  if (ok && context.mounted) {
                    showFloatingSnackBar(
                      context,
                      'Подложка загружена. Выполните калибровку по 2 точкам!',
                    );
                  }
                },
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: Text(
                  underlay == null ? 'Выбрать из Фото / Галереи / Файлов' : 'Заменить фото / план',
                ),
              ),
            ),
            if (underlay != null) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const ValueKey('underlay_calibrate_btn'),
                  onPressed: () {
                    ui.startUnderlayCalibration();
                    ui.toggleUnderlayFlyout();
                    showFloatingSnackBar(
                      context,
                      'Кликните точку A и точку B известной стены на подложке',
                    );
                  },
                  icon: const Icon(Icons.straighten_rounded, size: 16),
                  label: const Text('Калибровать масштаб (2 точки)'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Прозрачность: ${(underlay.opacity * 100).round()}%',
                style: TextStyle(fontSize: 11.5, color: subCol),
              ),
              Slider(
                value: underlay.opacity.clamp(0.10, 0.90),
                min: 0.10,
                max: 0.90,
                divisions: 16,
                onChanged: (v) {
                  final next = underlay.clone()..opacity = v;
                  controller.updateUnderlayConfig(
                    next,
                    mergeKey: 'underlay_opacity',
                  );
                },
              ),
              Text(
                'Поворот: ${underlay.rotationDeg.toStringAsFixed(1)}°',
                style: TextStyle(fontSize: 11.5, color: subCol),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  _rotBtn('-0.5°', () {
                    final next = underlay.clone()
                      ..rotationDeg = underlay.rotationDeg - 0.5;
                    controller.updateUnderlayConfig(next);
                  }),
                  _rotBtn('-0.1°', () {
                    final next = underlay.clone()
                      ..rotationDeg = underlay.rotationDeg - 0.1;
                    controller.updateUnderlayConfig(next);
                  }),
                  _rotBtn('+0.1°', () {
                    final next = underlay.clone()
                      ..rotationDeg = underlay.rotationDeg + 0.1;
                    controller.updateUnderlayConfig(next);
                  }),
                  _rotBtn('+0.5°', () {
                    final next = underlay.clone()
                      ..rotationDeg = underlay.rotationDeg + 0.5;
                    controller.updateUnderlayConfig(next);
                  }),
                  _rotBtn('+90°', () {
                    final next = underlay.clone()
                      ..rotationDeg = (underlay.rotationDeg + 90.0) % 360.0;
                    controller.updateUnderlayConfig(next);
                  }),
                ],
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Ч/Б высокий контраст', style: TextStyle(fontSize: 12)),
                value: underlay.highContrastBw,
                onChanged: (v) {
                  final next = underlay.clone()..highContrastBw = v;
                  controller.updateUnderlayConfig(next);
                },
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Показывать подложку', style: TextStyle(fontSize: 12)),
                value: underlay.visible,
                onChanged: (v) {
                  final next = underlay.clone()..visible = v;
                  controller.updateUnderlayConfig(next);
                },
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Блокировать сдвиг (Lock)', style: TextStyle(fontSize: 12)),
                value: underlay.locked,
                onChanged: (v) {
                  if (v) ui.setMovingUnderlay(false);
                  final next = underlay.clone()..locked = v;
                  controller.updateUnderlayConfig(next);
                },
              ),
              if (!underlay.locked)
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Перемещать подложку мышью', style: TextStyle(fontSize: 12)),
                  value: ui.isMovingUnderlay,
                  onChanged: (v) => ui.setMovingUnderlay(v),
                ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                  onPressed: () => controller.updateUnderlayConfig(null),
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('Удалить подложку'),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _rotBtn(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFF0D99FF).withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0D99FF),
          ),
        ),
      ),
    );
  }
}
