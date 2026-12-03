import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyRepeatEvent, LogicalKeyboardKey;

import '../../app/app_controller.dart';
import '../../app/selection_store.dart';
import '../../app/ui_chrome_store.dart';
import '../../core/geometry/vec2.dart';
import '../../domain/commands/document_commands.dart';
import '../../domain/commands/object_commands.dart';
import '../../domain/commands/opening_commands.dart';
import '../../domain/commands/wall_commands.dart';
import '../../domain/commands/zone_commands.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/interior_object.dart';
import '../../domain/presets/furniture_presets.dart';
import '../templates/apartment_templates.dart';
import 'dialogs/kitchen_configurator_dialog.dart';
import 'dialogs/laser_tape_wizard_dialog.dart';
import 'dialogs/moodboard_dialog.dart';
import 'dialogs/snapshots_dialog.dart';
import 'utils/cad_ui_helpers.dart';

const List<ElectricalPreset> _kPaletteElectricalPresets = [
  (type: ElectricalType.socket, subType: 'socket_single', name: 'Розетка 220В', defaultHeightMm: 300.0),
  (type: ElectricalType.socket, subType: 'socket_double', name: 'Розетка двойная', defaultHeightMm: 300.0),
  (type: ElectricalType.socket, subType: 'socket_ip44', name: 'Розетка IP44 (влагозащищённая)', defaultHeightMm: 1100.0),
  (type: ElectricalType.switchItem, subType: 'switch_1', name: 'Выключатель 1-клавишный', defaultHeightMm: 900.0),
  (type: ElectricalType.switchItem, subType: 'switch_2', name: 'Выключатель 2-клавишный', defaultHeightMm: 900.0),
  (type: ElectricalType.light, subType: 'spot', name: 'Точечный светильник', defaultHeightMm: 2700.0),
  (type: ElectricalType.light, subType: 'chandelier', name: 'Люстра потолочная', defaultHeightMm: 2700.0),
];

class _PaletteAction {
  final String category;
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onRun;

  const _PaletteAction({
    required this.category,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onRun,
  });
}

Future<void> showCommandPaletteDialog(
  BuildContext context,
  AppController controller, {
  required VoidCallback onToggle3DMode,
  required VoidCallback onOpenTileStudio,
  required VoidCallback onExportPdf,
  required VoidCallback onExportDxf,
  required VoidCallback onExportSvg,
  required VoidCallback onExportCsv,
  VoidCallback? onExportHtml,
  VoidCallback? onCapturePng2x,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _CommandPaletteDialog(
      controller: controller,
      parentContext: context,
      onToggle3DMode: onToggle3DMode,
      onOpenTileStudio: onOpenTileStudio,
      onExportPdf: onExportPdf,
      onExportDxf: onExportDxf,
      onExportSvg: onExportSvg,
      onExportCsv: onExportCsv,
      onExportHtml: onExportHtml,
      onCapturePng2x: onCapturePng2x,
    ),
  );
}

class _CommandPaletteDialog extends StatefulWidget {
  final AppController controller;
  final BuildContext parentContext;
  final VoidCallback onToggle3DMode;
  final VoidCallback onOpenTileStudio;
  final VoidCallback onExportPdf;
  final VoidCallback onExportDxf;
  final VoidCallback onExportSvg;
  final VoidCallback onExportCsv;
  final VoidCallback? onExportHtml;
  final VoidCallback? onCapturePng2x;

  const _CommandPaletteDialog({
    required this.controller,
    required this.parentContext,
    required this.onToggle3DMode,
    required this.onOpenTileStudio,
    required this.onExportPdf,
    required this.onExportDxf,
    required this.onExportSvg,
    required this.onExportCsv,
    this.onExportHtml,
    this.onCapturePng2x,
  });

  @override
  State<_CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends State<_CommandPaletteDialog> {
  final TextEditingController _queryCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final FocusNode _paletteFocusNode = FocusNode();
  int _activeIndex = 0;

  @override
  void dispose() {
    _queryCtrl.dispose();
    _focusNode.dispose();
    _paletteFocusNode.dispose();
    super.dispose();
  }

  List<_PaletteAction> _buildAllActions() {
    final c = widget.controller;
    final ui = c.uiStore;
    final doc = c.docStore.document;
    final sel = c.selectionStore;
    final actions = <_PaletteAction>[];

    void setTool(EditorTool tool) {
      if (ui.is3DMode) widget.onToggle3DMode();
      ui.setSelectedTool(tool);
    }

    // 1. Tools & Wizards
    actions.addAll([
      _PaletteAction(
        category: 'Инструменты',
        title: 'Обзор и выделение (1)',
        subtitle: 'Перемещение, выделение рамкой',
        icon: Icons.near_me_outlined,
        onRun: () => setTool(EditorTool.overview),
      ),
      _PaletteAction(
        category: 'Инструменты',
        title: 'Стена (2)',
        subtitle: 'Черчение стен с привязкой и вводом длины',
        icon: Icons.edit_road,
        onRun: () => setTool(EditorTool.drawWall),
      ),
      _PaletteAction(
        category: 'Инструменты',
        title: 'Коробка комнаты в свету (3)',
        subtitle: 'Прямоугольная комната по внутренним размерам',
        icon: Icons.crop_square_rounded,
        onRun: () => setTool(EditorTool.drawRoomBox),
      ),
      _PaletteAction(
        category: 'Инструменты',
        title: 'Размерная линия (4)',
        subtitle: 'Выносной размер на плане',
        icon: Icons.straighten_rounded,
        onRun: () => setTool(EditorTool.drawDimension),
      ),
      _PaletteAction(
        category: 'Инструменты',
        title: 'Разделить стену (Split)',
        subtitle: 'Топологическое разделение стены с переносом проёмов',
        icon: Icons.content_cut_rounded,
        onRun: () => setTool(EditorTool.splitWall),
      ),
      _PaletteAction(
        category: 'Инструменты',
        title: 'Параллельное смещение стены (Offset)',
        subtitle: 'Создать параллельную стену со смещением',
        icon: Icons.alt_route_rounded,
        onRun: () => setTool(EditorTool.offsetWall),
      ),
      _PaletteAction(
        category: 'Инструменты',
        title: 'Удлинить / Обрезать стену (Extend / Trim)',
        subtitle: 'Довести или обрезать до ближайшего пересечения',
        icon: Icons.compare_arrows_rounded,
        onRun: () => setTool(EditorTool.extendTrimWall),
      ),
      _PaletteAction(
        category: 'Инструменты',
        title: 'Скругление / Эркер стены (Arc)',
        subtitle: 'Преобразовать стену в дугу или обратно',
        icon: Icons.rounded_corner_rounded,
        onRun: () => setTool(EditorTool.arcWall),
      ),
      _PaletteAction(
        category: 'Конструктив',
        title: 'Колонна / Пилон (400×400)',
        subtitle: 'Вычитается из площади пола и плитки',
        icon: Icons.view_column_rounded,
        onRun: () => setTool(EditorTool.addColumn),
      ),
      _PaletteAction(
        category: 'Конструктив',
        title: 'Вентшахта / Короб БТИ (800×500)',
        subtitle: 'Вычитается из площади, добавляет наружные грани плитки',
        icon: Icons.air_rounded,
        onRun: () => setTool(EditorTool.addShaft),
      ),
      _PaletteAction(
        category: 'Конструктив',
        title: 'Ниша в стене',
        subtitle: 'Углубление в стене для шкафа или душа',
        icon: Icons.weekend_outlined,
        onRun: () => setTool(EditorTool.addWallNiche),
      ),
      _PaletteAction(
        category: 'Конструктив',
        title: 'Балка / Ригель потолочный',
        subtitle: 'Пунктирная балка на плане и в 3D',
        icon: Icons.horizontal_rule_rounded,
        onRun: () => setTool(EditorTool.addCeilingBeam),
      ),
      _PaletteAction(
        category: 'Мастера',
        title: 'Лазерный обмер (рулетка по часовой)',
        subtitle: 'Последовательный ввод стен с расчётом невязки',
        icon: Icons.architecture_rounded,
        onRun: () {
          showLaserTapeWizardDialog(widget.parentContext, c);
        },
      ),
      _PaletteAction(
        category: 'Подложка БТИ',
        title: 'Загрузить фото / план БТИ',
        subtitle: 'Подложка PNG/JPG с калибровкой масштаба',
        icon: Icons.image_search_outlined,
        onRun: () async {
          await c.pickAndSetUnderlayImage();
          ui.toggleUnderlayFlyout();
        },
      ),
      _PaletteAction(
        category: 'Подложка БТИ',
        title: 'Настройки и калибровка подложки БТИ',
        subtitle: 'Прозрачность, поворот, Ч/Б контраст, 2 точки',
        icon: Icons.tune_rounded,
        onRun: () => ui.toggleUnderlayFlyout(),
      ),
      _PaletteAction(
        category: 'Проверка',
        title: 'Проверка эргономики и коллизий',
        subtitle: 'Двери, узкие проходы, мокрые зоны ПУЭ',
        icon: Icons.verified_user_outlined,
        onRun: () => ui.toggleValidationFlyout(),
      ),
      _PaletteAction(
        category: 'Вид и сервис',
        title: 'Раскладка плитки и калькулятор',
        subtitle: 'Открыть Tile Studio 2.0',
        icon: Icons.grid_view_rounded,
        onRun: widget.onOpenTileStudio,
      ),
      _PaletteAction(
        category: 'Вид и сервис',
        title: 'Переключить 2D / 3D (Space)',
        subtitle: 'Изометрический 3D вид',
        icon: Icons.view_in_ar_rounded,
        onRun: widget.onToggle3DMode,
      ),
      _PaletteAction(
        category: 'Вид и сервис',
        title: 'Вписать чертёж в экран',
        subtitle: 'Автоматический зум и центровка',
        icon: Icons.fit_screen_rounded,
        onRun: () => c.fitPlanToScreen(),
      ),
      _PaletteAction(
        category: 'Экспорт',
        title: 'Экспорт ГОСТ PDF (альбом)',
        subtitle: 'Многостраничный чертёж ГОСТ 21.1101',
        icon: Icons.picture_as_pdf_outlined,
        onRun: widget.onExportPdf,
      ),
      _PaletteAction(
        category: 'Экспорт',
        title: 'Экспорт AutoCAD DXF (.dxf)',
        subtitle: 'Слои A-WALL, A-DOOR, A-AREA в мм',
        icon: Icons.architecture_outlined,
        onRun: widget.onExportDxf,
      ),
      _PaletteAction(
        category: 'Экспорт',
        title: 'Экспорт векторный SVG (.svg)',
        subtitle: 'Масштабируемая векторная графика',
        icon: Icons.polyline_outlined,
        onRun: widget.onExportSvg,
      ),
      _PaletteAction(
        category: 'Экспорт',
        title: 'Экспорт сметы в Excel CSV (.csv)',
        subtitle: 'UTF-8 BOM таблица материалов и бюджетов',
        icon: Icons.table_view_outlined,
        onRun: widget.onExportCsv,
      ),
      _PaletteAction(
        category: 'Инструменты',
        title: 'Инженерка (ВК / Тёплый пол / ОВиК)',
        subtitle: 'Открыть панель инженерных сетей',
        icon: Icons.plumbing_rounded,
        onRun: () {
          if (ui.is3DMode) widget.onToggle3DMode();
          ui.setActiveDockFlyout(ActiveDockFlyout.engineering);
        },
      ),
      _PaletteAction(
        category: 'Мастера',
        title: 'Умная кухня (конструктор)',
        subtitle: 'Линейная / L / U планировка, рабочий треугольник, розетки',
        icon: Icons.kitchen_outlined,
        onRun: () => showKitchenConfiguratorDialog(widget.parentContext, c),
      ),
      _PaletteAction(
        category: 'Дизайн и 3D',
        title: 'Палитра стилей (Moodboards)',
        subtitle: 'Сканди, Лофт, Джапанди, Неоклассика в 1 клик',
        icon: Icons.palette_outlined,
        onRun: () => showMoodboardDialog(widget.parentContext, c),
      ),
      _PaletteAction(
        category: 'Мастера',
        title: 'Варианты планировки (Snapshots)',
        subtitle: 'Сравнение площади, бюджета, хранения и коллизий',
        icon: Icons.compare_arrows_rounded,
        onRun: () => showSnapshotsDialog(widget.parentContext, c),
      ),
      _PaletteAction(
        category: 'Дизайн и 3D',
        title: '3D Прогулка (1-е лицо)',
        subtitle: 'Виртуальный тур WASD / джойстик с проходом в двери',
        icon: Icons.directions_walk_rounded,
        onRun: () {
          if (!ui.is3DMode) widget.onToggle3DMode();
          c.viewportStore.enterWalkthrough(c.docStore.document);
        },
      ),
      if (widget.onCapturePng2x != null)
        _PaletteAction(
          category: 'Экспорт',
          title: 'Снимок 3D в PNG (2×)',
          subtitle: 'Рендер 3D вида в высоком разрешении',
          icon: Icons.camera_alt_outlined,
          onRun: widget.onCapturePng2x!,
        ),
      if (widget.onExportHtml != null)
        _PaletteAction(
          category: 'Экспорт',
          title: 'Экспорт интерактивного HTML 2D/3D просмотрщика',
          subtitle: 'Автономный файл для клиента с комментариями',
          icon: Icons.public_rounded,
          onRun: widget.onExportHtml!,
        ),
    ]);

    // 2. Templates
    for (final spec in kApartmentTemplates) {
      actions.add(
        _PaletteAction(
          category: 'Шаблоны',
          title: 'Шаблон: ${spec.title}',
          subtitle: spec.desc,
          icon: Icons.dashboard_outlined,
          onRun: () => applyTemplateWithConfirm(widget.parentContext, c, spec),
        ),
      );
    }

    // 3. Furniture presets (built-in)
    for (final f in kBuiltInFurniturePresets) {
      actions.add(
        _PaletteAction(
          category: 'Мебель',
          title: f.name,
          subtitle:
              '${f.category} • ${f.widthM.toStringAsFixed(2)}×${f.depthM.toStringAsFixed(2)} м',
          icon: Icons.chair_outlined,
          onRun: () {
            final vp = c.viewportStore;
            final centerWorld = vp.viewportSize.width > 50
                ? vp.screenToWorld(
                    Offset(vp.viewportSize.width / 2, vp.viewportSize.height / 2),
                  )
                : const Offset(400, 300);
            final obj = InteriorObject(
              category: f.category,
              name: f.name,
              position: Vec2(centerWorld.dx, centerWorld.dy),
              widthMeters: f.widthM,
              depthMeters: f.depthM,
              heightMeters: f.heightM,
            );
            c.docStore.execute(AddObjectCommand(obj));
            sel.selectSingle(SelectionEntityType.interiorObject, obj.id);
          },
        ),
      );
    }

    // 4. Electrical presets
    for (final ep in _kPaletteElectricalPresets) {
      actions.add(
        _PaletteAction(
          category: 'Электрика',
          title: ep.name,
          subtitle: 'h = ${ep.defaultHeightMm.round()} мм',
          icon: Icons.electrical_services_rounded,
          onRun: () {
            ui.setSelectedTool(EditorTool.overview);
            ui.setPendingElectricalPreset(ep);
          },
        ),
      );
    }

    // 5. All 62 Textures
    for (final tex in c.assetCatalog.textures) {
      actions.add(
        _PaletteAction(
          category: 'Текстуры (${tex.category})',
          title: tex.name,
          subtitle: 'Применить к выделению или всем полам',
          icon: Icons.texture_rounded,
          onRun: () {
            final primaryObj = sel.resolvePrimaryObject(doc);
            final primaryWall = sel.resolvePrimaryWall(doc);
            final primaryOp = sel.resolvePrimaryOpening(doc);
            final editZone = sel.resolveEditingBoundaryZone(doc);

            if (primaryObj != null) {
              c.docStore.execute(
                UpdateObjectCommand(
                  objectId: primaryObj.id,
                  textureId: tex.id,
                  updateTextureId: true,
                ),
              );
            } else if (primaryWall != null) {
              final side = sel.selectedWallSide ?? 1;
              c.docStore.execute(
                UpdateWallPropertiesCommand(
                  wallId: primaryWall.id,
                  textureSideA: side >= 0 ? tex.id : null,
                  updateTextureSideA: side >= 0,
                  textureSideB: side < 0 ? tex.id : null,
                  updateTextureSideB: side < 0,
                ),
              );
            } else if (primaryOp != null) {
              c.docStore.execute(
                UpdateOpeningCommand(
                  openingId: primaryOp.id,
                  textureId: tex.id,
                  updateTextureId: true,
                ),
              );
            } else if (editZone != null) {
              c.docStore.execute(
                UpdateZoneCommand(
                  zoneId: editZone.id,
                  textureId: tex.id,
                  updateTextureId: true,
                ),
              );
            } else if (doc.zones.isNotEmpty) {
              final before = doc.clone();
              for (final z in doc.zones) {
                z.textureId = tex.id;
              }
              c.docStore.execute(
                SnapshotCommand(
                  before: before,
                  after: doc.clone(),
                  description: 'Применить текстуру ко всем зонам',
                ),
              );
            } else {
              showFloatingSnackBar(
                widget.parentContext,
                'Выделите стену, мебель или создайте комнату для текстуры',
              );
            }
            c.preloadAssetsForDocument(c.docStore.document);
          },
        ),
      );
    }

    return actions;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.controller.uiStore.isDarkTheme;
    final allActions = _buildAllActions();
    final q = _queryCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? allActions
        : allActions
            .where(
              (a) =>
                  a.title.toLowerCase().contains(q) ||
                  a.category.toLowerCase().contains(q) ||
                  a.subtitle.toLowerCase().contains(q),
            )
            .toList();

    if (_activeIndex >= filtered.length) {
      _activeIndex = filtered.isEmpty ? 0 : filtered.length - 1;
    }

    void runAction(_PaletteAction action) {
      Navigator.of(context).pop();
      action.onRun();
    }

    return Dialog(
      insetPadding: adaptiveDialogInsetPadding(context),
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: KeyboardListener(
        focusNode: _paletteFocusNode,
        onKeyEvent: (ev) {
          if (ev is! KeyDownEvent && ev is! KeyRepeatEvent) return;
          if (ev.logicalKey == LogicalKeyboardKey.arrowDown &&
              filtered.isNotEmpty) {
            setState(() {
              _activeIndex = (_activeIndex + 1) % filtered.length;
            });
          } else if (ev.logicalKey == LogicalKeyboardKey.arrowUp &&
              filtered.isNotEmpty) {
            setState(() {
              _activeIndex =
                  (_activeIndex - 1 + filtered.length) % filtered.length;
            });
          }
        },
        child: SizedBox(
          width: adaptiveDialogWidth(context, 560),
          height: math.min(460.0, MediaQuery.sizeOf(context).height * 0.72),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                child: TextField(
                  key: const ValueKey('command_palette_input'),
                  controller: _queryCtrl,
                  focusNode: _focusNode,
                  autofocus: true,
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    fontSize: 14,
                  ),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: Color(0xFF0D99FF),
                    ),
                    hintText:
                        'Поиск инструментов, текстур, мебели, команд (Ctrl+K)...',
                    hintStyle: TextStyle(
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                      fontSize: 13,
                    ),
                    filled: true,
                    fillColor: isDark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF1F5F9),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  onChanged: (_) => setState(() => _activeIndex = 0),
                  onSubmitted: (_) {
                    if (filtered.isNotEmpty) {
                      runAction(filtered[_activeIndex]);
                    }
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Найдено: ${filtered.length}',
                      style: TextStyle(
                        fontSize: 11,
                        color:
                            isDark ? Colors.white54 : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '↑↓ навигация • Enter выполнить • Esc закрыть',
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: isDark
                              ? Colors.white38
                              : const Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          'Ничего не найдено по запросу «${_queryCtrl.text}»',
                          style: TextStyle(
                            color: isDark ? Colors.white54 : Colors.black54,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        itemCount: filtered.length,
                        itemBuilder: (ctx, i) {
                          final a = filtered[i];
                          final active = i == _activeIndex;
                          return ListTile(
                            dense: true,
                            selected: active,
                            selectedTileColor: const Color(0xFF0D99FF)
                                .withValues(alpha: 0.16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            leading: Icon(
                              a.icon,
                              size: 19,
                              color: active
                                  ? const Color(0xFF0D99FF)
                                  : (isDark
                                      ? Colors.white70
                                      : const Color(0xFF334155)),
                            ),
                            title: Text(
                              a.title,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                            ),
                            subtitle: Text(
                              '${a.category} • ${a.subtitle}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark
                                    ? Colors.white54
                                    : const Color(0xFF64748B),
                              ),
                            ),
                            onTap: () => runAction(a),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
