import 'package:flutter/material.dart';

import '../utils/cad_ui_helpers.dart';

void showKeyboardShortcutsModal(
  BuildContext context, {
  required bool isDarkTheme,
}) {
  const shortcuts = [
    (
      'Колесико мыши (зажать)',
      'Перемещение (панорама) камеры в любом месте (не двигает мебель)',
    ),
    (
      'Колесико мыши (крутить)',
      'Приближение / отдаление чертежа и 3D-сцены',
    ),
    (
      'Delete / Backspace',
      'Удалить выбранную мебель, окно, дверь или стену',
    ),
    (
      'R (или Shift + R)',
      'Повернуть выбранную мебель на 45° (или на 15°)',
    ),
    (
      'Стрелки ⬅️⬆️➡️⬇️',
      'Точно сдвинуть выбранную мебель на шаг сетки (с Shift — по 1 см)',
    ),
    ('Ctrl + D', 'Дублировать выбранный предмет мебели'),
    ('Ctrl + Z / Ctrl + Y', 'Отменить действие / Вернуть действие'),
    (
      'Пробел (Space)',
      'Быстрое переключение между 2D чертежом и 3D видом',
    ),
    (
      'Клик по стороне стены в 3D',
      'Открыть визуальный каталог текстур именно для этой стороны стены',
    ),
    (
      '1 / 2 / 3 / 4 / 5 / 6',
      'Быстрый выбор инструментов: Обзор, Стена, Коробка, Размер, Дверь, Окно',
    ),
    ('Esc', 'Снять выделение / Отменить текущее рисование'),
  ];

  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      insetPadding: adaptiveDialogInsetPadding(context),
      title: const Row(
        children: [
          Icon(Icons.keyboard_alt_outlined, color: Color(0xFF0D99FF)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Горячие клавиши и управление',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: adaptiveDialogWidth(context, 560),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: shortcuts
                .map(
                  (s) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 195,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isDarkTheme
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isDarkTheme
                                  ? const Color(0xFF475569)
                                  : Colors.blueGrey.shade200,
                            ),
                          ),
                          child: Text(
                            s.$1,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: isDarkTheme
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              s.$2,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Понятно'),
        ),
      ],
    ),
  );
}
