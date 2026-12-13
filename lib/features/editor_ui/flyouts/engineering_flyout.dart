import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../app/ui_chrome_store.dart';
import '../../../domain/commands/engineering_commands.dart';
import '../../../domain/models/editor_enums.dart';
import '../../electrical_pro/electrical_pro_calculator.dart';
import '../../engineering/engineering_calculator.dart';
import '../dialogs/electrical_calculator_dialog.dart';
import '../dialogs/heated_floor_calculator_dialog.dart';
import '../utils/cad_ui_helpers.dart';

class EngineeringFlyout extends StatelessWidget {
  final AppController controller;

  const EngineeringFlyout({
    super.key,
    required this.controller,
  });

  void _startPlacing(
    BuildContext context,
    EngineeringPreset preset,
    String hint,
  ) {
    controller.uiStore.setPendingEngineeringPreset(preset);
    controller.uiStore.setActiveDockFlyout(ActiveDockFlyout.none);
    controller.uiStore.setSelectedTool(EditorTool.overview);
    showFloatingSnackBar(context, hint);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = controller.uiStore.isDarkTheme;
    final doc = controller.docStore.document;
    final report = EngineeringCalculator.calculateReport(doc);

    return DefaultTabController(
      length: 4,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.plumbing_rounded,
                    color: Color(0xFF0EA5E9),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Инженерка (ВК / Тёплый пол / ОВиК)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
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
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: EdgeInsets.symmetric(horizontal: 10),
            labelStyle: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
            indicatorColor: Color(0xFF0EA5E9),
            tabs: [
              Tab(text: 'ВК Сантехника'),
              Tab(text: 'Тёплый пол'),
              Tab(text: 'ОВиК (Климат)'),
              Tab(text: 'Электрика'),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 270,
            child: TabBarView(
              children: [
                ListView(
                  children: [
                    _tile(
                      isDark: isDark,
                      icon: Icons.water_drop_outlined,
                      color: const Color(0xFF0EA5E9),
                      title: 'Стояк ХВС',
                      subtitle: 'Холодная вода, Ø32 мм',
                      onTap: () => _startPlacing(
                        context,
                        (
                          system: EngineeringSystem.plumbing,
                          kind: EngineeringKind.coldWaterRiser,
                          name: 'Стояк ХВС',
                          diameterMm: 32.0,
                          powerWatts: 0.0,
                        ),
                        'Кликните на плане для размещения стояка ХВС',
                      ),
                    ),
                    _tile(
                      isDark: isDark,
                      icon: Icons.local_fire_department_outlined,
                      color: const Color(0xFFEF4444),
                      title: 'Стояк ГВС / Полотенцесушитель',
                      subtitle: 'Горячая вода, Ø32 мм',
                      onTap: () => _startPlacing(
                        context,
                        (
                          system: EngineeringSystem.plumbing,
                          kind: EngineeringKind.hotWaterRiser,
                          name: 'Стояк ГВС',
                          diameterMm: 32.0,
                          powerWatts: 0.0,
                        ),
                        'Кликните на плане для размещения стояка ГВС',
                      ),
                    ),
                    _tile(
                      isDark: isDark,
                      icon: Icons.circle_outlined,
                      color: const Color(0xFF78716C),
                      title: 'Стояк канализации Ø110',
                      subtitle: 'Магистральный стояк, Ø110 мм',
                      onTap: () => _startPlacing(
                        context,
                        (
                          system: EngineeringSystem.plumbing,
                          kind: EngineeringKind.sewerRiser110,
                          name: 'Канализация Ø110',
                          diameterMm: 110.0,
                          powerWatts: 0.0,
                        ),
                        'Кликните на плане для размещения стояка Ø110',
                      ),
                    ),
                    _tile(
                      isDark: isDark,
                      icon: Icons.hub_outlined,
                      color: const Color(0xFF06B6D4),
                      title: 'Коллекторный узел ХВС/ГВС',
                      subtitle: 'Выводов: ${report.manifoldOutletsCount}',
                      onTap: () => _startPlacing(
                        context,
                        (
                          system: EngineeringSystem.plumbing,
                          kind: EngineeringKind.manifold,
                          name: 'Коллектор ХВС/ГВС',
                          diameterMm: 20.0,
                          powerWatts: 0.0,
                        ),
                        'Кликните для размещения коллекторного узла',
                      ),
                    ),
                    _tile(
                      isDark: isDark,
                      icon: Icons.linear_scale_rounded,
                      color: const Color(0xFF0EA5E9),
                      title: 'Труба ХВС (холодная вода)',
                      subtitle: 'Ø20 мм · 2 клика (начало → конец)',
                      onTap: () => _startPlacing(
                        context,
                        (
                          system: EngineeringSystem.plumbing,
                          kind: EngineeringKind.pipeCold,
                          name: 'Труба ХВС',
                          diameterMm: 20.0,
                          powerWatts: 0.0,
                        ),
                        'Кликните начальную точку трубы ХВС',
                      ),
                    ),
                    _tile(
                      isDark: isDark,
                      icon: Icons.linear_scale_rounded,
                      color: const Color(0xFFEF4444),
                      title: 'Труба ГВС (горячая вода)',
                      subtitle: 'Ø20 мм · 2 клика (начало → конец)',
                      onTap: () => _startPlacing(
                        context,
                        (
                          system: EngineeringSystem.plumbing,
                          kind: EngineeringKind.pipeHot,
                          name: 'Труба ГВС',
                          diameterMm: 20.0,
                          powerWatts: 0.0,
                        ),
                        'Кликните начальную точку трубы ГВС',
                      ),
                    ),
                    _tile(
                      isDark: isDark,
                      icon: Icons.linear_scale_rounded,
                      color: const Color(0xFF78716C),
                      title: 'Трасса канализации Ø50 (уклон 2.5 см/м)',
                      subtitle: '2 клика (начало → конец)',
                      onTap: () => _startPlacing(
                        context,
                        (
                          system: EngineeringSystem.plumbing,
                          kind: EngineeringKind.pipeDrain50,
                          name: 'Труба Ø50',
                          diameterMm: 50.0,
                          powerWatts: 0.0,
                        ),
                        'Кликните начальную точку трассы Ø50',
                      ),
                    ),
                    _tile(
                      isDark: isDark,
                      icon: Icons.dry_cleaning_outlined,
                      color: const Color(0xFFEF4444),
                      title: 'Полотенцесушитель',
                      subtitle: 'Электрический / водяной',
                      onTap: () => _startPlacing(
                        context,
                        (
                          system: EngineeringSystem.plumbing,
                          kind: EngineeringKind.towelRail,
                          name: 'Полотенцесушитель',
                          diameterMm: 20.0,
                          powerWatts: 180.0,
                        ),
                        'Кликните на стене санузла для размещения полотенцесушителя',
                      ),
                    ),
                  ],
                ),
                ListView(
                  children: [
                    _tile(
                      isDark: isDark,
                      icon: Icons.calculate_outlined,
                      color: const Color(0xFFEA580C),
                      title: 'Калькулятор трубы, бухт и расчётов',
                      subtitle: 'Шаг, бухты, контуры (≤80 м), гидравлика',
                      onTap: () {
                        controller.uiStore
                            .setActiveDockFlyout(ActiveDockFlyout.none);
                        showHeatedFloorCalculatorDialog(context, controller);
                      },
                    ),
                    _tile(
                      isDark: isDark,
                      icon: Icons.crop_free_rounded,
                      color: const Color(0xFFEF4444),
                      title: 'Нарисовать зону тёплого пола',
                      subtitle:
                          'Произвольный участок на плане (не зависит от стен)',
                      onTap: () {
                        controller.uiStore
                            .setActiveDockFlyout(ActiveDockFlyout.none);
                        controller.uiStore
                            .setSelectedTool(EditorTool.drawHeatedFloorZone);
                        showFloatingSnackBar(
                          context,
                          'Проведите по плану, чтобы задать зону тёплого пола',
                        );
                      },
                    ),
                    const Divider(height: 12),
                    if (doc.zones.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'Создайте комнату или зону для расчёта тёплого пола (отступ 15 см от стен минус стационарная мебель, 150 Вт/м²).',
                          style: TextStyle(fontSize: 12),
                        ),
                      )
                    else
                      for (final z in doc.zones)
                        _tile(
                          isDark: isDark,
                          icon: Icons.waves_rounded,
                          color: const Color(0xFFEA580C),
                          title: 'Тёплый пол: ${z.name}',
                          subtitle:
                              'Авторасчёт (отступ 15 см − мебель, 150 Вт/м²)',
                          onTap: () {
                            final hf = EngineeringCalculator.buildHeatedFloorZone(
                              z,
                              doc.objects,
                            );
                            controller.docStore.execute(
                              AddHeatedFloorZoneCommand(hf),
                            );
                            controller.uiStore
                                .setActiveDockFlyout(ActiveDockFlyout.none);
                            showFloatingSnackBar(
                              context,
                              'Тёплый пол «${z.name}»: ${hf.netAreaSqM.toStringAsFixed(2)} м² (${hf.pipeLengthM.toStringAsFixed(1)} м трубы, ${hf.pipeSpacingMm.round()} мм шаг)',
                            );
                          },
                        ),
                    _tile(
                      isDark: isDark,
                      icon: Icons.thermostat_outlined,
                      color: const Color(0xFFEA580C),
                      title: 'Терморегулятор тёплого пола',
                      subtitle: 'h = 900 мм у входа в зону',
                      onTap: () => _startPlacing(
                        context,
                        (
                          system: EngineeringSystem.heatedFloor,
                          kind: EngineeringKind.thermostat,
                          name: 'Терморегулятор',
                          diameterMm: 68.0,
                          powerWatts: 0.0,
                        ),
                        'Кликните на стене для размещения терморегулятора',
                      ),
                    ),
                  ],
                ),
                ListView(
                  children: [
                    _tile(
                      isDark: isDark,
                      icon: Icons.view_week_outlined,
                      color: const Color(0xFFF97316),
                      title: 'Радиатор отопления (~100 Вт/м²)',
                      subtitle: 'Автопривязка к окну и расчёт мощности',
                      onTap: () => _startPlacing(
                        context,
                        (
                          system: EngineeringSystem.hvac,
                          kind: EngineeringKind.radiator,
                          name: 'Радиатор',
                          diameterMm: 20.0,
                          powerWatts: 1200.0,
                        ),
                        'Кликните у окна для установки радиатора',
                      ),
                    ),
                    _tile(
                      isDark: isDark,
                      icon: Icons.ac_unit_rounded,
                      color: const Color(0xFF8B5CF6),
                      title: 'Сплит-система (внутренний блок)',
                      subtitle: 'Кондиционер настенный',
                      onTap: () => _startPlacing(
                        context,
                        (
                          system: EngineeringSystem.hvac,
                          kind: EngineeringKind.splitIndoor,
                          name: 'Сплит внутренний',
                          diameterMm: 16.0,
                          powerWatts: 2500.0,
                        ),
                        'Кликните на стене для размещения внутреннего блока',
                      ),
                    ),
                    _tile(
                      isDark: isDark,
                      icon: Icons.air_rounded,
                      color: const Color(0xFF8B5CF6),
                      title: 'Наружный блок сплит-системы',
                      subtitle: 'Фасадный блок',
                      onTap: () => _startPlacing(
                        context,
                        (
                          system: EngineeringSystem.hvac,
                          kind: EngineeringKind.splitOutdoor,
                          name: 'Сплит наружный',
                          diameterMm: 16.0,
                          powerWatts: 0.0,
                        ),
                        'Кликните на фасаде для размещения наружного блока',
                      ),
                    ),
                    _tile(
                      isDark: isDark,
                      icon: Icons.route_outlined,
                      color: const Color(0xFF8B5CF6),
                      title: 'Трасса фреон/дренаж кондиционера',
                      subtitle: '2 клика (внутренний → наружный блок)',
                      onTap: () => _startPlacing(
                        context,
                        (
                          system: EngineeringSystem.hvac,
                          kind: EngineeringKind.acDrainLine,
                          name: 'Трасса фреон/дренаж',
                          diameterMm: 16.0,
                          powerWatts: 0.0,
                        ),
                        'Кликните начальную точку трассы кондиционера',
                      ),
                    ),
                  ],
                ),
                Builder(
                  builder: (_) {
                    final load =
                        ElectricalProCalculator.calculateDetailedLoad(doc);
                    return ListView(
                      children: [
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B)
                                .withValues(alpha: isDark ? 0.14 : 0.08),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xFFF59E0B)
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              buildAdaptiveKvRow(
                                label: 'Расчётная нагрузка (1Ф 230В):',
                                value:
                                    '${load.calculatedPowerKw.toStringAsFixed(2)} кВт (${load.calculatedCurrentA.toStringAsFixed(1)} А)',
                              ),
                              buildAdaptiveKvRow(
                                label: 'Щит DIN:',
                                value:
                                    '${load.enclosureModules} мод. · ${load.lines.length} линий',
                              ),
                            ],
                          ),
                        ),
                        _tile(
                          isDark: isDark,
                          icon: Icons.electric_bolt_rounded,
                          color: const Color(0xFFF59E0B),
                          title: 'Калькулятор электрики и сборка щита',
                          subtitle:
                              'Нагрузки, кабель, автоматы, схема DIN, 24/7 и мастер',
                          onTap: () {
                            controller.uiStore
                                .setActiveDockFlyout(ActiveDockFlyout.none);
                            showElectricalCalculatorDialog(context, controller);
                          },
                        ),
                        _tile(
                          isDark: isDark,
                          icon: Icons.electrical_services_rounded,
                          color: const Color(0xFF0D99FF),
                          title: 'Установить электрощиток (DIN) на план',
                          subtitle:
                              'Точка расчёта длин кабелей и падения напряжения',
                          onTap: () {
                            controller.uiStore
                                .setActiveDockFlyout(ActiveDockFlyout.none);
                            controller.uiStore.setPendingElectricalPreset((
                              type: ElectricalType.socket,
                              subType: 'electrical_panel',
                              name: 'Электрощиток',
                              defaultHeightMm: 1500.0,
                            ));
                            controller.uiStore
                                .setSelectedTool(EditorTool.overview);
                            showFloatingSnackBar(
                              context,
                              'Кликните на стене для размещения электрощитка',
                            );
                          },
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile({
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
                color: Color(0xFF0EA5E9),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
