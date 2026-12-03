import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../core/geometry/vec2.dart';
import '../../../domain/commands/cad_command.dart';
import '../../../domain/commands/electrical_commands.dart';
import '../../../domain/commands/object_commands.dart';
import '../../kitchen_builder/kitchen_generator.dart';
import '../utils/cad_ui_helpers.dart';

Future<void> showKitchenConfiguratorDialog(
  BuildContext context,
  AppController controller,
) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _KitchenConfiguratorDialog(controller: controller),
  );
}

class _KitchenConfiguratorDialog extends StatefulWidget {
  final AppController controller;

  const _KitchenConfiguratorDialog({required this.controller});

  @override
  State<_KitchenConfiguratorDialog> createState() =>
      _KitchenConfiguratorDialogState();
}

class _KitchenConfiguratorDialogState
    extends State<_KitchenConfiguratorDialog> {
  KitchenLayoutType _layout = KitchenLayoutType.lShape;
  int _moduleWidthMm = 600;
  double _lengthM = 3.0;
  double _wingM = 2.0;
  bool _includeFridge = true;
  bool _includeDishwasher = true;

  KitchenBuildResult _preview() {
    final doc = widget.controller.docStore.document;
    final vp = widget.controller.viewportStore;
    final origin = doc.zones.isNotEmpty
        ? doc.zones.first.visualCenter - const Vec2(140, 100)
        : (vp.viewportSize.width > 50
            ? Vec2(
                vp
                    .screenToWorld(
                      Offset(
                        vp.viewportSize.width / 2,
                        vp.viewportSize.height / 2,
                      ),
                    )
                    .dx,
                vp
                    .screenToWorld(
                      Offset(
                        vp.viewportSize.width / 2,
                        vp.viewportSize.height / 2,
                      ),
                    )
                    .dy,
              )
            : const Vec2(100, 100));

    return KitchenGenerator.generate(
      layout: _layout,
      originWorld: origin,
      moduleWidthMm: _moduleWidthMm,
      totalLengthM: _lengthM,
      wingLengthM: _wingM,
      includeDishwasher: _includeDishwasher,
      includeFridge: _includeFridge,
      walls: doc.walls,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.controller.uiStore.isDarkTheme;
    final preview = _preview();
    final tri = preview.workTriangle;

    return AlertDialog(
      insetPadding: adaptiveDialogInsetPadding(context),
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      title: Row(
        children: [
          const Icon(Icons.kitchen_outlined, color: Color(0xFF0D99FF)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Умный конструктор кухни',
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
        width: adaptiveDialogWidth(context, 500),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Планировка гарнитура:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Линейная'),
                    selected: _layout == KitchenLayoutType.linear,
                    onSelected: (_) =>
                        setState(() => _layout = KitchenLayoutType.linear),
                  ),
                  ChoiceChip(
                    label: const Text('Г-образная (L)'),
                    selected: _layout == KitchenLayoutType.lShape,
                    onSelected: (_) =>
                        setState(() => _layout = KitchenLayoutType.lShape),
                  ),
                  ChoiceChip(
                    label: const Text('П-образная (U)'),
                    selected: _layout == KitchenLayoutType.uShape,
                    onSelected: (_) =>
                        setState(() => _layout = KitchenLayoutType.uShape),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Шаг модулей (мм):',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final w in KitchenGenerator.allowedModuleWidthsMm)
                    ChoiceChip(
                      label: Text('$w мм'),
                      selected: _moduleWidthMm == w,
                      onSelected: (_) => setState(() => _moduleWidthMm = w),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Основной фронт: ${_lengthM.toStringAsFixed(1)} м',
                style: const TextStyle(fontSize: 12),
              ),
              Slider(
                value: _lengthM,
                min: 1.8,
                max: 5.4,
                divisions: 18,
                onChanged: (v) => setState(() => _lengthM = v),
              ),
              if (_layout != KitchenLayoutType.linear) ...[
                Text(
                  'Крыло: ${_wingM.toStringAsFixed(1)} м',
                  style: const TextStyle(fontSize: 12),
                ),
                Slider(
                  value: _wingM,
                  min: 1.2,
                  max: 3.6,
                  divisions: 12,
                  onChanged: (v) => setState(() => _wingM = v),
                ),
              ],
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Включить холодильник (600 мм)', style: TextStyle(fontSize: 12.5)),
                value: _includeFridge,
                onChanged: (v) => setState(() => _includeFridge = v),
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Включить посудомоечную машину (ПММ)', style: TextStyle(fontSize: 12.5)),
                value: _includeDishwasher,
                onChanged: (v) => setState(() => _includeDishwasher = v),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (tri.isOptimal
                          ? const Color(0xFF10B981)
                          : const Color(0xFFF59E0B))
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: tri.isOptimal
                        ? const Color(0xFF10B981)
                        : const Color(0xFFF59E0B),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Рабочий треугольник: ${tri.totalPerimeterM.toStringAsFixed(2)} м',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tri.recommendation,
                      style: const TextStyle(fontSize: 11),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Модулей: ${preview.objects.length} шт. • Розетки (техника/фартук): ${preview.electricalItems.length} шт. • Фартук 600 мм: ${preview.backsplashAreaSqM.toStringAsFixed(2)} м²',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton.icon(
          key: const ValueKey('apply_kitchen_btn'),
          onPressed: () {
            final cmds = <CadCommand>[
              for (final o in preview.objects) AddObjectCommand(o),
              for (final e in preview.electricalItems) AddElectricalCommand(e),
            ];
            widget.controller.docStore.execute(
              CompositeCommand(cmds, description: 'Разместить умную кухню'),
            );
            Navigator.of(context).pop();
            showFloatingSnackBar(
              context,
              'Кухня добавлена (${preview.objects.length} модулей, ${preview.electricalItems.length} розеток)',
            );
          },
          icon: const Icon(Icons.check, size: 17),
          label: const Text('Разместить кухню'),
        ),
      ],
    );
  }
}
