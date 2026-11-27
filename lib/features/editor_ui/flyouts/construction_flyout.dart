import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../domain/models/editor_enums.dart';

class ConstructionFlyout extends StatefulWidget {
  final AppController controller;

  const ConstructionFlyout({
    super.key,
    required this.controller,
  });

  @override
  State<ConstructionFlyout> createState() => _ConstructionFlyoutState();
}

class _ConstructionFlyoutState extends State<ConstructionFlyout> {
  final ScrollController _scrollCtrl = ScrollController();
  int _selectedCategoryIndex = 0; // 0: Все, 1: Окна, 2: Двери, 3: Стены, 4: Конструктив

  Widget _buildCategoryTab(
    int index,
    String title,
    IconData icon,
    bool isDark,
  ) {
    final isSelected = _selectedCategoryIndex == index;
    return InkWell(
      onTap: () => setState(() => _selectedCategoryIndex = index),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF0D99FF)
              : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF0D99FF)
                : (isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: isSelected
                  ? Colors.white
                  : (isDark ? Colors.white70 : const Color(0xFF475569)),
            ),
            const SizedBox(width: 4),
            Text(
              title,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white : const Color(0xFF0F172A)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = widget.controller.uiStore;
    final isDark = ui.isDarkTheme;

    return Scrollbar(
      controller: _scrollCtrl,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _scrollCtrl,
        padding: const EdgeInsets.only(right: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.foundation_rounded,
                  color: Color(0xFF0D99FF),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Строительство',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.close,
                    size: 18,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () =>
                      ui.setActiveDockFlyout(ActiveDockFlyout.none),
                ),
              ],
            ),
            Divider(
              color: isDark ? Colors.white24 : const Color(0xFFE2E8F0),
              height: 10,
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildCategoryTab(0, 'Все', Icons.apps_rounded, isDark),
                  const SizedBox(width: 4),
                  _buildCategoryTab(1, 'Окна', Icons.window_outlined, isDark),
                  const SizedBox(width: 4),
                  _buildCategoryTab(2, 'Двери', Icons.door_front_door_outlined, isDark),
                  const SizedBox(width: 4),
                  _buildCategoryTab(3, 'Стены', Icons.edit_road, isDark),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (_selectedCategoryIndex == 0 || _selectedCategoryIndex == 1) ...[
              _sectionHeader(
                isDark,
                Icons.window_outlined,
                'Окна:',
                const Color(0xFF38BDF8),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _choiceChip(
                    isDark: isDark,
                    label: '⚙️ Свой размер',
                    subtitle: 'Ш × В',
                    isSelected: ui.selectedTool == EditorTool.addWindow &&
                        ui.pendingWindowPreset == null,
                    color: const Color(0xFF38BDF8),
                    onTap: () {
                      ui.setPendingWindowPreset(null);
                      ui.setSelectedTool(EditorTool.addWindow);
                      ui.setActiveDockFlyout(ActiveDockFlyout.none);
                    },
                  ),
                  _choiceChip(
                    isDark: isDark,
                    label: '1-створчатое',
                    subtitle: '0.8×1.4м',
                    isSelected: false,
                    color: const Color(0xFF38BDF8),
                    onTap: () {
                      ui.setPendingWindowPreset((
                        width: 0.80,
                        height: 1.40,
                        sill: 0.85,
                        name: 'Одностворчатое окно',
                      ));
                      ui.setSelectedTool(EditorTool.addWindow);
                      ui.setActiveDockFlyout(ActiveDockFlyout.none);
                    },
                  ),
                  _choiceChip(
                    isDark: isDark,
                    label: '2-створчатое',
                    subtitle: '1.4×1.4м',
                    isSelected: false,
                    color: const Color(0xFF38BDF8),
                    onTap: () {
                      ui.setPendingWindowPreset((
                        width: 1.40,
                        height: 1.40,
                        sill: 0.85,
                        name: 'Двустворчатое окно',
                      ));
                      ui.setSelectedTool(EditorTool.addWindow);
                      ui.setActiveDockFlyout(ActiveDockFlyout.none);
                    },
                  ),
                  _choiceChip(
                    isDark: isDark,
                    label: '3-створчатое',
                    subtitle: '2.0×1.4м',
                    isSelected: false,
                    color: const Color(0xFF38BDF8),
                    onTap: () {
                      ui.setPendingWindowPreset((
                        width: 2.00,
                        height: 1.40,
                        sill: 0.85,
                        name: 'Трёхстворчатое окно',
                      ));
                      ui.setSelectedTool(EditorTool.addWindow);
                      ui.setActiveDockFlyout(ActiveDockFlyout.none);
                    },
                  ),
                  _choiceChip(
                    isDark: isDark,
                    label: 'Панорамное',
                    subtitle: '2.4×2.2м',
                    isSelected: false,
                    color: const Color(0xFF38BDF8),
                    onTap: () {
                      ui.setPendingWindowPreset((
                        width: 2.40,
                        height: 2.20,
                        sill: 0.0,
                        name: 'Панорамное окно',
                      ));
                      ui.setSelectedTool(EditorTool.addWindow);
                      ui.setActiveDockFlyout(ActiveDockFlyout.none);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            if (_selectedCategoryIndex == 0 || _selectedCategoryIndex == 2) ...[
              _sectionHeader(
                isDark,
                Icons.door_front_door_outlined,
                'Двери:',
                const Color(0xFF10B981),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _choiceChip(
                    isDark: isDark,
                    label: '⚙️ Свой размер',
                    subtitle: 'Ш × В',
                    isSelected: ui.selectedTool == EditorTool.addDoor &&
                        ui.isCustomDoorSelected,
                    color: const Color(0xFF10B981),
                    onTap: () {
                      ui.setPendingDoorPreset(null, isCustom: true);
                      ui.setSelectedTool(EditorTool.addDoor);
                      ui.setActiveDockFlyout(ActiveDockFlyout.none);
                    },
                  ),
                  _choiceChip(
                    isDark: isDark,
                    label: 'Межкомнатная',
                    subtitle: '0.8×2.1м',
                    isSelected: false,
                    color: const Color(0xFF10B981),
                    onTap: () {
                      ui.setPendingDoorPreset(
                        (width: 0.80, height: 2.10, name: 'Межкомнатная дверь'),
                        isCustom: false,
                      );
                      ui.setSelectedTool(EditorTool.addDoor);
                      ui.setActiveDockFlyout(ActiveDockFlyout.none);
                    },
                  ),
                  _choiceChip(
                    isDark: isDark,
                    label: 'Входная',
                    subtitle: '0.95×2.1м',
                    isSelected: false,
                    color: const Color(0xFF10B981),
                    onTap: () {
                      ui.setPendingDoorPreset(
                        (width: 0.95, height: 2.10, name: 'Входная дверь'),
                        isCustom: false,
                      );
                      ui.setSelectedTool(EditorTool.addDoor);
                      ui.setActiveDockFlyout(ActiveDockFlyout.none);
                    },
                  ),
                  _choiceChip(
                    isDark: isDark,
                    label: 'Раздвижная',
                    subtitle: '1.2×2.15м',
                    isSelected: false,
                    color: const Color(0xFF10B981),
                    onTap: () {
                      ui.setPendingDoorPreset(
                        (width: 1.20, height: 2.15, name: 'Раздвижная дверь'),
                        isCustom: false,
                      );
                      ui.setSelectedTool(EditorTool.addDoor);
                      ui.setActiveDockFlyout(ActiveDockFlyout.none);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            if (_selectedCategoryIndex == 0 || _selectedCategoryIndex == 3) ...[
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () {
                      ui.startFreeformSketch();
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: (ui.selectedTool == EditorTool.drawWall || ui.isFreeformSketchMode)
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFFF59E0B).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.edit_road,
                            size: 16,
                            color: (ui.selectedTool == EditorTool.drawWall || ui.isFreeformSketchMode)
                                ? Colors.white
                                : const Color(0xFFF59E0B),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Произвольно',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                              color: (ui.selectedTool == EditorTool.drawWall || ui.isFreeformSketchMode)
                                  ? Colors.white
                                  : const Color(0xFFF59E0B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      ui.setSelectedTool(EditorTool.drawRoomBox);
                      ui.setActiveDockFlyout(ActiveDockFlyout.none);
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: ui.selectedTool == EditorTool.drawRoomBox
                            ? const Color(0xFF0D99FF)
                            : const Color(0xFF0D99FF).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0xFF0D99FF).withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.crop_square_rounded,
                            size: 16,
                            color: ui.selectedTool == EditorTool.drawRoomBox
                                ? Colors.white
                                : const Color(0xFF0D99FF),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Коробка',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                              color: ui.selectedTool == EditorTool.drawRoomBox
                                  ? Colors.white
                                  : const Color(0xFF0D99FF),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: InkWell(
                    onTap: () =>
                        ui.setActiveDockFlyout(ActiveDockFlyout.templates),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF059669).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0xFF059669).withValues(alpha: 0.4),
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.dashboard_outlined,
                            size: 16,
                            color: Color(0xFF059669),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Шаблоны',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                              color: Color(0xFF059669),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(
    bool isDark,
    IconData icon,
    String title,
    Color color,
  ) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 12.5,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  Widget _choiceChip({
    required bool isDark,
    required String label,
    required String subtitle,
    required bool isSelected,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.25)
              : (isDark ? const Color(0xFF28282D) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? color
                : (isDark ? const Color(0xFF3E3E44) : const Color(0xFFCBD5E1)),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 11.5,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 9.5,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
