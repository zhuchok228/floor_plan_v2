import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../core/units/unit_formatter.dart';
import '../../../domain/models/editor_enums.dart';
import '../dialogs/electrical_calculator_dialog.dart';
import '../utils/cad_ui_helpers.dart';

class ElectricalFlyout extends StatelessWidget {
  final AppController controller;

  const ElectricalFlyout({
    super.key,
    required this.controller,
  });

  void _startPlacing(
    BuildContext context,
    ElectricalType type,
    String subType,
    String name,
    double heightMm,
  ) {
    controller.uiStore.setPendingElectricalPreset((
      type: type,
      subType: subType,
      name: name,
      defaultHeightMm: heightMm,
    ));
    controller.uiStore.setActiveDockFlyout(ActiveDockFlyout.none);
    controller.selectionStore.clearAll(keepBoundaryZone: true);
    controller.uiStore.setSelectedTool(EditorTool.overview);
    showFloatingSnackBar(
      context,
      type == ElectricalType.light
          ? 'Размещение: $name. Кликните в любом месте потолка.'
          : 'Размещение: $name. Наведите курсор на стену (прилипает к внутренней стороне) и кликните.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = controller.uiStore.isDarkTheme;
    final doc = controller.docStore.document;
    final unit = doc.unitFormat;
    String fmtMm(double mm) => UnitFormatter.formatMm(mm, unit);

    return DefaultTabController(
      length: 3,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.electrical_services_rounded,
                    color: Color(0xFFF59E0B),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Электрика и освещение (2D)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: Icon(
                  Icons.close,
                  size: 18,
                  color: isDark ? Colors.white70 : const Color(0xFF64748B),
                ),
                onPressed: () => controller.uiStore
                    .setActiveDockFlyout(ActiveDockFlyout.none),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ListenableBuilder(
            listenable: controller.docStore,
            builder: (_, _) => Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: const Text('Штробы и кабель', style: TextStyle(fontSize: 10.5)),
                  selected: doc.layerSettings.showCableRouting,
                  onSelected: (v) {
                    doc.layerSettings.showCableRouting = v;
                    controller.docStore.mutateAndBump();
                  },
                ),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: const Text('Связи свет', style: TextStyle(fontSize: 10.5)),
                  selected: doc.layerSettings.showSwitchLinks,
                  onSelected: (v) {
                    doc.layerSettings.showSwitchLinks = v;
                    controller.docStore.mutateAndBump();
                  },
                ),
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(
                    Icons.electric_bolt_rounded,
                    size: 14,
                    color: Color(0xFFF59E0B),
                  ),
                  label: const Text(
                    'Калькулятор и щит',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    controller.uiStore
                        .setActiveDockFlyout(ActiveDockFlyout.none);
                    showElectricalCalculatorDialog(context, controller);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: EdgeInsets.symmetric(horizontal: 10),
            labelStyle: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
            indicatorColor: Color(0xFFF59E0B),
            tabs: [
              Tab(text: 'Розетки 220V'),
              Tab(text: 'Выключатели'),
              Tab(text: 'Светильники'),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 290,
            child: TabBarView(
              children: [
                ListView(
                  children: [
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.power,
                      color: const Color(0xFF0D99FF),
                      title: 'Одинарная розетка 220V',
                      subtitle: 'Стандартная, h=${fmtMm(300)} от пола',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.socket,
                        'socket_single',
                        'Розетка 220V',
                        300.0,
                      ),
                    ),
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.power_rounded,
                      color: const Color(0xFF0D99FF),
                      title: 'Двойная розетка 220V',
                      subtitle: 'Блок на 2 поста, h=${fmtMm(300)} от пола',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.socket,
                        'socket_double',
                        'Розетка 2x220V',
                        300.0,
                      ),
                    ),
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.countertops_outlined,
                      color: const Color(0xFF38BDF8),
                      title: 'Розетка фартука кухни',
                      subtitle: 'Рабочая зона, h=${fmtMm(1050)} от пола',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.socket,
                        'socket_kitchen',
                        'Розетка фартука',
                        1050.0,
                      ),
                    ),
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.tv_rounded,
                      color: const Color(0xFF818CF8),
                      title: 'Розетка ТВ и Интернет (RJ-45)',
                      subtitle: 'Подвесной ТВ, h=${fmtMm(1100)} от пола',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.socket,
                        'socket_tv',
                        'Розетка ТВ/LAN',
                        1100.0,
                      ),
                    ),
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.water_drop_outlined,
                      color: const Color(0xFF06B6D4),
                      title: 'Влагозащитная розетка IP44',
                      subtitle: 'Для санузлов, h=${fmtMm(1000)} от пола',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.socket,
                        'socket_ip44',
                        'Розетка IP44',
                        1000.0,
                      ),
                    ),
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.flash_on_rounded,
                      color: const Color(0xFFEF4444),
                      title: 'Силовая розетка (плита/духовка)',
                      subtitle: 'Высокая мощность, h=${fmtMm(100)} от пола',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.socket,
                        'socket_power',
                        'Розетка силовая',
                        100.0,
                      ),
                    ),
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.electrical_services_rounded,
                      color: const Color(0xFFF59E0B),
                      title: 'Электрощиток (DIN)',
                      subtitle: 'Точка ввода кабелей, h=${fmtMm(1500)} от пола',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.socket,
                        'electrical_panel',
                        'Электрощиток',
                        1500.0,
                      ),
                    ),
                  ],
                ),
                ListView(
                  children: [
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.toggle_on_outlined,
                      color: const Color(0xFF10B981),
                      title: 'Одноклавишный выключатель',
                      subtitle: 'Основной свет, h=${fmtMm(900)} от пола',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.switchItem,
                        'switch_1k',
                        'Выключатель 1-клав',
                        900.0,
                      ),
                    ),
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.view_stream_rounded,
                      color: const Color(0xFF10B981),
                      title: 'Двухклавишный выключатель',
                      subtitle: '2 группы света, h=${fmtMm(900)} от пола',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.switchItem,
                        'switch_2k',
                        'Выключатель 2-клав',
                        900.0,
                      ),
                    ),
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.sync_alt_rounded,
                      color: const Color(0xFF34D399),
                      title: 'Проходной / коридорный выключатель',
                      subtitle: 'Управление из 2 мест, h=${fmtMm(900)} от пола',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.switchItem,
                        'switch_cross',
                        'Выключатель проходной',
                        900.0,
                      ),
                    ),
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.tune_rounded,
                      color: const Color(0xFF059669),
                      title: 'Диммер (регулятор яркости)',
                      subtitle: 'Плавная регулировка, h=${fmtMm(900)} от пола',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.switchItem,
                        'switch_dimmer',
                        'Диммер света',
                        900.0,
                      ),
                    ),
                  ],
                ),
                ListView(
                  children: [
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.adjust_rounded,
                      color: const Color(0xFFF59E0B),
                      title: 'Точечный светильник (спот)',
                      subtitle: 'Потолочный встроенный, h=${fmtMm(2600)}',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.light,
                        'spot',
                        'Точечный спот',
                        2600.0,
                      ),
                    ),
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.light_rounded,
                      color: const Color(0xFFFBBF24),
                      title: 'Люстра потолочная (подвес)',
                      subtitle: 'Центральный свет, h=${fmtMm(2400)}',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.light,
                        'chandelier',
                        'Люстра потолочная',
                        2400.0,
                      ),
                    ),
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.wb_incandescent_outlined,
                      color: const Color(0xFFF97316),
                      title: 'Настенное бра',
                      subtitle: 'Прикроватный/зонный свет, h=${fmtMm(1800)}',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.light,
                        'sconce',
                        'Бра настенное',
                        1800.0,
                      ),
                    ),
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.linear_scale_rounded,
                      color: const Color(0xFFFBBF24),
                      title: 'Светодиодная лента (LED)',
                      subtitle: 'Контурная подсветка, h=${fmtMm(2500)}',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.light,
                        'led',
                        'Светодиодная лента LED',
                        2500.0,
                      ),
                    ),
                    _buildTile(
                      isDark: isDark,
                      icon: Icons.more_horiz_rounded,
                      color: const Color(0xFFEAB308),
                      title: 'Трековый светильник',
                      subtitle: 'Шинопровод, h=${fmtMm(2600)}',
                      onTap: () => _startPlacing(
                        context,
                        ElectricalType.light,
                        'track',
                        'Трековый светильник',
                        2600.0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTile({
    required bool isDark,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E22) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark ? const Color(0xFF333338) : const Color(0xFFE2E8F0),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, color: color, size: 17),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.add_circle_outline,
                size: 16,
                color: Color(0xFF0D99FF),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
