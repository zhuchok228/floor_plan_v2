import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../domain/commands/block_commands.dart';
import '../../estimate/snapshot_comparison.dart';
import '../utils/cad_ui_helpers.dart';

Future<void> showSnapshotsDialog(
  BuildContext context,
  AppController controller,
) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _SnapshotsDialog(controller: controller),
  );
}

class _SnapshotsDialog extends StatefulWidget {
  final AppController controller;

  const _SnapshotsDialog({required this.controller});

  @override
  State<_SnapshotsDialog> createState() => _SnapshotsDialogState();
}

class _SnapshotsDialogState extends State<_SnapshotsDialog> {
  final TextEditingController _nameCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.controller.uiStore.isDarkTheme;
    return ListenableBuilder(
      listenable: widget.controller.docStore,
      builder: (context, _) {
        final doc = widget.controller.docStore.document;
        final currentMetrics = SnapshotMetrics.compute(doc);
        final snaps = doc.snapshots;

        return AlertDialog(
          insetPadding: adaptiveDialogInsetPadding(context),
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          title: Row(
            children: [
              const Icon(Icons.compare_arrows_rounded, color: Color(0xFF0D99FF)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Варианты планировки (Snapshots)',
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
            width: adaptiveDialogWidth(context, 620),
            height: math.min(430.0, MediaQuery.sizeOf(context).height * 0.65),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('snapshot_name_input'),
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: 'Название варианта (напр. Кухня-гостиная)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      key: const ValueKey('save_snapshot_btn'),
                      onPressed: () {
                        final name = _nameCtrl.text.trim().isEmpty
                            ? 'Вариант ${snaps.length + 1}'
                            : _nameCtrl.text.trim();
                        widget.controller.saveNamedSnapshot(name);
                        _nameCtrl.clear();
                      },
                      icon: const Icon(Icons.bookmark_add_outlined, size: 17),
                      label: const Text('Сохранить'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D99FF).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF0D99FF).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    'Текущий проект • Жилая S: ${currentMetrics.livingAreaSqM.toStringAsFixed(2)} м² • '
                    'Бюджет (Оптима): ${currentMetrics.budgetOptimalRub.toStringAsFixed(0)} ₽ • '
                    'Хранение: ${currentMetrics.storageVolumeCuM.toStringAsFixed(2)} м³ • '
                    'Коллизии: ${currentMetrics.collisionsCount}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: snaps.isEmpty
                      ? Center(
                          child: Text(
                            'Сохраните 2+ варианта планировки для сравнения площади, бюджета, хранения и коллизий.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: snaps.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (ctx, i) {
                            final s = snaps[i];
                            return Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF0F172A)
                                    : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white12
                                      : const Color(0xFFCBD5E1),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          s.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Wrap(
                                          spacing: 10,
                                          runSpacing: 4,
                                          children: [
                                            _metricPill(
                                              'Жилая S',
                                              '${s.livingAreaSqM.toStringAsFixed(2)} м²',
                                            ),
                                            _metricPill(
                                              'Бюджет',
                                              '${s.budgetOptimalRub.toStringAsFixed(0)} ₽',
                                            ),
                                            _metricPill(
                                              'Хранение',
                                              '${s.storageVolumeCuM.toStringAsFixed(2)} м³',
                                            ),
                                            _metricPill(
                                              'Коллизии',
                                              '${s.collisionsCount}',
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  OutlinedButton(
                                    onPressed: () {
                                      widget.controller.restoreProjectSnapshot(s);
                                      Navigator.of(ctx).pop();
                                      showFloatingSnackBar(
                                        context,
                                        'Восстановлен вариант «${s.name}»',
                                      );
                                    },
                                    child: const Text('Выбрать'),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.redAccent,
                                      size: 18,
                                    ),
                                    onPressed: () {
                                      widget.controller.docStore.execute(
                                        DeleteProjectSnapshotCommand(s.id),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Закрыть'),
            ),
          ],
        );
      },
    );
  }

  Widget _metricPill(String label, String val) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFF0D99FF).withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          '$label: $val',
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      );
}
