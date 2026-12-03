import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../utils/cad_ui_helpers.dart';
import 'dialog_controller_scope.dart';

void showQuickWallDimensionDialog(
  BuildContext context,
  AppController controller,
  int wallIndex, {
  required void Function(int wallIndex) onOpenEditWallDialog,
}) {
  final doc = controller.docStore.document;
  if (wallIndex < 0 || wallIndex >= doc.walls.length) return;
  final wall = doc.walls[wallIndex];
  final double curInternalM = calcWallInternalLength(wall, doc.walls);
  final curMm = (curInternalM * 1000.0).round();
  int selectedDirMode = 1;

  showDialog(
    context: context,
    builder: (context) => DialogControllerScope(
      createControllers: () => [TextEditingController(text: curMm.toString())],
      builder: (context, ctrls) {
        final ctrl = ctrls[0];
        final bool isDark = controller.uiStore.isDarkTheme;
        final Color dlgBg = isDark ? const Color(0xFF0F172A) : Colors.white;
        final Color borderCol =
            isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
        final Color inputBg =
            isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
        final Color textCol = isDark ? Colors.white : const Color(0xFF0F172A);
        final Color subTextCol =
            isDark ? Colors.white70 : const Color(0xFF475569);
        final Color mutedCol =
            isDark ? Colors.white60 : const Color(0xFF64748B);

        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              insetPadding: adaptiveDialogInsetPadding(context),
              backgroundColor: dlgBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: borderCol, width: 1.2),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD97706).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.straighten_rounded,
                      color: Color(0xFFF59E0B),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Размер стены в свету',
                          style: TextStyle(
                            color: textCol,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Текущий размер: $curMm мм',
                          style: TextStyle(color: subTextCol, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: adaptiveDialogWidth(context, 380),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Новая длина (мм):',
                      style: TextStyle(
                        color: subTextCol,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: ctrl,
                      autofocus: true,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: TextStyle(
                        color: textCol,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: inputBg,
                        suffixText: 'мм',
                        suffixStyle: const TextStyle(
                          color: Color(0xFF38BDF8),
                          fontWeight: FontWeight.bold,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: borderCol),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: Color(0xFF0D99FF),
                            width: 1.8,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Направление расширения / сдвига:',
                      style: TextStyle(
                        color: subTextCol,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: selectedDirMode == -1
                                  ? const Color(0xFF0284C7)
                                      .withValues(alpha: 0.25)
                                  : Colors.transparent,
                              side: BorderSide(
                                color: selectedDirMode == -1
                                    ? const Color(0xFF38BDF8)
                                    : borderCol,
                                width: selectedDirMode == -1 ? 1.8 : 1.0,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () =>
                                setDlgState(() => selectedDirMode = -1),
                            icon: Icon(
                              Icons.arrow_back_rounded,
                              size: 16,
                              color: textCol,
                            ),
                            label: Text(
                              'Влево',
                              style: TextStyle(
                                color: textCol,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: selectedDirMode == 0
                                  ? const Color(0xFF0284C7)
                                      .withValues(alpha: 0.25)
                                  : Colors.transparent,
                              side: BorderSide(
                                color: selectedDirMode == 0
                                    ? const Color(0xFF38BDF8)
                                    : borderCol,
                                width: selectedDirMode == 0 ? 1.8 : 1.0,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () =>
                                setDlgState(() => selectedDirMode = 0),
                            icon: Icon(
                              Icons.compare_arrows_rounded,
                              size: 16,
                              color: textCol,
                            ),
                            label: Text(
                              'Симметр.',
                              style: TextStyle(
                                color: textCol,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: selectedDirMode == 1
                                  ? const Color(0xFF0284C7)
                                      .withValues(alpha: 0.25)
                                  : Colors.transparent,
                              side: BorderSide(
                                color: selectedDirMode == 1
                                    ? const Color(0xFF38BDF8)
                                    : borderCol,
                                width: selectedDirMode == 1 ? 1.8 : 1.0,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () =>
                                setDlgState(() => selectedDirMode = 1),
                            icon: Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
                              color: textCol,
                            ),
                            label: Text(
                              'Вправо',
                              style: TextStyle(
                                color: textCol,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    InkWell(
                      onTap: () {
                        Navigator.pop(context);
                        onOpenEditWallDialog(wallIndex);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Icon(Icons.tune_rounded, size: 15, color: mutedCol),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Настроить слои стены (пирог, материалы)...',
                                softWrap: true,
                                style: TextStyle(
                                  color: mutedCol,
                                  fontSize: 11.5,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Отмена', style: TextStyle(color: mutedCol)),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0D99FF),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    final newMm = double.tryParse(ctrl.text.replaceAll(',', '.'));
                    if (newMm != null && newMm > 50.0) {
                      final double targetM = newMm / 1000.0;
                      final double deltaM = targetM - curInternalM;
                      final double deltaPx = deltaM * 100.0;
                      parametricResizeWall(
                        controller,
                        wall,
                        deltaPx,
                        selectedDirMode,
                      );
                    }
                    Navigator.pop(context);
                  },
                  child: const Text(
                    'Применить',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            );
          },
        );
      },
    ),
  );
}
