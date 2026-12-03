import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../domain/commands/document_commands.dart';
import '../../domain/models/editor_enums.dart';
import '../../engine/render_3d/camera_3d.dart';
import 'bottom_status_bar.dart';
import 'dialogs/moodboard_dialog.dart';
import 'flyouts/construction_flyout.dart';
import 'flyouts/electrical_flyout.dart';
import 'flyouts/engineering_flyout.dart';
import 'flyouts/furniture_flyout.dart';
import 'flyouts/snapping_flyout.dart';
import 'flyouts/templates_flyout.dart';
import 'flyouts/textures_flyout.dart';
import 'utils/cad_ui_helpers.dart';

class BottomDock extends StatefulWidget {
  final AppController controller;
  final VoidCallback? onCapturePng2x;

  const BottomDock({
    super.key,
    required this.controller,
    this.onCapturePng2x,
  });

  @override
  State<BottomDock> createState() => _BottomDockState();
}

class _BottomDockState extends State<BottomDock> {
  bool _hoveringWallToolBtn = false;
  bool _hoveringThicknessPopup = false;
  Timer? _hideThicknessTimer;

  @override
  void dispose() {
    _hideThicknessTimer?.cancel();
    super.dispose();
  }

  void _scheduleHideThicknessPopup() {
    _hideThicknessTimer?.cancel();
    _hideThicknessTimer = Timer(const Duration(milliseconds: 280), () {
      if (!_hoveringWallToolBtn && !_hoveringThicknessPopup && mounted) {
        setState(() {});
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([ctrl.docStore, ctrl.uiStore]),
      builder: (context, _) {
        final isDark = ctrl.uiStore.isDarkTheme;
        final is3DMode = ctrl.uiStore.is3DMode;
        final doc = ctrl.docStore.document;

        return Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            child: is3DMode
                ? _Bottom3DBar(
                    controller: ctrl,
                    onCapturePng2x: widget.onCapturePng2x,
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildDockFlyoutContainer(ctrl, isDark),
                      if (_hoveringWallToolBtn ||
                          _hoveringThicknessPopup ||
                          ctrl.uiStore.showThicknessPopup)
                        MouseRegion(
                          onEnter: (_) {
                            _hideThicknessTimer?.cancel();
                            setState(() => _hoveringThicknessPopup = true);
                          },
                          onExit: (_) {
                            _hoveringThicknessPopup = false;
                            _scheduleHideThicknessPopup();
                          },
                          child: Container(
                            width: math.min(
                              320.0,
                              MediaQuery.sizeOf(context).width - 20.0,
                            ),
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF1E293B)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF334155)
                                    : const Color(0xFFCBD5E1),
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black26,
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF0F172A)
                                        : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFF334155)
                                          : const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                  child: Container(
                                    width: 20,
                                    height: (ctrl.uiStore.currentThicknessCm /
                                            50.0 *
                                            22.0)
                                        .clamp(3.0, 24.0),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0D99FF),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Толщина: ${(ctrl.uiStore.currentThicknessCm * 10).round()} мм',
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Expanded(
                                  child: Slider(
                                    value: ctrl.uiStore.currentThicknessCm,
                                    min: 5,
                                    max: 50,
                                    divisions: 45,
                                    onChanged: (v) =>
                                        ctrl.uiStore.setCurrentThicknessCm(v),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            margin: EdgeInsets.only(
                              left: MediaQuery.sizeOf(context).width < 640
                                  ? 74
                                  : 80,
                              right: 6,
                              bottom: 4,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF2C2C2E).withValues(alpha: 0.96)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF3E3E42)
                                    : const Color(0xFFE2E8F0),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: isDark ? Colors.black54 : Colors.black12,
                                  blurRadius: isDark ? 20 : 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildToolBtn(
                                    ctrl,
                                    isDark,
                                    EditorTool.overview,
                                    Icons.near_me_outlined,
                                    'Выделить',
                                  ),
                                  _buildWallHoverToolBtn(
                                    ctrl,
                                    isDark,
                                    EditorTool.drawWall,
                                    Icons.edit_road,
                                    'Стена (${ctrl.uiStore.currentThicknessCm.round()} см)',
                                  ),
                                  InkWell(
                                    onTap: () {
                                      final next = ctrl.uiStore.activeDockFlyout ==
                                              ActiveDockFlyout.construction
                                          ? ActiveDockFlyout.none
                                          : ActiveDockFlyout.construction;
                                      ctrl.uiStore.setActiveDockFlyout(next);
                                    },
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _isConstructionTool(ctrl.uiStore.selectedTool)
                                            ? const Color(0xFF0D99FF)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.foundation_rounded,
                                            size: 15,
                                            color: _isConstructionTool(ctrl.uiStore.selectedTool)
                                                ? Colors.white
                                                : (isDark
                                                    ? Colors.white70
                                                    : Colors.black87),
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            _constructionLabel(ctrl.uiStore.selectedTool),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.bold,
                                              color: _isConstructionTool(ctrl.uiStore.selectedTool)
                                                  ? Colors.white
                                                  : (isDark
                                                      ? Colors.white
                                                      : Colors.black87),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              _buildToolBtn(
                                ctrl,
                                isDark,
                                EditorTool.drawDimension,
                                Icons.straighten_rounded,
                                'Размер',
                              ),
                              InkWell(
                                onTap: () {
                                  final next = ctrl.uiStore.activeDockFlyout ==
                                          ActiveDockFlyout.furniture
                                      ? ActiveDockFlyout.none
                                      : ActiveDockFlyout.furniture;
                                  ctrl.uiStore.setActiveDockFlyout(next);
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 1,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ctrl.uiStore.activeDockFlyout ==
                                            ActiveDockFlyout.furniture
                                        ? const Color(0xFF0D99FF)
                                        : (isDark
                                            ? Colors.transparent
                                            : const Color(0xFFF1F5F9)),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.chair_outlined,
                                        size: 15,
                                        color: ctrl.uiStore.activeDockFlyout ==
                                                ActiveDockFlyout.furniture
                                            ? Colors.white
                                            : (isDark
                                                ? Colors.white70
                                                : Colors.black87),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Мебель / 3D ▾',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color:
                                              ctrl.uiStore.activeDockFlyout ==
                                                      ActiveDockFlyout.furniture
                                                  ? Colors.white
                                                  : (isDark
                                                      ? Colors.white
                                                      : Colors.black87),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () {
                                  final next = ctrl.uiStore.activeDockFlyout ==
                                          ActiveDockFlyout.electrical
                                      ? ActiveDockFlyout.none
                                      : ActiveDockFlyout.electrical;
                                  ctrl.uiStore.setActiveDockFlyout(next);
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 1,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (ctrl.uiStore.activeDockFlyout ==
                                                ActiveDockFlyout.electrical ||
                                            ctrl.uiStore
                                                    .pendingElectricalPreset !=
                                                null)
                                        ? const Color(0xFFF59E0B)
                                        : (isDark
                                            ? Colors.transparent
                                            : const Color(0xFFF1F5F9)),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.electrical_services_rounded,
                                        size: 15,
                                        color: (ctrl.uiStore.activeDockFlyout ==
                                                    ActiveDockFlyout
                                                        .electrical ||
                                                ctrl.uiStore
                                                        .pendingElectricalPreset !=
                                                    null)
                                            ? Colors.white
                                            : (isDark
                                                ? Colors.white70
                                                : Colors.black87),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Электрика ▾',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: (ctrl.uiStore
                                                          .activeDockFlyout ==
                                                      ActiveDockFlyout
                                                          .electrical ||
                                                  ctrl.uiStore
                                                          .pendingElectricalPreset !=
                                                      null)
                                              ? Colors.white
                                              : (isDark
                                                  ? Colors.white
                                                  : Colors.black87),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () {
                                  final next = ctrl.uiStore.activeDockFlyout ==
                                          ActiveDockFlyout.engineering
                                      ? ActiveDockFlyout.none
                                      : ActiveDockFlyout.engineering;
                                  ctrl.uiStore.setActiveDockFlyout(next);
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 1,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (ctrl.uiStore.activeDockFlyout ==
                                                ActiveDockFlyout.engineering ||
                                            ctrl.uiStore
                                                    .pendingEngineeringPreset !=
                                                null)
                                        ? const Color(0xFF0EA5E9)
                                        : (isDark
                                            ? Colors.transparent
                                            : const Color(0xFFF1F5F9)),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.plumbing_rounded,
                                        size: 14,
                                        color: (ctrl.uiStore.activeDockFlyout ==
                                                    ActiveDockFlyout
                                                        .engineering ||
                                                ctrl.uiStore
                                                        .pendingEngineeringPreset !=
                                                    null)
                                            ? Colors.white
                                            : (isDark
                                                ? Colors.white70
                                                : Colors.black87),
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        'Инженерка ▾',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: (ctrl.uiStore
                                                          .activeDockFlyout ==
                                                      ActiveDockFlyout
                                                          .engineering ||
                                                  ctrl.uiStore
                                                          .pendingEngineeringPreset !=
                                                      null)
                                              ? Colors.white
                                              : (isDark
                                                  ? Colors.white
                                                  : Colors.black87),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () {
                                  final next = ctrl.uiStore.activeDockFlyout ==
                                          ActiveDockFlyout.textures
                                      ? ActiveDockFlyout.none
                                      : ActiveDockFlyout.textures;
                                  ctrl.uiStore.setActiveDockFlyout(next);
                                },
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.texture_rounded,
                                        size: 15,
                                        color: Color(0xFF0D99FF),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Текстуры',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black87,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 3),
                              ActionChip(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 2),
                                labelPadding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                visualDensity: VisualDensity.compact,
                                avatar: const Icon(
                                  Icons.grid_4x4,
                                  size: 14,
                                  color: Color(0xFF0D99FF),
                                ),
                                label: Text(
                                  'Шаг: ${doc.snapSettings.gridStepCm.round()} см',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                                onPressed: () {
                                  final nextIdx = (kGridStepsCm.indexOf(
                                            doc.snapSettings.gridStepCm,
                                          ) +
                                          1) %
                                      kGridStepsCm.length;
                                  doc.snapSettings.gridStepCm =
                                      kGridStepsCm[nextIdx];
                                  ctrl.docStore.mutateAndBump();
                                },
                              ),
                              const SizedBox(width: 3),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor:
                                      ctrl.uiStore.activeDockFlyout ==
                                              ActiveDockFlyout.snapping
                                          ? Colors.white
                                          : const Color(0xFF059669),
                                  backgroundColor:
                                      ctrl.uiStore.activeDockFlyout ==
                                              ActiveDockFlyout.snapping
                                          ? const Color(0xFF059669)
                                          : null,
                                  side: const BorderSide(
                                    color: Color(0xFF059669),
                                    width: 1.5,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: () {
                                  final next = ctrl.uiStore.activeDockFlyout ==
                                          ActiveDockFlyout.snapping
                                      ? ActiveDockFlyout.none
                                      : ActiveDockFlyout.snapping;
                                  ctrl.uiStore.setActiveDockFlyout(next);
                                },
                                icon: const Icon(
                                  Icons.attractions_outlined,
                                  size: 15,
                                ),
                                label: const Text(
                                  'Привязки',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (MediaQuery.of(context).size.width >= 720)
                        BottomStatusBar(controller: ctrl),
                    ],
                  ),
                ],
              ),
          ),
        );
      },
    );
  }

  static bool _isConstructionTool(EditorTool tool) =>
      tool == EditorTool.addDoor ||
      tool == EditorTool.addWindow ||
      tool == EditorTool.drawRoomBox ||
      tool == EditorTool.splitWall ||
      tool == EditorTool.offsetWall ||
      tool == EditorTool.extendTrimWall ||
      tool == EditorTool.arcWall ||
      tool == EditorTool.addColumn ||
      tool == EditorTool.addShaft ||
      tool == EditorTool.addWallNiche ||
      tool == EditorTool.addCeilingBeam;

  static String _constructionLabel(EditorTool tool) => switch (tool) {
        EditorTool.addDoor => 'Дверь',
        EditorTool.addWindow => 'Окно',
        EditorTool.drawRoomBox => 'Коробка',
        EditorTool.splitWall => 'Разделить',
        EditorTool.offsetWall => 'Смещение',
        EditorTool.extendTrimWall => 'Удл./Обрез.',
        EditorTool.arcWall => 'Дуга',
        EditorTool.addColumn => 'Колонна',
        EditorTool.addShaft => 'Шахта',
        EditorTool.addWallNiche => 'Ниша',
        EditorTool.addCeilingBeam => 'Ригель',
        EditorTool.drawHeatedFloorZone => 'Зона ТП',
        _ => 'Строительство ▾',
      };

  Widget _buildWallHoverToolBtn(
    AppController ctrl,
    bool isDark,
    EditorTool tool,
    IconData icon,
    String label,
  ) {
    final isSel = ctrl.uiStore.selectedTool == tool;
    return MouseRegion(
      onEnter: (_) {
        _hideThicknessTimer?.cancel();
        setState(() => _hoveringWallToolBtn = true);
      },
      onExit: (_) {
        _hoveringWallToolBtn = false;
        _scheduleHideThicknessPopup();
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildToolBtn(ctrl, isDark, tool, icon, label),
          Tooltip(
            message: 'Толщина стены',
            child: InkWell(
              key: const ValueKey('wall_thickness_toggle'),
              onTap: () => ctrl.uiStore
                  .setShowThicknessPopup(!ctrl.uiStore.showThicknessPopup),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                margin: const EdgeInsets.only(right: 2),
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
                decoration: BoxDecoration(
                  color: ctrl.uiStore.showThicknessPopup
                      ? const Color(0xFF0D99FF)
                      : (isSel
                          ? const Color(0xFF0D99FF).withValues(alpha: 0.25)
                          : (isDark
                              ? Colors.white10
                              : const Color(0xFFF1F5F9))),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  Icons.tune_rounded,
                  size: 14,
                  color: ctrl.uiStore.showThicknessPopup
                      ? Colors.white
                      : (isDark ? Colors.white70 : const Color(0xFF334155)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolBtn(
    AppController ctrl,
    bool isDark,
    EditorTool tool,
    IconData icon,
    String label,
  ) {
    final isSel = ctrl.uiStore.selectedTool == tool;
    return InkWell(
      onTap: () => ctrl.uiStore.setSelectedTool(tool),
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.symmetric(horizontal: 1),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
        decoration: BoxDecoration(
          color: isSel
              ? const Color(0xFF0D99FF)
              : (isDark ? Colors.transparent : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 15,
              color: isSel
                  ? Colors.white
                  : (isDark
                      ? const Color(0xFFD4D4D8)
                      : const Color(0xFF334155)),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                color: isSel
                    ? Colors.white
                    : (isDark
                        ? const Color(0xFFD4D4D8)
                        : const Color(0xFF1E293B)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDockFlyoutContainer(AppController ctrl, bool isDark) {
    final active = ctrl.uiStore.activeDockFlyout;
    if (active == ActiveDockFlyout.none || ctrl.uiStore.is3DMode) {
      return const SizedBox.shrink();
    }

    late final Widget content;
    late final Alignment alignment;
    double width = 430;

    switch (active) {
      case ActiveDockFlyout.construction:
        alignment = Alignment.bottomLeft;
        width = 430;
        content = ConstructionFlyout(controller: ctrl);
        break;
      case ActiveDockFlyout.templates:
        alignment = Alignment.bottomLeft;
        width = 480;
        content = TemplatesFlyout(controller: ctrl);
        break;
      case ActiveDockFlyout.textures:
        alignment = Alignment.bottomRight;
        width = 460;
        content = TexturesFlyout(controller: ctrl);
        break;
      case ActiveDockFlyout.furniture:
        alignment = Alignment.bottomCenter;
        width = 460;
        content = FurnitureFlyout(controller: ctrl);
        break;
      case ActiveDockFlyout.electrical:
        alignment = Alignment.bottomCenter;
        width = 470;
        content = ElectricalFlyout(controller: ctrl);
        break;
      case ActiveDockFlyout.engineering:
        alignment = Alignment.bottomCenter;
        width = 460;
        content = EngineeringFlyout(controller: ctrl);
        break;
      case ActiveDockFlyout.snapping:
        alignment = Alignment.bottomRight;
        width = 400;
        content = SnappingFlyout(controller: ctrl);
        break;
      case ActiveDockFlyout.none:
      case ActiveDockFlyout.underlay:
      case ActiveDockFlyout.validation:
        return const SizedBox.shrink();
    }

    final vpSize = ctrl.viewportStore.viewportSize;
    final double screenW =
        vpSize.width > 0 ? vpSize.width : MediaQuery.sizeOf(context).width;
    final double screenH =
        vpSize.height > 0 ? vpSize.height : MediaQuery.sizeOf(context).height;
    final bool isPhone = screenW < 640.0;
    final double effectiveWidth = math.min(width, math.max(240.0, screenW - 16.0));
    final Alignment effectiveAlign =
        isPhone ? Alignment.bottomCenter : alignment;
    final double maxFlyoutHeight =
        math.min(540.0, math.max(240.0, screenH - 150.0));

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      constraints: const BoxConstraints(maxWidth: 900),
      alignment: effectiveAlign,
      child: Container(
        width: effectiveWidth,
        constraints: BoxConstraints(maxHeight: maxFlyoutHeight),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF222226).withValues(alpha: 0.98)
              : Colors.white.withValues(alpha: 0.98),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color:
                isDark ? const Color(0xFF3E3E44) : const Color(0xFFCBD5E1),
            width: 1.2,
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black45,
              blurRadius: 18,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: content,
        ),
      ),
    );
  }
}

class _Bottom3DBar extends StatelessWidget {
  final AppController controller;
  final VoidCallback? onCapturePng2x;

  const _Bottom3DBar({
    required this.controller,
    this.onCapturePng2x,
  });

  String _formatSunHour(double h) {
    final hrs = h.floor().clamp(0, 23);
    final mins = ((h - hrs) * 60).round().clamp(0, 59);
    return '${hrs.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller.docStore,
        controller.uiStore,
        controller.viewportStore,
      ]),
      builder: (context, _) {
        final isDark = controller.uiStore.isDarkTheme;
        final wallViewMode3D = controller.uiStore.wallViewMode3D;
        final doc = controller.docStore.document;
        final wallHeightMeters = doc.wallHeightMeters;
        final isWalk =
            controller.viewportStore.cameraMode3D == CameraMode3D.walkthrough;
        final useWebGl = controller.uiStore.useWebGl3D;

        final isPhone = MediaQuery.sizeOf(context).width < 640.0;
        return Container(
          margin: isPhone
              ? const EdgeInsets.fromLTRB(86, 0, 10, 14)
              : const EdgeInsets.only(left: 168, right: 14, bottom: 14),
          padding: EdgeInsets.symmetric(
            horizontal: isPhone ? 10 : 14,
            vertical: isPhone ? 6 : 8,
          ),
          decoration: BoxDecoration(
            color: (isDark ? const Color(0xFF1E293B) : Colors.white)
                .withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.visibility_outlined,
                    color: Color(0xFF38BDF8),
                    size: 18,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Вид стен:',
                    style: TextStyle(
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                      fontWeight: FontWeight.bold,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
              ChoiceChip(
                label: const Text('Авто (Симс)'),
                selected: wallViewMode3D == WallViewMode3D.cutawaySims,
                onSelected: (_) => controller.uiStore
                    .setWallViewMode3D(WallViewMode3D.cutawaySims),
              ),
              ChoiceChip(
                label: const Text('Все стены'),
                selected: wallViewMode3D == WallViewMode3D.fullWalls,
                onSelected: (_) => controller.uiStore
                    .setWallViewMode3D(WallViewMode3D.fullWalls),
              ),
              ChoiceChip(
                label: const Text('Низкие'),
                selected: wallViewMode3D == WallViewMode3D.lowWalls,
                onSelected: (_) =>
                    controller.uiStore.setWallViewMode3D(WallViewMode3D.lowWalls),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.height, color: Color(0xFF34D399), size: 18),
                  const SizedBox(width: 4),
                  SizedBox(
                    width: 110,
                    child: Slider(
                      value: wallHeightMeters.clamp(0.2, 4.5),
                      min: 0.2,
                      max: 4.5,
                      divisions: 43,
                      activeColor: const Color(0xFF34D399),
                      label: '${wallHeightMeters.toStringAsFixed(2)} м',
                      onChanged: (v) {
                        controller.docStore.execute(UpdateWallHeightCommand(v));
                      },
                    ),
                  ),
                  Text(
                    '${wallHeightMeters.toStringAsFixed(2)} м',
                    style: const TextStyle(
                      color: Color(0xFF059669),
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
              ChoiceChip(
                key: const ValueKey('walkthrough_toggle_chip'),
                avatar: Icon(
                  Icons.directions_walk_rounded,
                  size: 16,
                  color: isWalk ? Colors.white : const Color(0xFF38BDF8),
                ),
                label: const Text(
                  'Прогулка (1-е лицо)',
                  style: TextStyle(fontSize: 11.5),
                ),
                selected: isWalk,
                onSelected: (_) =>
                    controller.viewportStore.toggleWalkthroughMode(doc),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.wb_sunny_outlined,
                    color: Color(0xFFFBBF24),
                    size: 17,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Время суток: ${_formatSunHour(doc.sunTimeHours)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    child: Slider(
                      key: const ValueKey('sun_time_slider'),
                      value: doc.sunTimeHours.clamp(7.0, 22.0),
                      min: 7.0,
                      max: 22.0,
                      divisions: 30,
                      activeColor: const Color(0xFFFBBF24),
                      label: _formatSunHour(doc.sunTimeHours),
                      onChanged: (v) {
                        controller.docStore.execute(
                          UpdateSunSettingsCommand(
                            sunTimeHours: v,
                            mergeKey: 'sun_time',
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              OutlinedButton.icon(
                key: const ValueKey('moodboard_open_btn'),
                onPressed: () => showMoodboardDialog(context, controller),
                icon: const Icon(Icons.palette_outlined, size: 16),
                label: const Text('Палитра', style: TextStyle(fontSize: 11.5)),
              ),
              OutlinedButton.icon(
                key: const ValueKey('add_bookmark_btn'),
                onPressed: () {
                  final bm = controller.viewportStore.createBookmarkSnapshot(
                    'Ракурс ${doc.cameraBookmarks.length + 1}',
                  );
                  controller.docStore.execute(
                    ManageCameraBookmarkCommand.add(bm),
                  );
                  showFloatingSnackBar(context, 'Сохранён ракурс «${bm.name}»');
                },
                icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                label: const Text('+ Ракурс', style: TextStyle(fontSize: 11.5)),
              ),
              for (final bm in doc.cameraBookmarks)
                InputChip(
                  label: Text(bm.name, style: const TextStyle(fontSize: 11)),
                  onPressed: () =>
                      controller.viewportStore.applyCameraBookmark(bm),
                  onDeleted: () => controller.docStore.execute(
                    ManageCameraBookmarkCommand.remove(bm.id),
                  ),
                ),
              if (onCapturePng2x != null)
                OutlinedButton.icon(
                  key: const ValueKey('snapshot_png_2x_btn'),
                  onPressed: onCapturePng2x,
                  icon: const Icon(Icons.camera_alt_outlined, size: 16),
                  label: const Text('PNG 2×', style: TextStyle(fontSize: 11.5)),
                ),
              ChoiceChip(
                key: const ValueKey('webgl_bridge_toggle_chip'),
                label: Text(
                  useWebGl ? 'WebGL Three.js' : 'Native 3D',
                  style: const TextStyle(fontSize: 11),
                ),
                selected: useWebGl,
                onSelected: (v) => controller.uiStore.setUseWebGl3D(v),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                  side: BorderSide(
                    color: isDark ? Colors.white38 : const Color(0xFFCBD5E1),
                  ),
                ),
                onPressed: () => controller.viewportStore.reset3DCamera(),
                icon: const Icon(Icons.center_focus_strong, size: 16),
                label: const Text('Сбросить ракурс'),
              ),
            ],
          ),
        );
      },
    );
  }
}
