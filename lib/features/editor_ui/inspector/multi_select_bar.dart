import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../domain/models/editor_enums.dart';
import '../utils/cad_ui_helpers.dart';

class MultiSelectBar extends StatelessWidget {
  final AppController controller;

  const MultiSelectBar({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller.selectionStore,
        controller.docStore,
        controller.uiStore,
      ]),
      builder: (context, _) {
        if (controller.uiStore.is3DMode) return const SizedBox.shrink();
        final selStore = controller.selectionStore;
        final doc = controller.docStore.document;
        final totalMultiSelected = selStore.totalMultiSelectedCount;
        final selectedObject = selStore.resolvePrimaryObject(doc);
        final selectedWall = selStore.resolvePrimaryWall(doc);
        final selectedElectricalItem = selStore.resolvePrimaryElectrical(doc);

        if (totalMultiSelected > 1 ||
            (totalMultiSelected >= 1 &&
                selStore.selectedDimensionIds.isNotEmpty &&
                selectedObject == null &&
                selectedWall == null &&
                selectedElectricalItem == null)) {
          final selObjs = selStore.resolveSelectedObjects(doc);
          final selElecs = selStore.resolveSelectedElectrical(doc);
          final alignableCount = selObjs.length + selElecs.length;
          final nonLightElecs = selElecs
              .where((e) => e.type != ElectricalType.light)
              .length;
          final maxW = math.max(
            320.0,
            MediaQuery.of(context).size.width - 40.0,
          );

          return Align(
            alignment: Alignment.topCenter,
            child: SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxW),
                child: Container(
                  margin: const EdgeInsets.only(top: 75),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D99FF),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black38,
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_box_outlined,
                          color: Colors.white,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Выделено: $totalMultiSelected ${totalMultiSelected == 1 ? "элемент" : "элементов"}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        if (alignableCount >= 2) ...[
                          const SizedBox(width: 10),
                          PopupMenuButton<String>(
                            tooltip: 'Выровнять (Align)',
                            onSelected: (mode) =>
                                controller.alignSelection(mode),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'left',
                                child: Text('По левому краю'),
                              ),
                              PopupMenuItem(
                                value: 'centerX',
                                child: Text('По центру X'),
                              ),
                              PopupMenuItem(
                                value: 'right',
                                child: Text('По правому краю'),
                              ),
                              PopupMenuDivider(),
                              PopupMenuItem(
                                value: 'top',
                                child: Text('По верхнему краю'),
                              ),
                              PopupMenuItem(
                                value: 'centerY',
                                child: Text('По центру Y'),
                              ),
                              PopupMenuItem(
                                value: 'bottom',
                                child: Text('По нижнему краю'),
                              ),
                            ],
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.align_horizontal_left,
                                    color: Colors.white,
                                    size: 15,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Выровнять ▾',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (alignableCount >= 3) ...[
                          const SizedBox(width: 6),
                          _barBtn(
                            label: 'Распред. X',
                            icon: Icons.horizontal_distribute,
                            onTap: () => controller.distributeSelection(
                              horizontal: true,
                            ),
                          ),
                          const SizedBox(width: 4),
                          _barBtn(
                            label: 'Распред. Y',
                            icon: Icons.vertical_distribute,
                            onTap: () => controller.distributeSelection(
                              horizontal: false,
                            ),
                          ),
                        ],
                        if (selObjs.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          _barBtn(
                            label: 'Прижать к стене',
                            icon: Icons.push_pin_outlined,
                            onTap: () => controller.snapSelectedFurnitureToWall(),
                          ),
                        ],
                        if (nonLightElecs >= 2 && nonLightElecs <= 5) ...[
                          const SizedBox(width: 6),
                          _barBtn(
                            label: 'Собрать блок (71 мм)',
                            icon: Icons.view_week_outlined,
                            onTap: () => controller.assembleSocketBlock71Mm(),
                          ),
                        ],
                        if (selObjs.isNotEmpty || selElecs.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          _barBtn(
                            label: 'В сборку',
                            icon: Icons.widgets_outlined,
                            onTap: () => _promptSaveCustomBlock(context),
                          ),
                        ],
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.redAccent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                          ),
                          onPressed: () => controller.deleteSelection(),
                          icon: const Icon(Icons.delete_outline, size: 16),
                          label: const Text(
                            'Удалить (Del)',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          icon: const Icon(
                            Icons.close,
                            color: Colors.white,
                            size: 18,
                          ),
                          onPressed: () =>
                              selStore.clearAll(keepBoundaryZone: true),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  Widget _barBtn({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 14),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _promptSaveCustomBlock(BuildContext context) async {
    final nameCtrl = TextEditingController(
      text: 'Сборка ${controller.docStore.document.customBlocks.length + 1}',
    );
    final isDark = controller.uiStore.isDarkTheme;
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        title: const Text('Сохранить в «Мои сборки»'),
        content: TextField(
          key: const ValueKey('custom_block_name_input'),
          controller: nameCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Название сборки',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(nameCtrl.text.trim()),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (res != null && res.isNotEmpty) {
      final saved = await controller.saveSelectionAsCustomBlock(res);
      if (saved != null && context.mounted) {
        showFloatingSnackBar(
          context,
          'Сборка «${saved.name}» сохранена (${saved.totalItemsCount} элем.)',
        );
      }
    }
  }
}
