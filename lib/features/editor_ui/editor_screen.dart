import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;

import '../../app/app_controller.dart';
import '../../app/floor_plan_app.dart';
import '../../app/selection_store.dart';
import '../../app/shortcut_router.dart';
import '../../core/geometry/vec2.dart';
import '../../core/units/unit_formatter.dart';
import '../../domain/commands/object_commands.dart';
import '../../domain/commands/wall_commands.dart';
import '../../domain/commands/zone_commands.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/room_zone.dart';
import '../../domain/models/tile_layout_config.dart';
import '../../domain/models/wall.dart';
import '../../engine/cad_2d/cad_2d_canvas.dart';
import '../../engine/render_3d/camera_3d.dart';
import '../../engine/render_3d/isometric_3d_painter.dart';
import '../../engine/render_3d/scene_3d_hit_tester.dart';
import '../../engine/render_3d/scene_builder_3d.dart';
import '../../engine/render_3d/view_cube_3d.dart';
import '../../platform/platform_adapter.dart';
import '../../services/export/csv_exporter.dart';
import '../../services/export/dxf_exporter.dart';
import '../../services/export/pdf_exporter.dart';
import '../../services/export/svg_exporter.dart';
import '../estimate/estimate_panel.dart';
import '../tile_studio/tile_calculator.dart';
import '../tile_studio/tile_elevation_builder.dart';
import '../tile_studio/tile_models.dart';
import '../tile_studio/tile_studio_dialog.dart';
import 'bottom_dock.dart';
import 'command_palette.dart';
import 'dialogs/create_opening_dialogs.dart';
import 'dialogs/edit_interior_object_dialog.dart';
import 'dialogs/edit_opening_dialog.dart';
import 'dialogs/edit_room_zone_dialog.dart';
import 'dialogs/edit_wall_dialog.dart';
import 'dialogs/electrical_dialogs.dart';
import 'dialogs/keyboard_shortcuts_dialog.dart';
import 'dialogs/quick_wall_dimension_dialog.dart';
import 'flyouts/filter_flyout.dart';
import 'flyouts/settings_flyout.dart';
import 'flyouts/underlay_flyout.dart';
import 'inspector/multi_select_bar.dart';
import 'inspector/property_inspector.dart';
import 'menus/canvas_context_menu.dart';
import 'metrics_panel.dart';
import 'onboarding_card.dart';
import 'top_toolbar.dart';
import 'utils/cad_ui_helpers.dart';
import 'validation_panel.dart';

typedef EditorScreen = FloorPlanEditor;

class FloorPlanEditor extends StatefulWidget {
  const FloorPlanEditor({super.key});

  @override
  State<FloorPlanEditor> createState() => _FloorPlanEditorState();
}

class _FloorPlanEditorState extends State<FloorPlanEditor>
    with SingleTickerProviderStateMixin {
  late final AppController _controller;
  late final AnimationController _wallRiseController;
  late final Animation<double> _wallRiseAnimation;
  late final Scene3DCache _scene3DCache;
  late final ShortcutRouter _shortcutRouter;

  bool _isMiddleMousePanning = false;
  Offset? _lastMiddleMousePos;
  Offset? _last3DPointerPos;
  double _baseScale = 1.0;

  @override
  void initState() {
    super.initState();
    _controller = AppController();
    _controller.uiStore.bindExternalThemeNotifier(isDarkThemeNotifier);
    _scene3DCache = Scene3DCache();
    _wallRiseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _wallRiseAnimation = CurvedAnimation(
      parent: _wallRiseController,
      curve: Curves.easeOutCubic,
    );
    _wallRiseController
      ..addListener(() {
        _controller.viewportStore.setWallRiseProgress(_wallRiseAnimation.value);
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.dismissed &&
            _controller.uiStore.is3DMode &&
            mounted) {
          _controller.uiStore.set3DMode(false);
        }
      });

    _shortcutRouter = ShortcutRouter(
      controller: _controller,
      onToggle3DMode: _toggle3DMode,
      onOpenCommandPalette: _openCommandPalette,
      onCommitNumericInput: () => _controller.commitNumericInput(),
      onClearEscape: () {
        _controller.uiStore.setPendingElectricalPreset(null);
        _controller.viewportStore.setElectricalPreviewPos(null);
        _controller.uiStore.cancelUnderlayCalibration();
        _controller.uiStore.setMovingUnderlay(false);
        _controller.uiStore.closeAllFlyouts();
        _controller.selectionStore.clearAll();
        _controller.viewportStore.clearPreviews();
        _controller.uiStore.setSelectedTool(EditorTool.overview);
      },
    );

    HardwareKeyboard.instance.addHandler(_handleGlobalKeyEvent);
    _controller.initialize();
  }

  @override
  void dispose() {
    _wallRiseController.dispose();
    _scene3DCache.dispose();
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    _controller.dispose();
    super.dispose();
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    final route = mounted ? ModalRoute.of(context) : null;
    return _shortcutRouter.handleKeyEvent(
      event,
      isCurrentRoute: route == null || route.isCurrent,
      mounted: mounted,
    );
  }

  void _toggle3DMode() {
    if (!_controller.uiStore.is3DMode) {
      _controller.selectionStore.setEditingBoundaryZoneId(null);
      _controller.uiStore.set3DMode(true);
      _controller.preloadAssetsForDocument(_controller.docStore.document);
      _wallRiseController.forward(from: 0.0);
    } else if (_wallRiseController.status == AnimationStatus.reverse) {
      _wallRiseController.forward();
    } else {
      _wallRiseController.reverse();
    }
  }

  void _onTap3DCanvas(Offset screenTapPos) {
    if (!_controller.uiStore.is3DMode) return;
    final doc = _controller.docStore.document;
    final size = _controller.viewportStore.viewportSize;
    final pivot = Camera3D.computeScenePivot(doc);
    final camera = Camera3D.fromViewport(
      size: size.width > 0 ? size : const Size(1280, 720),
      yaw: _controller.viewportStore.cameraYaw,
      pitch: _controller.viewportStore.cameraPitch,
      zoom: _controller.viewportStore.cameraZoom3D,
      pan: _controller.viewportStore.cameraPan3D,
      pivot: pivot,
    );

    final hit = Scene3DHitTester.hitTest(
      screenTapPos,
      doc: doc,
      camera: camera,
      wallViewMode: _controller.uiStore.wallViewMode3D,
      effectiveDocWallHeightM: doc.wallHeightMeters * _wallRiseAnimation.value,
      phaseFilter: _controller.uiStore.renovationPhaseFilter,
    );

    if (hit == null) {
      _controller.selectionStore.clearAll();
      return;
    }

    switch (hit.type) {
      case HitEntity3DType.wall:
        final wallIdx = doc.walls.indexWhere((w) => w.id == hit.id);
        if (wallIdx != -1) {
          final side = hit.wallSideSign ?? 1;
          _controller.selectionStore.selectSingle(
            SelectionEntityType.wall,
            hit.id,
            wallSide: side,
          );
          showEditWallDialog(
            context,
            _controller,
            wallIdx,
            targetSideSign: side,
            onOpenWallTileStudio: _openWallTileLayoutStudio,
          );
        }
        break;
      case HitEntity3DType.opening:
        final opIdx = doc.openings.indexWhere((o) => o.id == hit.id);
        if (opIdx != -1) {
          _controller.selectionStore.selectSingle(
            SelectionEntityType.opening,
            hit.id,
          );
          showEditOpeningDialog(context, _controller, opIdx);
        }
        break;
      case HitEntity3DType.interiorObject:
        final objIdx = doc.objects.indexWhere((o) => o.id == hit.id);
        if (objIdx != -1) {
          _controller.selectionStore.selectSingle(
            SelectionEntityType.interiorObject,
            hit.id,
          );
          showEditInteriorObjectDialog(context, _controller, objIdx);
        }
        break;
      case HitEntity3DType.electrical:
        final item = doc.electricalItems
            .where((e) => e.id == hit.id)
            .firstOrNull;
        if (item != null) {
          _controller.selectionStore.selectSingle(
            SelectionEntityType.electrical,
            item.id,
          );
          showElectricalItemConfigDialog(context, _controller, item);
        }
        break;
      case HitEntity3DType.zone:
        final zIdx = doc.zones.indexWhere((z) => z.id == hit.id);
        if (zIdx != -1) {
          showEditRoomZoneDialog(
            context,
            _controller,
            zIdx,
            onOpenTileStudio: _openTileLayoutStudio,
          );
        }
        break;
    }
  }

  Future<void> _exportProjectAlbumPdf() async {
    final labels = <String, String>{
      for (final t in _controller.assetCatalog.textures)
        t.id: '${t.category}: ${t.name}',
    };
    final bytes = await PdfExporter.exportProjectAlbumPdf(
      _controller.docStore.document,
      textureLabels: labels,
    );
    final status = await PlatformAdapter.downloadBytes(
      bytes,
      'Plan_Kvartiry_PRO.pdf',
      'application/pdf',
    );
    if (status != null && mounted) {
      showFloatingSnackBar(context, status);
    }
  }

  Future<void> _exportDxf() async {
    final bytes = DxfExporter.exportBytes(_controller.docStore.document);
    final status = await PlatformAdapter.downloadBytes(
      bytes,
      'floor_plan.dxf',
      'application/dxf',
    );
    if (status != null && mounted) {
      showFloatingSnackBar(context, status);
    }
  }

  Future<void> _exportSvg() async {
    final bytes = SvgExporter.exportPlanBytes(_controller.docStore.document);
    final status = await PlatformAdapter.downloadBytes(
      bytes,
      'floor_plan.svg',
      'image/svg+xml',
    );
    if (status != null && mounted) {
      showFloatingSnackBar(context, status);
    }
  }

  Future<void> _exportCsv() async {
    final labels = <String, String>{
      for (final t in _controller.assetCatalog.textures)
        t.id: '${t.category}: ${t.name}',
    };
    final report = _controller.docStore.computeEstimate(textureLabels: labels);
    final tier = _controller.uiStore.selectedBudgetTier;
    final bytes = CsvExporter.exportBomBytes(
      _controller.docStore.document,
      report,
      tier: tier,
    );
    final status = await PlatformAdapter.downloadBytes(
      bytes,
      'smeta_floor_plan.csv',
      'text/csv',
    );
    if (status != null && mounted) {
      showFloatingSnackBar(context, status);
    }
  }

  void _openCommandPalette() {
    if (!mounted) return;
    showCommandPaletteDialog(
      context,
      _controller,
      onToggle3DMode: _toggle3DMode,
      onOpenTileStudio: () => _openTileLayoutStudio(),
      onExportPdf: _exportProjectAlbumPdf,
      onExportDxf: _exportDxf,
      onExportSvg: _exportSvg,
      onExportCsv: _exportCsv,
    );
  }

  Future<void> _showUnderlayCalibrationDialog(double worldDistCm) async {
    final underlay = _controller.docStore.document.underlay;
    if (underlay == null || worldDistCm <= 0.1) {
      _controller.uiStore.cancelUnderlayCalibration();
      return;
    }
    final unit = _controller.docStore.document.unitFormat;
    final isMm = unit == UnitFormat.millimeters;
    final ctrl = TextEditingController(
      text: isMm
          ? (worldDistCm * 10.0).round().toString()
          : (worldDistCm / 100.0).toStringAsFixed(2),
    );
    final isDark = _controller.uiStore.isDarkTheme;
    final realM = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        title: const Text('Калибровка масштаба подложки'),
        content: TextField(
          key: const ValueKey('underlay_calib_length_input'),
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText:
                'Реальная длина отрезка A–B (${isMm ? "мм" : "м"})',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (v) {
            final parsed = UnitFormatter.parseInputToMeters(v, unit);
            Navigator.of(ctx).pop(parsed);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = UnitFormatter.parseInputToMeters(ctrl.text, unit);
              Navigator.of(ctx).pop(parsed);
            },
            child: const Text('Применить масштаб'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    _controller.uiStore.cancelUnderlayCalibration();
    if (realM != null && realM > 0.05) {
      final realCm = realM * 100.0;
      final newScale =
          (underlay.scaleCmPerPx * (realCm / worldDistCm)).clamp(0.001, 500.0);
      final next = underlay.clone()..scaleCmPerPx = newScale;
      _controller.updateUnderlayConfig(next);
      if (mounted) {
        showFloatingSnackBar(
          context,
          'Масштаб подложки откалиброван (${newScale.toStringAsFixed(3)} см/пикс)',
        );
      }
    }
  }

  Future<void> _exportTileLayoutPdf(
    RoomZone zone,
    TileLayoutConfig config, {
    bool isWallLayout = false,
    Wall? targetWall,
    WallElevationGeometry? elevation,
    TileCalculationReport? prebuiltReport,
  }) async {
    final doc = _controller.docStore.document;
    WallElevationGeometry? resolvedElev = elevation;
    if (isWallLayout && resolvedElev == null) {
      resolvedElev = targetWall != null
          ? TileElevationBuilder.buildForSingleWall(
              wall: targetWall,
              allWalls: doc.walls,
              allOpenings: doc.openings,
              wallHeightMeters: doc.wallHeightMeters,
              obstacles: config.obstacles,
            )
          : TileElevationBuilder.buildForRoomPerimeter(
              zone: zone,
              allWalls: doc.walls,
              allOpenings: doc.openings,
              wallHeightMeters: doc.wallHeightMeters,
              obstacles: config.obstacles,
              constructives: doc.constructiveElements,
            );
    }

    final List<Vec2> boundaryPoly = resolvedElev != null
        ? resolvedElev.boundaryPolygon
        : zone.effectiveFloorPolygon;
    if (boundaryPoly.length < 3) return;

    final List<List<Vec2>> holes = resolvedElev != null
        ? resolvedElev.holes
        : config.obstacles
            .where((o) => o.widthCm > 0.5 && o.heightCm > 0.5)
            .map(
              (o) => [
                Vec2(o.xCm, o.bottomCm),
                Vec2(o.xCm + o.widthCm, o.bottomCm),
                Vec2(o.xCm + o.widthCm, o.bottomCm + o.heightCm),
                Vec2(o.xCm, o.bottomCm + o.heightCm),
              ],
            )
            .toList();

    final report = prebuiltReport ??
        TileLayoutCalculator.calculate(
          boundaryPoly,
          config,
          holes: holes,
          outerCornersCount:
              (resolvedElev?.outerCornersCount ?? 0) +
                  config.extraOuterCornersCount,
        );

    final bytes = await PdfExporter.exportTileLayoutPdf(
      zone: zone,
      config: config,
      report: report,
      isWallLayout: isWallLayout,
      elevation: resolvedElev,
    );
    final safeName =
        zone.name.replaceAll(RegExp(r'[^a-zA-Z0-9а-яА-Я_]'), '_');
    final status = await PlatformAdapter.downloadBytes(
      bytes,
      'Raskladka_$safeName.pdf',
      'application/pdf',
    );
    if (status != null && mounted) {
      showFloatingSnackBar(context, status);
    }
  }

  void _openWallTileLayoutStudio(Wall wall) {
    final doc = _controller.docStore.document;
    final double clearLenM = calcWallInternalLength(wall, doc.walls);
    final double effectiveLenM =
        clearLenM > 0.05 ? clearLenM : wall.lengthInMeters;
    final double wallLenCm = effectiveLenM * 100.0;
    final double wallHgtCm = doc.wallHeightMeters * 100.0;
    final poly = [
      const Vec2(0, 0),
      Vec2(wallLenCm, 0),
      Vec2(wallLenCm, wallHgtCm),
      Vec2(0, wallHgtCm),
    ];

    RoomZone? parentZone;
    for (final z in doc.zones) {
      if (z.boundaryWallIds.contains(wall.id) ||
          z.polygon.any(
            (p) =>
                (p - wall.start).distance < 10.0 ||
                (p - wall.end).distance < 10.0,
          )) {
        parentZone = z;
        break;
      }
    }
    final dummyZone = RoomZone(
      id: 'wall_${wall.id}',
      name: 'Стена (чистый просвет: ${effectiveLenM.toStringAsFixed(2)} м)',
      polygon: poly,
      colorArgb: 0xFF0D9488,
      tileConfig: wall.tileConfig,
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => TileLayoutStudioDialog(
        initialZone: dummyZone,
        allZones: doc.zones.isNotEmpty ? doc.zones : [dummyZone],
        isDarkTheme: _controller.uiStore.isDarkTheme,
        wallHeightMeters: doc.wallHeightMeters,
        allWalls: doc.walls,
        allOpenings: doc.openings,
        constructives: doc.constructiveElements,
        targetWall: wall,
        assetCatalog: _controller.assetCatalog,
        onSave: (z, cfg, isWall, {bool applyToAllWalls = false}) {
          if (cfg.tileTextureId != null) {
            _controller.assetCatalog.ensureFullResLoaded(cfg.tileTextureId!);
          }
          if (applyToAllWalls && parentZone != null) {
            parentZone.wallTileConfig = cfg.clone();
            for (final w in doc.walls) {
              if (parentZone.boundaryWallIds.contains(w.id) ||
                  parentZone.polygon.any(
                    (p) =>
                        (p - w.start).distance < 10.0 ||
                        (p - w.end).distance < 10.0,
                  )) {
                w.tileConfig = cfg.clone();
              }
            }
            _controller.docStore.mutateAndBump();
          } else {
            _controller.docStore.execute(
              UpdateWallPropertiesCommand(
                wallId: wall.id,
                tileConfig: cfg.clone(),
                updateTileConfig: true,
              ),
            );
            if (parentZone != null && parentZone.wallTileConfig == null) {
              parentZone.wallTileConfig = cfg.clone();
              _controller.docStore.mutateAndBump();
            }
          }
        },
        onReset: (z, isWall) {
          _controller.docStore.execute(
            UpdateWallPropertiesCommand(
              wallId: wall.id,
              tileConfig: null,
              updateTileConfig: true,
            ),
          );
        },
        onExportPdf: (z, cfg, isWall, {elevation, report}) {
          _exportTileLayoutPdf(
            z,
            cfg,
            isWallLayout: true,
            targetWall: wall,
            elevation: elevation,
            prebuiltReport: report,
          );
        },
      ),
    );
  }

  void _openTileLayoutStudio([RoomZone? targetZone]) {
    final doc = _controller.docStore.document;
    if (doc.zones.isEmpty) {
      showFloatingSnackBar(
        context,
        'Для раскладки плитки сначала создайте хотя бы одну замкнутую комнату или добавьте зону.',
      );
      return;
    }
    final zone = targetZone ?? doc.zones.first;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => TileLayoutStudioDialog(
        initialZone: zone,
        allZones: doc.zones,
        isDarkTheme: _controller.uiStore.isDarkTheme,
        wallHeightMeters: doc.wallHeightMeters,
        allWalls: doc.walls,
        allOpenings: doc.openings,
        constructives: doc.constructiveElements,
        assetCatalog: _controller.assetCatalog,
        onSave: (z, cfg, isWall, {bool applyToAllWalls = false}) {
          if (cfg.tileTextureId != null) {
            _controller.assetCatalog.ensureFullResLoaded(cfg.tileTextureId!);
          }
          if (isWall) {
            _controller.docStore.execute(
              UpdateZoneCommand(
                zoneId: z.id,
                wallTileConfig: cfg.clone(),
                updateWallTileConfig: true,
              ),
            );
            if (applyToAllWalls) {
              for (final w in doc.walls) {
                if (z.boundaryWallIds.contains(w.id) ||
                    z.polygon.any(
                      (p) =>
                          (p - w.start).distance < 10.0 ||
                          (p - w.end).distance < 10.0,
                    )) {
                  w.tileConfig = cfg.clone();
                }
              }
              _controller.docStore.mutateAndBump();
            }
          } else {
            _controller.docStore.execute(
              UpdateZoneCommand(
                zoneId: z.id,
                tileConfig: cfg.clone(),
                updateTileConfig: true,
              ),
            );
          }
        },
        onReset: (z, isWall) {
          _controller.docStore.execute(
            UpdateZoneCommand(
              zoneId: z.id,
              tileConfig: isWall ? z.tileConfig : null,
              updateTileConfig: !isWall,
              wallTileConfig: isWall ? null : z.wallTileConfig,
              updateWallTileConfig: isWall,
            ),
          );
        },
        onExportPdf: (z, cfg, isWall, {elevation, report}) {
          _exportTileLayoutPdf(
            z,
            cfg,
            isWallLayout: isWall,
            elevation: elevation,
            prebuiltReport: report,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller.uiStore,
      builder: (context, _) {
        final isLoading = _controller.uiStore.isLoading;
        if (isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final isDark = _controller.uiStore.isDarkTheme;
        final is3DMode = _controller.uiStore.is3DMode;

        return Scaffold(
          backgroundColor: is3DMode
              ? const Color(0xFF0F172A)
              : (isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF1F5F9)),
          body: LayoutBuilder(
            builder: (context, constraints) {
              _controller.viewportStore.setViewportSize(
                Size(constraints.maxWidth, constraints.maxHeight),
              );

              return Stack(
                children: [
                  Positioned.fill(
                    child: !is3DMode
                        ? Cad2DCanvas(
                            controller: _controller,
                            onOpenQuickWallDimDialog: (idx) =>
                                showQuickWallDimensionDialog(
                              context,
                              _controller,
                              idx,
                              onOpenEditWallDialog: (wIdx) => showEditWallDialog(
                                context,
                                _controller,
                                wIdx,
                                onOpenWallTileStudio: _openWallTileLayoutStudio,
                              ),
                            ),
                            onOpenOpeningDialog: (idx) =>
                                showEditOpeningDialog(context, _controller, idx),
                            onOpenCreateDoorDialog: (pos) =>
                                showCreateDoorDialog(context, _controller, pos),
                            onOpenCreateWindowDialog: (pos) =>
                                showCreateWindowDialog(
                              context,
                              _controller,
                              pos,
                            ),
                            onOpenObjectDialog: (idx) =>
                                showEditInteriorObjectDialog(
                              context,
                              _controller,
                              idx,
                            ),
                            onOpenElectricalDialog: (item) =>
                                showElectricalItemConfigDialog(
                              context,
                              _controller,
                              item,
                            ),
                            onOpenQuickElectricalDistDialog: (item) =>
                                showQuickEditElectricalDistanceDialog(
                              context,
                              _controller,
                              item,
                            ),
                            onOpenQuickLightDistDialog: (item, wInfo) =>
                                showQuickEditLightDistanceDialog(
                              context,
                              _controller,
                              item,
                              wInfo,
                            ),
                            onOpenZoneDialog: (idx) => showEditRoomZoneDialog(
                              context,
                              _controller,
                              idx,
                              onOpenTileStudio: _openTileLayoutStudio,
                            ),
                            onShowContextMenu: (globalPos, worldPos, hit) =>
                                showCanvasContextMenu(
                              context,
                              controller: _controller,
                              globalPos: globalPos,
                              worldPos: worldPos,
                              hit: hit,
                              onOpenWallTileStudio: _openWallTileLayoutStudio,
                              onOpenElectricalDialog: (item) =>
                                  showElectricalItemConfigDialog(
                                context,
                                _controller,
                                item,
                              ),
                            ),
                            onCompleteUnderlayCalibration:
                                _showUnderlayCalibrationDialog,
                            onShowMessage: (msg) =>
                                showFloatingSnackBar(context, msg),
                          )
                        : Listener(
                            onPointerDown: (event) {
                              FocusManager.instance.primaryFocus?.unfocus();
                              _controller.uiStore.closeAllFlyouts();
                              if (event.buttons == kMiddleMouseButton) {
                                _isMiddleMousePanning = true;
                                _lastMiddleMousePos = event.localPosition;
                              }
                            },
                            onPointerMove: (event) {
                              if (_isMiddleMousePanning ||
                                  event.buttons == kMiddleMouseButton) {
                                final prev =
                                    _lastMiddleMousePos ?? event.localPosition;
                                final delta = event.localPosition - prev;
                                _lastMiddleMousePos = event.localPosition;
                                _controller.viewportStore
                                    .orbit3DBy(delta, pan: true);
                              }
                            },
                            onPointerUp: (_) {
                              _isMiddleMousePanning = false;
                              _lastMiddleMousePos = null;
                            },
                            onPointerCancel: (_) {
                              _isMiddleMousePanning = false;
                              _lastMiddleMousePos = null;
                            },
                            onPointerSignal: (event) {
                              if (event is PointerScrollEvent) {
                                _controller.viewportStore.zoom3DByFactor(
                                  event.scrollDelta.dy < 0 ? 1.12 : 0.89,
                                );
                              }
                            },
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapUp: (details) =>
                                  _onTap3DCanvas(details.localPosition),
                              onScaleStart: (details) {
                                if (_isMiddleMousePanning) return;
                                _last3DPointerPos = details.localFocalPoint;
                                _baseScale =
                                    _controller.viewportStore.cameraZoom3D;
                              },
                              onScaleUpdate: (details) {
                                if (_isMiddleMousePanning) return;
                                if (details.pointerCount >= 2) {
                                  _controller.viewportStore
                                      .set3DZoom(_baseScale * details.scale);
                                } else if (_last3DPointerPos != null) {
                                  final delta =
                                      details.localFocalPoint - _last3DPointerPos!;
                                  _last3DPointerPos = details.localFocalPoint;
                                  _controller.viewportStore.orbit3DBy(
                                    delta,
                                    pan: HardwareKeyboard.instance.isShiftPressed,
                                  );
                                }
                              },
                              onScaleEnd: (_) => _last3DPointerPos = null,
                              child: RepaintBoundary(
                                child: SizedBox.expand(
                                  child: CustomPaint(
                                    painter: Isometric3DPlanPainter(
                                      docStore: _controller.docStore,
                                      viewportStore: _controller.viewportStore,
                                      selectionStore:
                                          _controller.selectionStore,
                                      uiStore: _controller.uiStore,
                                      wallRiseAnimation: _wallRiseAnimation,
                                      sceneCache: _scene3DCache,
                                      resolveImage: (id) =>
                                          _controller.assetCatalog
                                              .getFullResIfLoaded(id) ??
                                          _controller.assetCatalog
                                              .getThumbnailIfLoaded(id),
                                      resolveMesh: _controller
                                          .meshLoader.getMeshIfLoaded,
                                      repaintListenable: Listenable.merge([
                                        _controller.docStore,
                                        _controller.viewportStore,
                                        _controller.selectionStore,
                                        _controller.uiStore,
                                        _controller.assetCatalog,
                                        _controller.meshLoader,
                                        _wallRiseAnimation,
                                      ]),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),

                  if (_controller.uiStore.showEstimateFlyout && !is3DMode)
                    Align(
                      alignment: Alignment.topLeft,
                      child: SafeArea(
                        child: Container(
                          width: math.min(
                            380.0,
                            math.max(240.0, constraints.maxWidth - 250.0),
                          ),
                          constraints: BoxConstraints(
                            maxHeight: math.min(
                              460.0,
                              math.max(220.0, constraints.maxHeight - 170.0),
                            ),
                          ),
                          margin: const EdgeInsets.only(left: 236, top: 68),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF222226)
                                    .withValues(alpha: 0.98)
                                : Colors.white.withValues(alpha: 0.98),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF3E3E44)
                                  : const Color(0xFFCBD5E1),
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
                          child: EstimateFlyoutPanel(
                            controller: _controller,
                            onClose: () =>
                                _controller.uiStore.toggleEstimateFlyout(),
                            onExportPdf: _exportProjectAlbumPdf,
                          ),
                        ),
                      ),
                    ),

                  MetricsPanel(controller: _controller),

                  OnboardingStarterCard(controller: _controller),

                  Align(
                    alignment: Alignment.topRight,
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 80, right: 14),
                        child: PropertyInspector(
                          controller: _controller,
                          onOpenEditWallDialog: (idx) => showEditWallDialog(
                            context,
                            _controller,
                            idx,
                            onOpenWallTileStudio: _openWallTileLayoutStudio,
                          ),
                        ),
                      ),
                    ),
                  ),

                  if (_controller.uiStore.showFilterFlyout && !is3DMode)
                    Align(
                      alignment: Alignment.topRight,
                      child: SafeArea(
                        child: Container(
                          width: 290,
                          margin: const EdgeInsets.only(right: 60, top: 56),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF222226)
                                    .withValues(alpha: 0.98)
                                : Colors.white.withValues(alpha: 0.98),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF3E3E44)
                                  : const Color(0xFFCBD5E1),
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
                            child: FilterFlyout(controller: _controller),
                          ),
                        ),
                      ),
                    ),

                  if (_controller.uiStore.showSettingsFlyout && !is3DMode)
                    Align(
                      alignment: Alignment.topRight,
                      child: SafeArea(
                        child: Container(
                          width: 380,
                          constraints: const BoxConstraints(maxHeight: 560),
                          margin: const EdgeInsets.only(right: 20, top: 56),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF222226)
                                    .withValues(alpha: 0.98)
                                : Colors.white.withValues(alpha: 0.98),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF3E3E44)
                                  : const Color(0xFFCBD5E1),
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
                            child: SingleChildScrollView(
                              child: SettingsFlyout(controller: _controller),
                            ),
                          ),
                        ),
                      ),
                    ),

                  if (_controller.uiStore.showUnderlayFlyout && !is3DMode)
                    Align(
                      alignment: Alignment.topRight,
                      child: SafeArea(
                        child: Container(
                          width: 310,
                          constraints: const BoxConstraints(maxHeight: 520),
                          margin: const EdgeInsets.only(right: 60, top: 56),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF222226)
                                    .withValues(alpha: 0.98)
                                : Colors.white.withValues(alpha: 0.98),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF3E3E44)
                                  : const Color(0xFFCBD5E1),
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
                            child: SingleChildScrollView(
                              child: UnderlayFlyout(controller: _controller),
                            ),
                          ),
                        ),
                      ),
                    ),

                  if (_controller.uiStore.showValidationFlyout && !is3DMode)
                    Align(
                      alignment: Alignment.topRight,
                      child: SafeArea(
                        child: Container(
                          width: 340,
                          constraints: const BoxConstraints(maxHeight: 500),
                          margin: const EdgeInsets.only(right: 60, top: 56),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF222226)
                                    .withValues(alpha: 0.98)
                                : Colors.white.withValues(alpha: 0.98),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF3E3E44)
                                  : const Color(0xFFCBD5E1),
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
                            child: ValidationPanel(controller: _controller),
                          ),
                        ),
                      ),
                    ),

                  TopToolbar(
                    controller: _controller,
                    onOpenTileStudio: () => _openTileLayoutStudio(),
                    onOpenCommandPalette: _openCommandPalette,
                  ),

                  ListenableBuilder(
                    listenable: Listenable.merge([
                      _controller.selectionStore,
                      _controller.docStore,
                    ]),
                    builder: (_, _) {
                      final editingBoundaryZone = _controller.selectionStore
                          .resolveEditingBoundaryZone(
                        _controller.docStore.document,
                      );
                      if (editingBoundaryZone == null || is3DMode) {
                        return const SizedBox.shrink();
                      }
                      return Align(
                        alignment: Alignment.topCenter,
                        child: SafeArea(
                          child: Container(
                            margin: const EdgeInsets.only(top: 60),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF059669),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: const [
                                BoxShadow(color: Colors.black26, blurRadius: 8),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.touch_app,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Корректировка «${editingBoundaryZone.name}»: тяните зеленые точки',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12.5,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: const Color(0xFF059669),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                  ),
                                  onPressed: () => _controller.selectionStore
                                      .setEditingBoundaryZoneId(null),
                                  child: const Text(
                                    'Готово',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                  MultiSelectBar(controller: _controller),

                  // Shortcuts FAB must remain the FIRST FloatingActionButton in Stack order
                  Align(
                    alignment: Alignment.bottomRight,
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 14, bottom: 80),
                        child: FloatingActionButton.extended(
                          heroTag: 'shortcuts_btn',
                          backgroundColor:
                              isDark ? const Color(0xFF1E293B) : Colors.white,
                          foregroundColor: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                          onPressed: () => showKeyboardShortcutsModal(
                            context,
                            isDarkTheme: isDark,
                          ),
                          icon: const Icon(
                            Icons.keyboard_alt_outlined,
                            size: 20,
                          ),
                          label: const Text(
                            'Клавиши',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: ListenableBuilder(
                        listenable: Listenable.merge([
                          _controller.selectionStore,
                          _controller.docStore,
                        ]),
                        builder: (_, _) {
                          final doc = _controller.docStore.document;
                          final selObj = _controller.selectionStore
                              .resolvePrimaryObject(doc);
                          if (is3DMode || selObj == null) {
                            return const SizedBox.shrink();
                          }
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 10),
                              FloatingActionButton.small(
                                heroTag: 'rot_obj_btn',
                                tooltip: 'Повернуть мебель на 45° (R)',
                                backgroundColor: const Color(0xFF0D99FF),
                                foregroundColor: Colors.white,
                                onPressed: () {
                                  _controller.docStore.execute(
                                    TransformObjectsCommand(
                                      targets: {
                                        selObj.id: (
                                          position: selObj.position,
                                          rotationDeg:
                                              (selObj.rotationDeg + 45.0) %
                                                  360.0,
                                        ),
                                      },
                                    ),
                                  );
                                },
                                child: const Icon(Icons.rotate_right),
                              ),
                              const SizedBox(height: 8),
                              FloatingActionButton.small(
                                heroTag: 'edit_obj_btn',
                                tooltip: 'Точные отступы от стен',
                                backgroundColor: const Color(0xFF059669),
                                foregroundColor: Colors.white,
                                onPressed: () {
                                  final idx = doc.objects.indexOf(selObj);
                                  if (idx != -1) {
                                    showEditInteriorObjectDialog(
                                      context,
                                      _controller,
                                      idx,
                                    );
                                  }
                                },
                                child: const Icon(Icons.straighten),
                              ),
                              const SizedBox(height: 8),
                              FloatingActionButton.small(
                                heroTag: 'del_obj_btn',
                                tooltip: 'Удалить (Delete)',
                                backgroundColor: Colors.redAccent,
                                foregroundColor: Colors.white,
                                onPressed: () => _controller.deleteSelection(),
                                child: const Icon(Icons.delete_outline),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),

                  BottomDock(controller: _controller),

                  Align(
                    alignment: Alignment.bottomLeft,
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 18, bottom: 18),
                        child: CadViewCubeButton(
                          is3DMode: is3DMode,
                          isDarkTheme: isDark,
                          viewportStore: _controller.viewportStore,
                          onToggle3D: _toggle3DMode,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
