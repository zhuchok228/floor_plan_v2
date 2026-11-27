import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../app/floor_plan_app.dart';
import '../../../domain/models/editor_enums.dart';
import '../../../platform/platform_adapter.dart';
import '../../../services/export/dxf_exporter.dart';
import '../../../services/export/html_viewer_exporter.dart';
import '../../../services/export/pdf_exporter.dart';
import '../../../services/export/svg_exporter.dart';
import 'dialogs/kitchen_configurator_dialog.dart';
import 'dialogs/snapshots_dialog.dart';
import 'utils/cad_ui_helpers.dart';

class TopToolbar extends StatelessWidget {
  final AppController controller;
  final VoidCallback onOpenTileStudio;
  final VoidCallback? onOpenCommandPalette;

  const TopToolbar({
    super.key,
    required this.controller,
    required this.onOpenTileStudio,
    this.onOpenCommandPalette,
  });

  Future<void> _exportJson(BuildContext context) async {
    final status = await controller.exportJsonFile();
    if (status != null && context.mounted) {
      showFloatingSnackBar(context, status);
    }
  }

  Future<void> _importJson(BuildContext context) async {
    final ok = await controller.importJsonFile();
    if (!context.mounted) return;
    if (ok) {
      showFloatingSnackBar(context, 'Проект успешно загружен!');
    } else {
      showFloatingSnackBar(
        context,
        'Ошибка загрузки: некорректный файл проекта JSON',
        isError: true,
      );
    }
  }

  Future<void> _exportPdf(BuildContext context) async {
    final labels = <String, String>{
      for (final t in controller.assetCatalog.textures)
        t.id: '${t.category}: ${t.name}',
    };
    final bytes = await PdfExporter.exportProjectAlbumPdf(
      controller.docStore.document,
      textureLabels: labels,
    );
    final status = await PlatformAdapter.downloadBytes(
      bytes,
      'Plan_Kvartiry_PRO.pdf',
      'application/pdf',
    );
    if (status != null && context.mounted) {
      showFloatingSnackBar(context, status);
    }
  }

  Future<void> _exportDxf(BuildContext context) async {
    final bytes = DxfExporter.exportBytes(controller.docStore.document);
    final status = await PlatformAdapter.downloadBytes(
      bytes,
      'floor_plan.dxf',
      'application/dxf',
    );
    if (status != null && context.mounted) {
      showFloatingSnackBar(context, status);
    }
  }

  Future<void> _exportSvg(BuildContext context) async {
    final bytes = SvgExporter.exportPlanBytes(controller.docStore.document);
    final status = await PlatformAdapter.downloadBytes(
      bytes,
      'floor_plan.svg',
      'image/svg+xml',
    );
    if (status != null && context.mounted) {
      showFloatingSnackBar(context, status);
    }
  }

  Future<void> _exportHtmlViewer(BuildContext context) async {
    final html = HtmlViewerExporter.exportHtml(controller.docStore.document);
    final status = await PlatformAdapter.openOrDownloadHtml(
      'Plan_Client_Viewer.html',
      html,
    );
    if (status != null && context.mounted) {
      showFloatingSnackBar(context, status);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller.docStore, controller.uiStore]),
      builder: (context, _) {
        final isDark = controller.uiStore.isDarkTheme;
        final is3DMode = controller.uiStore.is3DMode;
        final showGrid = controller.uiStore.showGrid;
        final showFilterFlyout = controller.uiStore.showFilterFlyout;
        final showSettingsFlyout = controller.uiStore.showSettingsFlyout;
        final layers = controller.docStore.document.layerSettings;
        final history = controller.docStore.history;

        final isMobile = MediaQuery.of(context).size.width < 720;

        return Align(
          alignment: Alignment.topCenter,
          child: SafeArea(
            child: Container(
              margin: EdgeInsets.only(
                left: isMobile ? 10 : 240,
                right: isMobile ? 10 : 14,
                top: isMobile ? 6 : 10,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF2C2C2E).withValues(alpha: 0.96)
                    : Colors.white.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF3E3E42)
                      : const Color(0xFFE2E8F0),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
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
                    // Undo
                    Container(
                      height: 32,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: BoxDecoration(
                        color: !history.canUndo
                            ? (isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : const Color(0xFFF8FAFC))
                            : (isDark
                                ? const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.25)
                                : const Color(0xFFFEF3C7)),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: !history.canUndo
                              ? (isDark
                                  ? Colors.white10
                                  : const Color(0xFFE2E8F0))
                              : (isDark
                                  ? const Color(0xFFFBBF24)
                                      .withValues(alpha: 0.8)
                                  : const Color(0xFFF59E0B)),
                          width: 1.1,
                        ),
                      ),
                      child: IconButton(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        tooltip: 'Отменить действие (Ctrl+Z)',
                        icon: Icon(
                          Icons.undo_rounded,
                          size: 19,
                          color: !history.canUndo
                              ? (isDark
                                  ? Colors.white24
                                  : const Color(0xFFCBD5E1))
                              : (isDark
                                  ? const Color(0xFFFBBF24)
                                  : const Color(0xFFB45309)),
                        ),
                        onPressed:
                            !history.canUndo ? null : () => controller.undo(),
                      ),
                    ),
                    // Redo
                    Container(
                      height: 32,
                      decoration: BoxDecoration(
                        color: !history.canRedo
                            ? (isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : const Color(0xFFF8FAFC))
                            : (isDark
                                ? const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.25)
                                : const Color(0xFFFEF3C7)),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: !history.canRedo
                              ? (isDark
                                  ? Colors.white10
                                  : const Color(0xFFE2E8F0))
                              : (isDark
                                  ? const Color(0xFFFBBF24)
                                      .withValues(alpha: 0.8)
                                  : const Color(0xFFF59E0B)),
                          width: 1.1,
                        ),
                      ),
                      child: IconButton(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        tooltip: 'Повторить действие (Ctrl+Y)',
                        icon: Icon(
                          Icons.redo_rounded,
                          size: 19,
                          color: !history.canRedo
                              ? (isDark
                                  ? Colors.white24
                                  : const Color(0xFFCBD5E1))
                              : (isDark
                                  ? const Color(0xFFFBBF24)
                                  : const Color(0xFFB45309)),
                        ),
                        onPressed:
                            !history.canRedo ? null : () => controller.redo(),
                      ),
                    ),
                    _divider(isDark),
                    if (isMobile)
                      PopupMenuButton<String>(
                        tooltip: 'Проект (сохранить, открыть, экспорт)',
                        icon: Icon(
                          Icons.save_outlined,
                          color: isDark ? Colors.cyanAccent : const Color(0xFF0284C7),
                          size: 19,
                        ),
                        onSelected: (val) {
                          switch (val) {
                            case 'save_json':
                              _exportJson(context);
                              break;
                            case 'open_json':
                              _importJson(context);
                              break;
                            case 'export_pdf':
                              _exportPdf(context);
                              break;
                            case 'export_dxf':
                              _exportDxf(context);
                              break;
                            case 'export_svg':
                              _exportSvg(context);
                              break;
                            case 'export_html':
                              _exportHtmlViewer(context);
                              break;
                          }
                        },
                        itemBuilder: (ctx) => [
                          const PopupMenuItem(
                            value: 'save_json',
                            child: Row(
                              children: [
                                Icon(Icons.save_outlined, size: 18, color: Color(0xFF0284C7)),
                                SizedBox(width: 10),
                                Text('Сохранить проект (.json)'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'open_json',
                            child: Row(
                              children: [
                                Icon(Icons.folder_open_outlined, size: 18, color: Color(0xFFD97706)),
                                SizedBox(width: 10),
                                Text('Импортировать из файла'),
                              ],
                            ),
                          ),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                            value: 'export_pdf',
                            child: Row(
                              children: [
                                Icon(Icons.picture_as_pdf_outlined, size: 18, color: Color(0xFF2563EB)),
                                SizedBox(width: 10),
                                Text('Экспорт в PDF альбом (ГОСТ)'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'export_dxf',
                            child: Row(
                              children: [
                                Icon(Icons.architecture_outlined, size: 18, color: Color(0xFF15803D)),
                                SizedBox(width: 10),
                                Text('Экспорт в AutoCAD (.dxf)'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'export_svg',
                            child: Row(
                              children: [
                                Icon(Icons.polyline_outlined, size: 18, color: Color(0xFF7C3AED)),
                                SizedBox(width: 10),
                                Text('Экспорт в векторный SVG'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'export_html',
                            child: Row(
                              children: [
                                Icon(Icons.public_rounded, size: 18, color: Color(0xFF0D9488)),
                                SizedBox(width: 10),
                                Text('Интерактивный HTML 2D/3D'),
                              ],
                            ),
                          ),
                        ],
                      )
                    else ...[
                      IconButton(
                        tooltip: 'Сохранить проект в файл (.json)',
                        icon: Icon(
                          Icons.save_outlined,
                          color: isDark
                              ? Colors.cyanAccent
                              : const Color(0xFF0284C7),
                          size: 19,
                        ),
                        onPressed: () => _exportJson(context),
                      ),
                      IconButton(
                        tooltip: 'Загрузить проект из файла (.json)',
                        icon: Icon(
                          Icons.folder_open_outlined,
                          color: isDark
                              ? Colors.amberAccent
                              : const Color(0xFFD97706),
                          size: 19,
                        ),
                        onPressed: () => _importJson(context),
                      ),
                      IconButton(
                        tooltip: 'Экспорт проекта в векторный PDF',
                        icon: Icon(
                          Icons.picture_as_pdf_outlined,
                          color: isDark
                              ? Colors.lightBlueAccent
                              : const Color(0xFF2563EB),
                          size: 19,
                        ),
                        onPressed: () => _exportPdf(context),
                      ),
                      IconButton(
                        tooltip: 'Экспорт в AutoCAD DXF (.dxf)',
                        icon: Icon(
                          Icons.architecture_outlined,
                          color: isDark
                              ? Colors.greenAccent
                              : const Color(0xFF15803D),
                          size: 19,
                        ),
                        onPressed: () => _exportDxf(context),
                      ),
                      IconButton(
                        tooltip: 'Экспорт в векторный SVG (.svg)',
                        icon: Icon(
                          Icons.polyline_outlined,
                          color: isDark
                              ? Colors.purpleAccent
                              : const Color(0xFF7C3AED),
                          size: 19,
                        ),
                        onPressed: () => _exportSvg(context),
                      ),
                      IconButton(
                        key: const ValueKey('export_html_viewer_btn'),
                        tooltip: 'Интерактивный HTML 2D/3D просмотрщик',
                        icon: Icon(
                          Icons.public_rounded,
                          color: isDark
                              ? Colors.tealAccent
                              : const Color(0xFF0D9488),
                          size: 19,
                        ),
                        onPressed: () => _exportHtmlViewer(context),
                      ),
                    ],
                    if (!is3DMode) ...[
                      IconButton(
                        tooltip: 'Умная раскладка плитки и калькулятор',
                        icon: Icon(
                          Icons.grid_view_rounded,
                          color: isDark
                              ? Colors.tealAccent
                              : const Color(0xFF0D9488),
                          size: 19,
                        ),
                        onPressed: onOpenTileStudio,
                      ),
                      IconButton(
                        key: const ValueKey('toolbar_kitchen_btn'),
                        tooltip: 'Умный конструктор кухни',
                        icon: Icon(
                          Icons.kitchen_outlined,
                          color: isDark
                              ? Colors.orangeAccent
                              : const Color(0xFFEA580C),
                          size: 19,
                        ),
                        onPressed: () =>
                            showKitchenConfiguratorDialog(context, controller),
                      ),
                      IconButton(
                        key: const ValueKey('toolbar_snapshots_btn'),
                        tooltip: 'Варианты планировки (Snapshots)',
                        icon: Icon(
                          Icons.compare_arrows_rounded,
                          color: isDark
                              ? Colors.lightBlueAccent
                              : const Color(0xFF0284C7),
                          size: 19,
                        ),
                        onPressed: () =>
                            showSnapshotsDialog(context, controller),
                      ),
                    ],
                    _divider(isDark),
                    IconButton(
                      tooltip: 'Вписать весь чертёж в экран',
                      icon: Icon(
                        Icons.fit_screen_rounded,
                        color: isDark
                            ? Colors.lightGreenAccent
                            : const Color(0xFF16A34A),
                        size: 19,
                      ),
                      onPressed: () => controller.fitPlanToScreen(),
                    ),
                    if (!is3DMode)
                      IconButton(
                        tooltip: showGrid
                            ? 'Сетка включена (клик — скрыть)'
                            : 'Сетка скрыта (клик — показать)',
                        icon: Icon(
                          Icons.grid_on_rounded,
                          color: showGrid
                              ? (isDark
                                  ? Colors.cyanAccent
                                  : const Color(0xFF0284C7))
                              : (isDark
                                  ? Colors.white38
                                  : const Color(0xFF94A3B8)),
                          size: 19,
                        ),
                        onPressed: () => controller.toggleGrid(),
                      ),
                    if (!isMobile)
                      IconButton(
                        tooltip: isDark
                            ? 'Переключить на светлую тему'
                            : 'Переключить на темную тему (Figma)',
                        icon: Icon(
                          isDark
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          color: isDark
                              ? Colors.amberAccent
                              : const Color(0xFF4F46E5),
                          size: 19,
                        ),
                        onPressed: () =>
                            controller.uiStore.toggleDarkTheme(isDarkThemeNotifier),
                      ),
                    if (!is3DMode) ...[
                      IconButton(
                        tooltip: controller.uiStore.showClearanceRadar
                            ? 'Радар эргономики ВКЛ (проходы к стенам)'
                            : 'Радар эргономики ВЫКЛ (клик — включить светофор отступов)',
                        icon: Icon(
                          Icons.radar_rounded,
                          color: controller.uiStore.showClearanceRadar
                              ? const Color(0xFF10B981)
                              : (isDark ? Colors.white54 : const Color(0xFF64748B)),
                          size: 19,
                        ),
                        onPressed: () => controller.uiStore.toggleClearanceRadar(),
                      ),
                    ],
                    if (is3DMode) ...[
                      IconButton(
                        tooltip: controller.uiStore.is3DNightMode
                            ? 'Режим 3D: Ночь (22:00) — клик для Дня'
                            : 'Режим 3D: День (14:00) — клик для Ночи',
                        icon: Icon(
                          controller.uiStore.is3DNightMode
                              ? Icons.nightlight_round
                              : Icons.wb_sunny_rounded,
                          color: controller.uiStore.is3DNightMode
                              ? Colors.indigoAccent
                              : Colors.amber,
                          size: 19,
                        ),
                        onPressed: () {
                          controller.uiStore.toggle3DNightMode();
                          controller.docStore.document.sunTimeHours =
                              controller.uiStore.is3DNightMode ? 22.0 : 14.0;
                          controller.docStore.mutateAndBump(persistNow: false);
                        },
                      ),
                    ],
                    if (!is3DMode) ...[
                      _divider(isDark),
                      if (onOpenCommandPalette != null)
                        IconButton(
                          tooltip: 'Палитра команд (Ctrl+K)',
                          icon: Icon(
                            Icons.search_rounded,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF334155),
                            size: 19,
                          ),
                          onPressed: onOpenCommandPalette,
                        ),
                      IconButton(
                        tooltip: 'Подложка БТИ / фото',
                        icon: Icon(
                          Icons.image_search_outlined,
                          color: controller.uiStore.showUnderlayFlyout ||
                                  controller.docStore.document.underlay != null
                              ? const Color(0xFF8B5CF6)
                              : (isDark
                                  ? Colors.white70
                                  : const Color(0xFF334155)),
                          size: 19,
                        ),
                        onPressed: () =>
                            controller.uiStore.toggleUnderlayFlyout(),
                      ),
                      Builder(
                        builder: (_) {
                          final issues =
                              controller.docStore.computeValidationIssues(
                            phaseFilter:
                                controller.uiStore.renovationPhaseFilter,
                          );
                          final count = issues.length;
                          final color = count == 0
                              ? const Color(0xFF10B981)
                              : const Color(0xFFF59E0B);
                          return Tooltip(
                            message: 'Проверка эргономики и ПУЭ ($count)',
                            child: InkWell(
                              key: const ValueKey('validation_badge_btn'),
                              onTap: () =>
                                  controller.uiStore.toggleValidationFlyout(),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 2),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: color.withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Text(
                                  count == 0 ? '✓ 0' : '⚠ $count',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: color,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      if (controller.uiStore.renovationPhaseFilter !=
                          RenovationPhaseFilter.all)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0D99FF)
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              switch (controller.uiStore.renovationPhaseFilter) {
                                RenovationPhaseFilter.beforeExisting => 'До',
                                RenovationPhaseFilter.demolition => 'Демонтаж',
                                RenovationPhaseFilter.montage => 'Монтаж',
                                RenovationPhaseFilter.afterFinal => 'После',
                                _ => '',
                              },
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0D99FF),
                              ),
                            ),
                          ),
                        ),
                      IconButton(
                        tooltip:
                            'Фильтры и видимость слоёв (мебель, электрика, размеры)',
                        icon: Icon(
                          Icons.layers_outlined,
                          color: showFilterFlyout
                              ? (isDark
                                  ? Colors.cyanAccent
                                  : const Color(0xFF0284C7))
                              : (layers.showFurnitureLayer &&
                                      layers.showElectricalLayer &&
                                      layers.showDimensionsLayer &&
                                      layers.showZonesLayer
                                  ? (isDark
                                      ? Colors.white70
                                      : const Color(0xFF334155))
                                  : (isDark
                                      ? Colors.amberAccent
                                      : const Color(0xFFD97706))),
                          size: 19,
                        ),
                        onPressed: () => controller.uiStore.toggleFilterFlyout(),
                      ),
                      IconButton(
                        tooltip:
                            'Настройки САПР (единицы мм/м, сетка, стены)',
                        icon: Icon(
                          Icons.settings_outlined,
                          color: showSettingsFlyout
                              ? (isDark
                                  ? Colors.cyanAccent
                                  : const Color(0xFF0284C7))
                              : (isDark
                                  ? Colors.white70
                                  : const Color(0xFF334155)),
                          size: 19,
                        ),
                        onPressed: () =>
                            controller.uiStore.toggleSettingsFlyout(),
                      ),
                    ],
                    _divider(isDark),
                    IconButton(
                      tooltip: 'Очистить всё',
                      icon: Icon(
                        Icons.delete_sweep_outlined,
                        color: isDark
                            ? Colors.redAccent
                            : const Color(0xFFDC2626),
                        size: 19,
                      ),
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: isDark
                                ? const Color(0xFF1E293B)
                                : Colors.white,
                            title: const Text('Очистить весь чертёж?'),
                            content: const Text(
                              'Все стены, проёмы, мебель, зоны и размеры будут безвозвратно удалены.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(ctx).pop(false),
                                child: const Text('Отмена'),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.redAccent,
                                ),
                                onPressed: () => Navigator.of(ctx).pop(true),
                                child: const Text('Очистить всё'),
                              ),
                            ],
                          ),
                        );
                        if (confirm == true) {
                          controller.clearProject();
                          controller.uiStore.setPendingElectricalPreset(null);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _divider(bool isDark) {
    return Container(
      width: 1,
      height: 18,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: isDark ? const Color(0xFF4A4A52) : const Color(0xFFCBD5E1),
    );
  }
}
