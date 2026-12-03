import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../domain/models/editor_enums.dart';

class BottomStatusBar extends StatelessWidget {
  final AppController controller;

  const BottomStatusBar({
    super.key,
    required this.controller,
  });

  String _toolLabel(EditorTool tool) => switch (tool) {
        EditorTool.overview => 'Выделить',
        EditorTool.drawWall => 'Стена',
        EditorTool.drawRoomBox => 'Коробка (в свету)',
        EditorTool.drawHeatedFloorZone => 'Зона тёплого пола',
        EditorTool.drawDimension => 'Размер',
        EditorTool.addDoor => 'Дверь',
        EditorTool.addWindow => 'Окно',
        EditorTool.splitWall => 'Разделить стену',
        EditorTool.offsetWall => 'Смещение стены',
        EditorTool.extendTrimWall => 'Удлинить / Обрезать',
        EditorTool.arcWall => 'Дуга стены',
        EditorTool.addColumn => 'Колонна',
        EditorTool.addShaft => 'Вентшахта',
        EditorTool.addWallNiche => 'Ниша',
        EditorTool.addCeilingBeam => 'Ригель / Балка',
        EditorTool.calibrateUnderlay => 'Калибровка БТИ',
      };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller.viewportStore,
        controller.uiStore,
        controller.docStore,
      ]),
      builder: (_, _) {
        final ui = controller.uiStore;
        if (ui.is3DMode) return const SizedBox.shrink();

        final vp = controller.viewportStore;
        final doc = controller.docStore.document;
        final isDark = ui.isDarkTheme;
        final unit = doc.unitFormat;
        final cur = vp.cursorWorldPos;
        final String coordStr;
        if (cur == null) {
          coordStr = unit == UnitFormat.millimeters ? 'X: —  Y: — мм' : 'X: —  Y: — м';
        } else if (unit == UnitFormat.millimeters) {
          coordStr = 'X: ${(cur.dx * 10.0).round()}  Y: ${(cur.dy * 10.0).round()} мм';
        } else {
          coordStr =
              'X: ${(cur.dx / 100.0).toStringAsFixed(2)}  Y: ${(cur.dy / 100.0).toStringAsFixed(2)} м';
        }

        return Container(
          key: const ValueKey('bottom_status_bar'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            color: (isDark ? const Color(0xFF1E293B) : Colors.white)
                .withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  coordStr,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? const Color(0xFF38BDF8)
                        : const Color(0xFF0284C7),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '• ${_toolLabel(ui.selectedTool)}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Tab — длина/угол | ПКМ — меню | Ctrl+K — команды',
                  style: TextStyle(
                    fontSize: 10,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
