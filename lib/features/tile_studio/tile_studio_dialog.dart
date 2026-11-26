import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';

import '../../core/geometry/vec2.dart';
import '../../domain/models/constructive_element.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/room_zone.dart';
import '../../domain/models/tile_layout_config.dart';
import '../../domain/models/wall.dart';
import '../../domain/models/wall_opening.dart';
import '../../services/assets/asset_catalog_service.dart';
import 'tile_calculator.dart';
import 'tile_elevation_builder.dart';
import 'tile_models.dart';
import 'tile_studio_painter.dart';

class TileLayoutStudioDialog extends StatefulWidget {
  final RoomZone initialZone;
  final List<RoomZone> allZones;
  final bool isDarkTheme;
  final double wallHeightMeters;
  final List<Wall> allWalls;
  final List<WallOpening> allOpenings;
  final List<ConstructiveElement> constructives;
  final Wall? targetWall;
  final AssetCatalogService? assetCatalog;
  final void Function(
    RoomZone zone,
    TileLayoutConfig config,
    bool isWall, {
    bool applyToAllWalls,
  }) onSave;
  final void Function(RoomZone zone, bool isWall) onReset;
  final void Function(
    RoomZone zone,
    TileLayoutConfig config,
    bool isWall, {
    WallElevationGeometry? elevation,
    TileCalculationReport? report,
  }) onExportPdf;

  const TileLayoutStudioDialog({
    super.key,
    required this.initialZone,
    required this.allZones,
    required this.isDarkTheme,
    this.wallHeightMeters = 2.70,
    this.allWalls = const [],
    this.allOpenings = const [],
    this.constructives = const [],
    this.targetWall,
    this.assetCatalog,
    required this.onSave,
    required this.onReset,
    required this.onExportPdf,
  });

  @override
  State<TileLayoutStudioDialog> createState() => _TileLayoutStudioDialogState();
}

class _TileLayoutStudioDialogState extends State<TileLayoutStudioDialog> {
  late RoomZone currentZone;
  late TileSurfaceMode surfaceMode;
  late TileLayoutConfig floorConfig;
  late TileLayoutConfig wallConfig;
  late TileLayoutConfig config;
  late TileCalculationReport report;

  bool showCustomGroutPicker = false;
  double customHue = 210.0;
  double customSaturation = 0.2;
  double customValue = 0.7;

  List<WallSegmentElevation> wallSegments = [];
  List<WallOpeningElevation> wallOpenings = [];
  WallElevationGeometry? currentElevation;
  List<Vec2> activePolygon = [];
  List<List<Vec2>> activeHoles = [];

  double _viewportScale = 1.0;
  Offset _viewportPan = Offset.zero;
  int _configEpoch = 0;
  String? _antiSliverMessage;

  late TextEditingController wCtrl;
  late TextEditingController hCtrl;
  late TextEditingController jointCtrl;
  late TextEditingController priceCtrl;
  late TextEditingController reserveCtrl;
  late TextEditingController boxCtrl;

  @override
  void initState() {
    super.initState();
    currentZone = widget.initialZone;
    surfaceMode = widget.targetWall != null
        ? TileSurfaceMode.roomWalls
        : TileSurfaceMode.floor;

    floorConfig = (currentZone.tileConfig ?? TileLayoutConfig()).clone();
    wallConfig = (currentZone.wallTileConfig ??
            (widget.targetWall?.tileConfig ??
                TileLayoutConfig(
                  tileWidthMm: 300.0,
                  tileHeightMm: 600.0,
                  jointWidthMm: 2.0,
                  pricePerSqM: 2500.0,
                )))
        .clone();

    config = surfaceMode == TileSurfaceMode.floor ? floorConfig : wallConfig;
    _initControllers();
    _rebuildActivePolygon();
    _recompute();
    _preloadSelectedTexture();
    widget.assetCatalog?.addListener(_onAssetCatalogUpdated);
  }

  void _onAssetCatalogUpdated() {
    if (mounted) setState(() {});
  }

  void _preloadSelectedTexture() {
    final texId = config.tileTextureId;
    if (texId != null && widget.assetCatalog != null) {
      widget.assetCatalog!.ensureFullResLoaded(texId);
    }
  }

  void _initControllers() {
    wCtrl = TextEditingController(text: config.tileWidthMm.round().toString());
    hCtrl = TextEditingController(text: config.tileHeightMm.round().toString());
    jointCtrl = TextEditingController(text: config.jointWidthMm.toString());
    priceCtrl =
        TextEditingController(text: config.pricePerSqM.round().toString());
    reserveCtrl =
        TextEditingController(text: config.reservePercent.round().toString());
    boxCtrl = TextEditingController(text: config.tilesPerBox.toString());
  }

  void _syncControllers() {
    wCtrl.text = config.tileWidthMm.round().toString();
    hCtrl.text = config.tileHeightMm.round().toString();
    jointCtrl.text = config.jointWidthMm.toString();
    priceCtrl.text = config.pricePerSqM.round().toString();
    reserveCtrl.text = config.reservePercent.round().toString();
    boxCtrl.text = config.tilesPerBox.toString();
  }

  @override
  void dispose() {
    widget.assetCatalog?.removeListener(_onAssetCatalogUpdated);
    wCtrl.dispose();
    hCtrl.dispose();
    jointCtrl.dispose();
    priceCtrl.dispose();
    reserveCtrl.dispose();
    boxCtrl.dispose();
    super.dispose();
  }

  void _rebuildActivePolygon() {
    wallSegments = [];
    wallOpenings = [];
    currentElevation = null;

    if (surfaceMode == TileSurfaceMode.floor) {
      activePolygon = List<Vec2>.from(currentZone.effectiveFloorPolygon);
      activeHoles = [for (final h in currentZone.holes) List<Vec2>.from(h)];
    } else {
      final elev = widget.targetWall != null
          ? TileElevationBuilder.buildForSingleWall(
              wall: widget.targetWall!,
              allWalls: widget.allWalls,
              allOpenings: widget.allOpenings,
              wallHeightMeters: widget.wallHeightMeters,
              obstacles: config.obstacles,
            )
          : TileElevationBuilder.buildForRoomPerimeter(
              zone: currentZone,
              allWalls: widget.allWalls,
              allOpenings: widget.allOpenings,
              wallHeightMeters: widget.wallHeightMeters,
              obstacles: config.obstacles,
              constructives: widget.constructives,
            );
      currentElevation = elev;
      activePolygon = List<Vec2>.from(elev.boundaryPolygon);
      activeHoles = [for (final h in elev.holes) List<Vec2>.from(h)];
      wallSegments = elev.segments;
      wallOpenings = elev.openings;
    }
  }

  void _recompute() {
    _configEpoch++;
    final bool isFloor = surfaceMode == TileSurfaceMode.floor;
    final double skirtingPerimeterM = isFloor
        ? TileElevationBuilder.computeFloorSkirtingPerimeterM(
            zone: currentZone,
            allWalls: widget.allWalls,
            allOpenings: widget.allOpenings,
          )
        : 0.0;
    final int outerCornersCount =
        !isFloor ? (currentElevation?.outerCornersCount ?? 0) : 0;

    report = TileLayoutCalculator.calculate(
      activePolygon,
      config,
      holes: activeHoles,
      outerCornersCount: outerCornersCount,
      wallHeightM: widget.wallHeightMeters,
      skirtingPerimeterM: skirtingPerimeterM,
      isFloorMode: isFloor,
    );
  }

  void _runAntiSliverOptimizer() {
    final bool isFloor = surfaceMode == TileSurfaceMode.floor;
    final double skirtingPerimeterM = isFloor
        ? TileElevationBuilder.computeFloorSkirtingPerimeterM(
            zone: currentZone,
            allWalls: widget.allWalls,
            allOpenings: widget.allOpenings,
          )
        : 0.0;
    final int outerCornersCount =
        !isFloor ? (currentElevation?.outerCornersCount ?? 0) : 0;

    final opt = TileLayoutCalculator.optimizeAntiSliver(
      activePolygon,
      config,
      holes: activeHoles,
      outerCornersCount: outerCornersCount,
      wallHeightM: widget.wallHeightMeters,
      skirtingPerimeterM: skirtingPerimeterM,
      isFloorMode: isFloor,
    );

    setState(() {
      config.offsetXCm = opt.bestOffsetXCm;
      config.offsetYCm = opt.bestOffsetYCm;
      _configEpoch++;
      report = opt.report;
      _antiSliverMessage = opt.beforeCriticalCuts == opt.afterCriticalCuts
          ? 'Оптимум уже достигнут (узких срезов < 50 мм: ${opt.afterCriticalCuts})'
          : 'Anti-Sliver: узких срезов < 50 мм: ${opt.beforeCriticalCuts} → ${opt.afterCriticalCuts} (сдвиг X=${(opt.bestOffsetXCm * 10).round()} мм, Y=${(opt.bestOffsetYCm * 10).round()} мм)';
    });
  }

  void _addObstaclePreset(WallObstacleKind kind) {
    final totalLen = currentElevation?.totalLengthCm ?? 300.0;
    final defaultW = switch (kind) {
      WallObstacleKind.wardrobe => 120.0,
      WallObstacleKind.bathtubScreen => 170.0,
      WallObstacleKind.showerNiche => 60.0,
      WallObstacleKind.wcInstallation => 50.0,
      WallObstacleKind.custom => 80.0,
    };
    final defaultH = switch (kind) {
      WallObstacleKind.wardrobe => widget.wallHeightMeters * 100.0,
      WallObstacleKind.bathtubScreen => 60.0,
      WallObstacleKind.showerNiche => 40.0,
      WallObstacleKind.wcInstallation => 115.0,
      WallObstacleKind.custom => 100.0,
    };
    final defaultBottom = switch (kind) {
      WallObstacleKind.showerNiche => 110.0,
      _ => 0.0,
    };
    final xOffset = math.min(
      math.max(0.0, totalLen - defaultW),
      config.obstacles.length * 40.0 + 20.0,
    );

    setState(() {
      config.obstacles.add(
        TileObstacle(
          label: wallObstacleKindDisplayNameRu(kind),
          kind: kind,
          xCm: xOffset,
          bottomCm: defaultBottom,
          widthCm: math.min(defaultW, math.max(20.0, totalLen)),
          heightCm: defaultH,
        ),
      );
      _rebuildActivePolygon();
      _recompute();
    });
  }

  double _getRecommendedJoint(double w, double h) {
    return TileLayoutCalculator.getEstimaRecommendedJointMm(
      isFloor: surfaceMode == TileSurfaceMode.floor,
      material: config.tileMaterial,
      widthMm: w,
      heightMm: h,
    );
  }

  void _switchZone(RoomZone newZone) {
    setState(() {
      currentZone = newZone;
      floorConfig = (currentZone.tileConfig ?? TileLayoutConfig()).clone();
      wallConfig = (currentZone.wallTileConfig ??
              TileLayoutConfig(
                tileWidthMm: 300.0,
                tileHeightMm: 600.0,
                jointWidthMm: 2.0,
                pricePerSqM: 2500.0,
              ))
          .clone();
      config = surfaceMode == TileSurfaceMode.floor ? floorConfig : wallConfig;
      _antiSliverMessage = null;
      _syncControllers();
      _rebuildActivePolygon();
      _recompute();
      _preloadSelectedTexture();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkTheme;
    final bgCol = isDark ? const Color(0xFF0F172A) : Colors.white;
    final cardBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final borderCol =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textCol = isDark ? Colors.white : const Color(0xFF0F172A);
    final subTextCol =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final ui.Image? activeTexImg =
        widget.assetCatalog?.getFullResIfLoaded(config.tileTextureId);

    return Dialog(
      backgroundColor: bgCol,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Container(
        width: MediaQuery.of(context).size.width * 0.94,
        height: MediaQuery.of(context).size.height * 0.92,
        constraints: const BoxConstraints(maxWidth: 1400, maxHeight: 900),
        child: Column(
          children: [
            // TOP HEADER
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: borderCol)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D9488).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.grid_view_rounded,
                      color: Color(0xFF0D9488),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Мастер умной раскладки плитки 2.0 и калькулятор',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: textCol,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          surfaceMode == TileSurfaceMode.floor
                              ? 'Раскладка пола: точный клиппинг, угол поворота, Anti-Sliver и плинтус'
                              : 'Развёртка стен: вычет проёмов, ниш, инсталляций, запил 45° и СВП',
                          style: TextStyle(fontSize: 12, color: subTextCol),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: borderCol),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<RoomZone>(
                        value: currentZone,
                        dropdownColor: cardBg,
                        icon: const Icon(
                          Icons.arrow_drop_down,
                          color: Color(0xFF0D9488),
                        ),
                        items: widget.allZones.map((z) {
                          return DropdownMenuItem<RoomZone>(
                            value: z,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.meeting_room_outlined,
                                  size: 16,
                                  color: Color(z.colorArgb),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${z.name} (${z.areaSqM.toStringAsFixed(1)} м²)',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: textCol,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                        onChanged: (nz) {
                          if (nz != null) _switchZone(nz);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: subTextCol),
                    tooltip: 'Закрыть',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // MAIN CONTENT BODY
            Expanded(
              child: Row(
                children: [
                  // LEFT SIDE: PARAMETERS & ESTIMATE (440 px)
                  SizedBox(
                    width: 440,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border(right: BorderSide(color: borderCol)),
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                          Container(
                            margin: const EdgeInsets.only(bottom: 16),
                            child: SegmentedButton<TileSurfaceMode>(
                              segments: const [
                                ButtonSegment(
                                  value: TileSurfaceMode.floor,
                                  icon: Icon(Icons.crop_square_rounded, size: 16),
                                  label: Text('Пол комнаты'),
                                ),
                                ButtonSegment(
                                  value: TileSurfaceMode.roomWalls,
                                  icon:
                                      Icon(Icons.view_carousel_outlined, size: 16),
                                  label: Text('Стены периметра'),
                                ),
                              ],
                              selected: {surfaceMode},
                              onSelectionChanged: (val) {
                                setState(() {
                                  surfaceMode = val.first;
                                  config = surfaceMode == TileSurfaceMode.floor
                                      ? floorConfig
                                      : wallConfig;
                                  _antiSliverMessage = null;
                                  _syncControllers();
                                  _rebuildActivePolygon();
                                  _recompute();
                                  _preloadSelectedTexture();
                                });
                              },
                            ),
                          ),

                          // 0. TILE MATERIAL & ESTIMA STANDARDS
                          _buildSectionTitle(
                            Icons.category_rounded,
                            'Тип материала плитки (по ГОСТ / Estima)',
                            textCol,
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<TileMaterialType>(
                            initialValue: config.tileMaterial,
                            isExpanded: true,
                            decoration: InputDecoration(
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            dropdownColor: cardBg,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: textCol,
                              fontWeight: FontWeight.w600,
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: TileMaterialType.porcelainRectified,
                                child: Text(
                                  'Керамогранит ректифицированный (шов 1-2 мм)',
                                ),
                              ),
                              DropdownMenuItem(
                                value: TileMaterialType.porcelainClassic,
                                child: Text(
                                  'Керамогранит классический (шов 2-3.5 мм)',
                                ),
                              ),
                              DropdownMenuItem(
                                value: TileMaterialType.ceramicWall,
                                child: Text(
                                  'Керамическая настенная плитка / Кафель (шов 1.5-2.5 мм)',
                                ),
                              ),
                              DropdownMenuItem(
                                value: TileMaterialType.ceramicFloor,
                                child: Text(
                                  'Керамическая плитка для пола (шов 2.5-4 мм)',
                                ),
                              ),
                              DropdownMenuItem(
                                value: TileMaterialType.mosaic,
                                child: Text('Мозаика (шов 1.5-2 мм)'),
                              ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  config.tileMaterial = val;
                                  final rec = _getRecommendedJoint(
                                    config.tileWidthMm,
                                    config.tileHeightMm,
                                  );
                                  config.jointWidthMm = rec;
                                  jointCtrl.text = rec.toString();
                                  _recompute();
                                });
                              }
                            },
                          ),
                          const SizedBox(height: 14),

                          // 1. TILE DIMENSIONS
                          _buildSectionTitle(
                            Icons.aspect_ratio_rounded,
                            'Размеры плитки (мм)',
                            textCol,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _buildSizePresetChip(600, 600, isDark),
                              _buildSizePresetChip(600, 1200, isDark),
                              _buildSizePresetChip(300, 600, isDark),
                              _buildSizePresetChip(200, 600, isDark),
                              _buildSizePresetChip(300, 300, isDark),
                              _buildSizePresetChip(200, 200, isDark),
                              _buildSizePresetChip(1200, 200, isDark),
                              _buildSizePresetChip(50, 50, isDark),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: wCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText: 'Ширина (мм)',
                                    isDense: true,
                                    border: const OutlineInputBorder(),
                                    suffixText: 'мм',
                                    labelStyle: TextStyle(
                                      color: subTextCol,
                                      fontSize: 12,
                                    ),
                                  ),
                                  style: TextStyle(fontSize: 13, color: textCol),
                                  onChanged: (val) {
                                    final d = double.tryParse(val.trim());
                                    if (d != null && d >= 20 && d <= 3000) {
                                      setState(() {
                                        config.tileWidthMm = d;
                                        _recompute();
                                      });
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                tooltip:
                                    'Поменять ширину и высоту местами (повернуть плитку)',
                                icon: const Icon(
                                  Icons.swap_horiz_rounded,
                                  color: Color(0xFF0D9488),
                                  size: 22,
                                ),
                                onPressed: () {
                                  setState(() {
                                    final tmp = config.tileWidthMm;
                                    config.tileWidthMm = config.tileHeightMm;
                                    config.tileHeightMm = tmp;
                                    wCtrl.text =
                                        config.tileWidthMm.round().toString();
                                    hCtrl.text =
                                        config.tileHeightMm.round().toString();
                                    _recompute();
                                  });
                                },
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: TextField(
                                  controller: hCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText: 'Высота (мм)',
                                    isDense: true,
                                    border: const OutlineInputBorder(),
                                    suffixText: 'мм',
                                    labelStyle: TextStyle(
                                      color: subTextCol,
                                      fontSize: 12,
                                    ),
                                  ),
                                  style: TextStyle(fontSize: 13, color: textCol),
                                  onChanged: (val) {
                                    final d = double.tryParse(val.trim());
                                    if (d != null && d >= 20 && d <= 3000) {
                                      setState(() {
                                        config.tileHeightMm = d;
                                        _recompute();
                                      });
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 18),

                          // 2. JOINT & GROUT & LIVE TEXTURE PREVIEW
                          _buildSectionTitle(
                            Icons.border_style_rounded,
                            'Межплиточный шов, затирка и текстура',
                            textCol,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              ...[1.5, 2.0, 2.5, 3.0, 4.0].map((j) {
                                final isSel =
                                    (config.jointWidthMm - j).abs() < 0.1;
                                return ChoiceChip(
                                  label: Text(
                                    '$j мм',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isSel
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                    ),
                                  ),
                                  selected: isSel,
                                  selectedColor: const Color(0xFF0D9488),
                                  onSelected: (_) {
                                    setState(() {
                                      config.jointWidthMm = j;
                                      jointCtrl.text = j.toString();
                                      _recompute();
                                    });
                                  },
                                );
                              }),
                            ],
                          ),
                          if (widget.assetCatalog != null &&
                              widget.assetCatalog!.textures.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            DropdownButtonFormField<String?>(
                              initialValue: widget.assetCatalog!
                                  .resolveTextureId(config.tileTextureId),
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Текстура плитки (превью в раскладке)',
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              dropdownColor: cardBg,
                              style: TextStyle(fontSize: 12, color: textCol),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Без текстуры (цветовая карта)'),
                                ),
                                ...widget.assetCatalog!.textures.map(
                                  (t) => DropdownMenuItem<String?>(
                                    value: t.id,
                                    child: Text(
                                      '${t.category}: ${t.name}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (texId) {
                                setState(() {
                                  config.tileTextureId = texId;
                                  _configEpoch++;
                                  _preloadSelectedTexture();
                                });
                              },
                            ),
                          ],
                          Container(
                            margin: const EdgeInsets.only(top: 8, bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  const Color(0xFF0D9488).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.recommend_rounded,
                                  size: 14,
                                  color: Color(0xFF0D9488),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'По СП для ${config.tileWidthMm.round()}×${config.tileHeightMm.round()} мм: рекомендуем ${_getRecommendedJoint(config.tileWidthMm, config.tileHeightMm)} мм',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF0D9488),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'Цвет затирки швов:',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: subTextCol),
                                ),
                              ),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.palette_outlined,
                                  size: 14,
                                  color: Color(0xFF0D9488),
                                ),
                                label: Text(
                                  showCustomGroutPicker
                                      ? 'Скрыть палитру'
                                      : '🎨 Спектр / Любой цвет',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF0D9488),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                onPressed: () {
                                  setState(
                                    () => showCustomGroutPicker =
                                        !showCustomGroutPicker,
                                  );
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _buildGroutColorChip(
                                const Color(0xFFFFFFFF),
                                'Белый',
                                isDark,
                              ),
                              _buildGroutColorChip(
                                const Color(0xFFCBD5E1),
                                'Светло-серый',
                                isDark,
                              ),
                              _buildGroutColorChip(
                                const Color(0xFF94A3B8),
                                'Серебристый',
                                isDark,
                              ),
                              _buildGroutColorChip(
                                const Color(0xFF475569),
                                'Графит',
                                isDark,
                              ),
                              _buildGroutColorChip(
                                const Color(0xFF1E293B),
                                'Антрацит',
                                isDark,
                              ),
                              _buildGroutColorChip(
                                const Color(0xFFF5EBE0),
                                'Бежевый',
                                isDark,
                              ),
                              _buildGroutColorChip(
                                const Color(0xFFD4A373),
                                'Карамель',
                                isDark,
                              ),
                              _buildGroutColorChip(
                                const Color(0xFF000000),
                                'Черный',
                                isDark,
                              ),
                            ],
                          ),
                          if (showCustomGroutPicker) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: borderCol),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 28,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          color: Color(config.jointColorArgb),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white,
                                            width: 2,
                                          ),
                                          boxShadow: const [
                                            BoxShadow(
                                              color: Colors.black26,
                                              blurRadius: 3,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'Выбранный цвет: #${config.jointColorArgb.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: textCol,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Спектр оттенка (Hue):',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: subTextCol,
                                    ),
                                  ),
                                  Slider(
                                    value: customHue,
                                    min: 0.0,
                                    max: 360.0,
                                    activeColor: const Color(0xFF0D9488),
                                    onChanged: (val) {
                                      setState(() {
                                        customHue = val;
                                        config.jointColorArgb = HSVColor.fromAHSV(
                                          1.0,
                                          customHue,
                                          customSaturation,
                                          customValue,
                                        ).toColor().toARGB32();
                                        _recompute();
                                      });
                                    },
                                  ),
                                  Text(
                                    'Насыщенность / Яркость:',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: subTextCol,
                                    ),
                                  ),
                                  Slider(
                                    value: customValue,
                                    min: 0.1,
                                    max: 1.0,
                                    activeColor: const Color(0xFF0D9488),
                                    onChanged: (val) {
                                      setState(() {
                                        customValue = val;
                                        config.jointColorArgb = HSVColor.fromAHSV(
                                          1.0,
                                          customHue,
                                          customSaturation,
                                          customValue,
                                        ).toColor().toARGB32();
                                        _recompute();
                                      });
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],

                          const SizedBox(height: 18),

                          // 3. GLUE THICKNESS
                          _buildSectionTitle(
                            Icons.layers_outlined,
                            'Толщина слоя клея',
                            textCol,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              ...[3.0, 4.0, 6.0, 8.0, 10.0].map((th) {
                                final isSel =
                                    (config.glueThicknessMm - th).abs() < 0.1;
                                return ChoiceChip(
                                  label: Text(
                                    '${th.round()} мм',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isSel
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                    ),
                                  ),
                                  selected: isSel,
                                  selectedColor: const Color(0xFF0D9488),
                                  onSelected: (_) {
                                    setState(() {
                                      config.glueThicknessMm = th;
                                      _recompute();
                                    });
                                  },
                                );
                              }),
                            ],
                          ),

                          const SizedBox(height: 18),

                          // 4. PATTERN & ROTATION
                          _buildSectionTitle(
                            Icons.dashboard_customize_rounded,
                            'Схема и угол раскладки',
                            textCol,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _buildPatternChip(
                                TilePattern.straight,
                                'Прямая (шов в шов)',
                              ),
                              _buildPatternChip(
                                TilePattern.brickHalf,
                                'Вразбежку 1/2',
                              ),
                              _buildPatternChip(
                                TilePattern.brickThird,
                                'Вразбежку 1/3',
                              ),
                              _buildPatternChip(
                                TilePattern.diagonal,
                                'Диагональ 45°',
                              ),
                              _buildPatternChip(
                                TilePattern.herringbone,
                                '«Ёлочка» (паркет)',
                              ),
                              _buildPatternChip(
                                TilePattern.chevron,
                                '«Шеврон» (франц.)',
                              ),
                              _buildPatternChip(
                                TilePattern.checkerboard,
                                'Шахматная / модульная',
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Text(
                                'Угол поворота: ${config.rotationDeg.round()}°',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: textCol,
                                ),
                              ),
                              Expanded(
                                child: Slider(
                                  value: config.rotationDeg.clamp(-180.0, 180.0),
                                  min: -90.0,
                                  max: 90.0,
                                  divisions: 36,
                                  activeColor: const Color(0xFF0D9488),
                                  onChanged: (v) {
                                    setState(() {
                                      config.rotationDeg = v.roundToDouble();
                                      _recompute();
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 12),

                          // 5. ALIGNMENT, NUDGE & ANTI-SLIVER OPTIMIZER
                          _buildSectionTitle(
                            Icons.filter_center_focus_rounded,
                            'Привязка (Базовая точка)',
                            textCol,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _buildAlignChip(
                                TileOriginAlignment.center,
                                '🎯 По центру',
                              ),
                              _buildAlignChip(
                                TileOriginAlignment.topLeft,
                                '↖ Левый верх',
                              ),
                              _buildAlignChip(
                                TileOriginAlignment.topRight,
                                '↗ Правый верх',
                              ),
                              _buildAlignChip(
                                TileOriginAlignment.bottomLeft,
                                '↙ Левый низ',
                              ),
                              _buildAlignChip(
                                TileOriginAlignment.bottomRight,
                                '↘ Правый низ',
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF0D9488)
                                    .withValues(alpha: 0.18),
                                foregroundColor: const Color(0xFF0D9488),
                                padding: const EdgeInsets.symmetric(vertical: 10),
                              ),
                              icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                              label: const Text(
                                'Оптимизировать раскладку (Anti-Sliver)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                ),
                              ),
                              onPressed: _runAntiSliverOptimizer,
                            ),
                          ),
                          if (_antiSliverMessage != null) ...[
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: const Color(0xFF10B981)
                                      .withValues(alpha: 0.4),
                                ),
                              ),
                              child: Text(
                                _antiSliverMessage!,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF10B981),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: borderCol),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Тонкая подгонка швов:',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: textCol,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      'X: ${(config.offsetXCm * 10).round()} мм, Y: ${(config.offsetYCm * 10).round()} мм',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF0D9488),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Text('По X: ', style: TextStyle(fontSize: 11)),
                                    _buildNudgeBtn('-50', () => _nudge(-5.0, 0)),
                                    _buildNudgeBtn('-10', () => _nudge(-1.0, 0)),
                                    _buildNudgeBtn('+10', () => _nudge(1.0, 0)),
                                    _buildNudgeBtn('+50', () => _nudge(5.0, 0)),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    const Text('По Y: ', style: TextStyle(fontSize: 11)),
                                    _buildNudgeBtn('-50', () => _nudge(0, -5.0)),
                                    _buildNudgeBtn('-10', () => _nudge(0, -1.0)),
                                    _buildNudgeBtn('+10', () => _nudge(0, 1.0)),
                                    _buildNudgeBtn('+50', () => _nudge(0, 5.0)),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          // 5B. WALL OBSTACLES & NICHES (in Wall mode)
                          if (surfaceMode == TileSurfaceMode.roomWalls) ...[
                            const SizedBox(height: 18),
                            _buildSectionTitle(
                              Icons.view_in_ar_rounded,
                              'Препятствия и вырезы на стенах (Creator #5)',
                              textCol,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                ActionChip(
                                  avatar: const Icon(Icons.add, size: 15),
                                  label: const Text(
                                    'Инсталляция WC',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                  onPressed: () => _addObstaclePreset(
                                    WallObstacleKind.wcInstallation,
                                  ),
                                ),
                                ActionChip(
                                  avatar: const Icon(Icons.add, size: 15),
                                  label: const Text(
                                    'Экран ванны',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                  onPressed: () => _addObstaclePreset(
                                    WallObstacleKind.bathtubScreen,
                                  ),
                                ),
                                ActionChip(
                                  avatar: const Icon(Icons.add, size: 15),
                                  label: const Text(
                                    'Душевая ниша',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                  onPressed: () => _addObstaclePreset(
                                    WallObstacleKind.showerNiche,
                                  ),
                                ),
                                ActionChip(
                                  avatar: const Icon(Icons.add, size: 15),
                                  label: const Text(
                                    'Встроенный шкаф',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                  onPressed: () => _addObstaclePreset(
                                    WallObstacleKind.wardrobe,
                                  ),
                                ),
                              ],
                            ),
                            if (config.obstacles.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              ...List.generate(config.obstacles.length, (idx) {
                                final obs = config.obstacles[idx];
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 4),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: cardBg,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: borderCol),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.crop_din_rounded,
                                        size: 16,
                                        color: Color(0xFF9333EA),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${obs.label}: ${(obs.widthCm / 100).toStringAsFixed(2)}×${(obs.heightCm / 100).toStringAsFixed(2)} м (x=${(obs.xCm / 100).toStringAsFixed(2)} м)',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: textCol,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 16,
                                          color: Colors.redAccent,
                                        ),
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        onPressed: () {
                                          setState(() {
                                            config.obstacles.removeAt(idx);
                                            _rebuildActivePolygon();
                                            _recompute();
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ],

                          const SizedBox(height: 18),

                          // 6. CUT ANALYSIS & QUALITY
                          _buildSectionTitle(
                            Icons.content_cut_rounded,
                            'Анализ подрезок (Smart Quality)',
                            textCol,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _buildStatBadge(
                                const Color(0xFF10B981),
                                'Целых',
                                '${report.fullTiles}',
                              ),
                              const SizedBox(width: 6),
                              _buildStatBadge(
                                const Color(0xFFF59E0B),
                                '>50%',
                                '${report.largeCuts}',
                              ),
                              const SizedBox(width: 6),
                              _buildStatBadge(
                                const Color(0xFF3B82F6),
                                '<50%',
                                '${report.smallCuts}',
                              ),
                              const SizedBox(width: 6),
                              _buildStatBadge(
                                const Color(0xFFEF4444),
                                '<50 мм',
                                '${report.criticalCuts}',
                              ),
                            ],
                          ),
                          if (report.criticalCuts > 0) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: const Color(0xFFEF4444)
                                      .withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.warning_amber_rounded,
                                    color: Color(0xFFEF4444),
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Найдено ${report.criticalCuts} узких срезов (< 50 мм). Нажмите «Оптимизировать раскладку (Anti-Sliver)»!',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFFEF4444),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text(
                              'Подсвечивать подрезки цветом',
                              style: TextStyle(fontSize: 12),
                            ),
                            value: config.showCutColors,
                            onChanged: (val) {
                              setState(() {
                                config.showCutColors = val ?? true;
                                _configEpoch++;
                              });
                            },
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text(
                              'Показывать номера и размеры плиток',
                              style: TextStyle(fontSize: 12),
                            ),
                            value: config.showTileNumbers,
                            onChanged: (val) {
                              setState(() {
                                config.showTileNumbers = val ?? false;
                                _configEpoch++;
                              });
                            },
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text(
                              'Показывать базовую точку (0,0)',
                              style: TextStyle(fontSize: 12),
                            ),
                            value: config.showBasePointMarker,
                            onChanged: (val) {
                              setState(() {
                                config.showBasePointMarker = val ?? true;
                                _configEpoch++;
                              });
                            },
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text(
                              'Фоновая координатная сетка',
                              style: TextStyle(fontSize: 12),
                            ),
                            value: config.showStudioGrid,
                            onChanged: (val) {
                              setState(() {
                                config.showStudioGrid = val ?? false;
                                _configEpoch++;
                              });
                            },
                          ),

                          const SizedBox(height: 18),

                          // 7. MATERIAL ESTIMATE (INCLUDING MITRE 45 / L-PROFILE / SKIRTING)
                          _buildSectionTitle(
                            Icons.receipt_long_rounded,
                            'Ведомость материалов и смета',
                            textCol,
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: borderCol),
                            ),
                            child: Column(
                              children: [
                                _buildEstimateRow(
                                  surfaceMode == TileSurfaceMode.floor
                                      ? 'Площадь пола (чистая):'
                                      : 'Площадь стен (чистая):',
                                  '${report.netSurfaceAreaSqM.toStringAsFixed(2)} м²',
                                  textCol,
                                ),
                                const Divider(height: 12),
                                _buildEstimateRow(
                                  'Заказ плитки (+${config.reservePercent.round()}%):',
                                  '${report.totalPurchasedTiles} шт (${report.totalBoxes} кор. / ${report.grossAreaSqM.toStringAsFixed(2)} м²)',
                                  textCol,
                                  isBold: true,
                                ),
                                const Divider(height: 12),
                                _buildEstimateRow(
                                  'Плиточный клей (~${config.glueThicknessMm.round()} мм):',
                                  '${report.adhesiveKg.toStringAsFixed(1)} кг (~${(report.adhesiveKg / 25).ceil()} меш.)',
                                  textCol,
                                ),
                                const Divider(height: 12),
                                _buildEstimateRow(
                                  'Затирка швов (${config.jointWidthMm} мм):',
                                  '${report.groutKg.toStringAsFixed(2)} кг',
                                  textCol,
                                ),
                                const Divider(height: 12),
                                if (report.svpClipsCount > 0) ...[
                                  _buildEstimateRow(
                                    'СВП: Зажимы:',
                                    '${report.svpClipsCount} шт (~${report.svpClipsPacks} упак.)',
                                    textCol,
                                  ),
                                  const Divider(height: 12),
                                  _buildEstimateRow(
                                    'СВП: Клинья:',
                                    '${report.svpWedgesCount} шт',
                                    textCol,
                                  ),
                                  const Divider(height: 12),
                                ],
                                _buildEstimateRow(
                                  'Крестики (${config.jointWidthMm} мм):',
                                  '${report.crossSpacersCount} шт (~${report.crossSpacersPacks} упак.)',
                                  textCol,
                                ),
                                if (surfaceMode == TileSurfaceMode.floor &&
                                    report.skirtingLinearMeters > 0.01) ...[
                                  const Divider(height: 12),
                                  _buildEstimateRow(
                                    'Плинтус из плитки (${config.skirtingHeightCm.round()} см):',
                                    '${report.skirtingLinearMeters.toStringAsFixed(2)} пог.м (${report.skirtingPiecesCount} дет., +${report.skirtingExtraTilesNeeded} пл.)',
                                    textCol,
                                  ),
                                ],
                                if (surfaceMode ==
                                        TileSurfaceMode.roomWalls &&
                                    report.outerCornersCount > 0) ...[
                                  const Divider(height: 12),
                                  Material(
                                    type: MaterialType.transparency,
                                    child: SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      dense: true,
                                      title: Text(
                                        config.preferMitre45
                                            ? 'Внешние углы (${report.outerCornersCount}): Запил 45°'
                                            : 'Внешние углы (${report.outerCornersCount}): L-профиль',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: textCol,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      value: config.preferMitre45,
                                      onChanged: (v) {
                                        setState(() {
                                          config.preferMitre45 = v;
                                          _recompute();
                                        });
                                      },
                                    ),
                                  ),
                                  _buildEstimateRow(
                                    config.preferMitre45
                                        ? 'Запил под 45°:'
                                        : 'L-профиль 2.5 м:',
                                    config.preferMitre45
                                        ? '${report.mitre45LinearMeters.toStringAsFixed(2)} пог.м'
                                        : '${report.lProfileLinearMeters.toStringAsFixed(2)} пог.м (${report.lProfileBarsCount} хлыст.)',
                                    textCol,
                                  ),
                                ],
                                const Divider(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: priceCtrl,
                                        keyboardType: TextInputType.number,
                                        decoration: InputDecoration(
                                          labelText: 'Цена плитки (₽/м²)',
                                          isDense: true,
                                          border: const OutlineInputBorder(),
                                          labelStyle: TextStyle(
                                            color: subTextCol,
                                            fontSize: 11,
                                          ),
                                        ),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: textCol,
                                        ),
                                        onChanged: (val) {
                                          final p =
                                              double.tryParse(val.trim());
                                          if (p != null) {
                                            setState(() {
                                              config.pricePerSqM = p;
                                              _recompute();
                                            });
                                          }
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: TextField(
                                        controller: reserveCtrl,
                                        keyboardType: TextInputType.number,
                                        decoration: InputDecoration(
                                          labelText: 'Запас плитки (%)',
                                          isDense: true,
                                          border: const OutlineInputBorder(),
                                          labelStyle: TextStyle(
                                            color: subTextCol,
                                            fontSize: 11,
                                          ),
                                        ),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: textCol,
                                        ),
                                        onChanged: (val) {
                                          final r =
                                              double.tryParse(val.trim());
                                          if (r != null) {
                                            setState(() {
                                              config.reservePercent = r;
                                              _recompute();
                                            });
                                          }
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                                const Divider(height: 14),
                                _buildEstimateRow(
                                  'Итого стоимость плитки:',
                                  '${report.totalCostRub.toStringAsFixed(0)} ₽',
                                  const Color(0xFF0D9488),
                                  isBold: true,
                                  fontSize: 14,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                        ),
                      ),
                    ),
                  ),

                  // RIGHT SIDE: INTERACTIVE CANVAS
                  Expanded(
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: borderCol)),
                            color: cardBg.withValues(alpha: 0.5),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                surfaceMode == TileSurfaceMode.floor
                                    ? Icons.crop_square_rounded
                                    : Icons.view_carousel_outlined,
                                size: 16,
                                color: const Color(0xFF0D9488),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  surfaceMode == TileSurfaceMode.floor
                                      ? 'План пола: кликните в любую точку комнаты для установки привязки (0,0)'
                                      : 'Развёртка стен: показаны все стены по периметру, проёмы дверей и окон с вычетом из сметы',
                                  style:
                                      TextStyle(fontSize: 12, color: subTextCol),
                                ),
                              ),
                              if (_viewportScale != 1.0 ||
                                  _viewportPan != Offset.zero)
                                TextButton(
                                  onPressed: () => setState(() {
                                    _viewportScale = 1.0;
                                    _viewportPan = Offset.zero;
                                  }),
                                  child: const Text('Сброс вида'),
                                ),
                              OutlinedButton.icon(
                                icon: const Icon(
                                  Icons.picture_as_pdf_outlined,
                                  size: 16,
                                ),
                                label: Text(
                                  surfaceMode == TileSurfaceMode.floor
                                      ? 'PDF плана пола'
                                      : 'PDF развёртки стен',
                                ),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  foregroundColor: const Color(0xFF0284C7),
                                  side: const BorderSide(
                                    color: Color(0xFF0284C7),
                                  ),
                                ),
                                onPressed: () {
                                  widget.onExportPdf(
                                    currentZone,
                                    config,
                                    surfaceMode == TileSurfaceMode.roomWalls,
                                    elevation: currentElevation,
                                    report: report,
                                  );
                                },
                              ),
                            ],
                          ),
                        ),

                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final canvasSize = Size(
                                constraints.maxWidth,
                                constraints.maxHeight,
                              );
                              return Listener(
                                onPointerSignal: (event) {
                                  if (event is PointerScrollEvent) {
                                    setState(() {
                                      final factor =
                                          event.scrollDelta.dy < 0 ? 1.12 : 0.89;
                                      _viewportScale = (_viewportScale * factor)
                                          .clamp(0.5, 8.0);
                                    });
                                  }
                                },
                                child: GestureDetector(
                                  onTapUp: (details) {
                                    _handleCanvasTap(
                                      details.localPosition,
                                      canvasSize,
                                    );
                                  },
                                  child: CustomPaint(
                                    size: canvasSize,
                                    painter: TileStudioInteractivePainter(
                                      polygon: activePolygon,
                                      holes: activeHoles,
                                      config: config,
                                      report: report,
                                      isDark: isDark,
                                      isWallMode: surfaceMode ==
                                          TileSurfaceMode.roomWalls,
                                      wallSegments: wallSegments,
                                      wallOpenings: wallOpenings,
                                      obstacles: surfaceMode ==
                                              TileSurfaceMode.roomWalls
                                          ? config.obstacles
                                          : const [],
                                      wallHeightCm:
                                          widget.wallHeightMeters * 100.0,
                                      tileTextureImage: activeTexImg,
                                      viewportScale: _viewportScale,
                                      viewportPan: _viewportPan,
                                      configEpoch: _configEpoch,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),

                        // Bottom Actions Bar
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            border: Border(top: BorderSide(color: borderCol)),
                            color: cardBg,
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              TextButton.icon(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: Colors.redAccent,
                                  size: 18,
                                ),
                                label: Text(
                                  surfaceMode == TileSurfaceMode.floor
                                      ? 'Сбросить плитку пола'
                                      : 'Сбросить плитку стен',
                                  style:
                                      const TextStyle(color: Colors.redAccent),
                                ),
                                onPressed: () {
                                  widget.onReset(
                                    currentZone,
                                    surfaceMode == TileSurfaceMode.roomWalls,
                                  );
                                  Navigator.pop(context);
                                },
                              ),
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  OutlinedButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Отмена'),
                                  ),
                                  if (surfaceMode ==
                                      TileSurfaceMode.roomWalls) ...[
                                    if (widget.targetWall != null)
                                      FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xFF0F766E),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 12,
                                          ),
                                        ),
                                        icon: const Icon(
                                          Icons.crop_square_rounded,
                                          size: 16,
                                        ),
                                        label: const Text(
                                          'Применить к текущей стене',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        onPressed: () {
                                          widget.onSave(
                                            currentZone,
                                            config,
                                            true,
                                            applyToAllWalls: false,
                                          );
                                          Navigator.pop(context);
                                        },
                                      ),
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFF0D9488),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 12,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.select_all_rounded,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        'Применить ко всем стенам',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      onPressed: () {
                                        widget.onSave(
                                          currentZone,
                                          config,
                                          true,
                                          applyToAllWalls: true,
                                        );
                                        Navigator.pop(context);
                                      },
                                    ),
                                  ] else
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFF0D9488),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 20,
                                          vertical: 12,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.check_circle_outline_rounded,
                                        size: 18,
                                      ),
                                      label: const Text(
                                        'Применить к полу',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      onPressed: () {
                                        widget.onSave(
                                          currentZone,
                                          config,
                                          false,
                                          applyToAllWalls: false,
                                        );
                                        Navigator.pop(context);
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _handleCanvasTap(Offset tapPos, Size size) {
    if (activePolygon.length < 3) return;
    final vp = TileStudioInteractivePainter.computeViewportTransform(
      activePolygon,
      size,
      viewportScale: _viewportScale,
      viewportPan: _viewportPan,
    );
    final worldX = (tapPos.dx - vp.offsetX) / vp.scale;
    final worldY = (tapPos.dy - vp.offsetY) / vp.scale;

    setState(() {
      config.originAlignment = TileOriginAlignment.custom;
      config.offsetXCm = worldX - vp.box.left;
      config.offsetYCm = worldY - vp.box.top;
      _antiSliverMessage = null;
      _recompute();
    });
  }

  void _nudge(double dxCm, double dyCm) {
    setState(() {
      config.originAlignment = TileOriginAlignment.custom;
      config.offsetXCm += dxCm;
      config.offsetYCm += dyCm;
      _antiSliverMessage = null;
      _recompute();
    });
  }

  Widget _buildSectionTitle(IconData icon, String title, Color textCol) {
    return Row(
      children: [
        Icon(icon, size: 16, color: const Color(0xFF0D9488)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: textCol,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSizePresetChip(int w, int h, bool isDark) {
    final isSel =
        config.tileWidthMm.round() == w && config.tileHeightMm.round() == h;
    return ActionChip(
      label: Text(
        '$w×$h',
        style: TextStyle(
          fontSize: 11,
          fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      backgroundColor:
          isSel ? const Color(0xFF0D9488).withValues(alpha: 0.2) : null,
      side: BorderSide(
        color: isSel
            ? const Color(0xFF0D9488)
            : (isDark ? Colors.white24 : Colors.black12),
      ),
      onPressed: () {
        setState(() {
          config.tileWidthMm = w.toDouble();
          config.tileHeightMm = h.toDouble();
          wCtrl.text = w.toString();
          hCtrl.text = h.toString();
          final rec = _getRecommendedJoint(w.toDouble(), h.toDouble());
          config.jointWidthMm = rec;
          jointCtrl.text = rec.toString();
          _recompute();
        });
      },
    );
  }

  Widget _buildGroutColorChip(Color color, String name, bool isDark) {
    final isSel = config.jointColorArgb == color.toARGB32();
    return Tooltip(
      message: name,
      child: GestureDetector(
        onTap: () {
          setState(() {
            config.jointColorArgb = color.toARGB32();
            _recompute();
          });
        },
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: isSel
                  ? const Color(0xFF0D9488)
                  : (isDark ? Colors.white38 : Colors.black26),
              width: isSel ? 2.5 : 1.0,
            ),
          ),
          child: isSel
              ? const Icon(Icons.check, size: 14, color: Color(0xFF0D9488))
              : null,
        ),
      ),
    );
  }

  Widget _buildPatternChip(TilePattern pat, String name) {
    final isSel = config.pattern == pat;
    return ChoiceChip(
      label: Text(
        name,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      selected: isSel,
      selectedColor: const Color(0xFF0D9488).withValues(alpha: 0.25),
      onSelected: (_) {
        setState(() {
          config.pattern = pat;
          _recompute();
        });
      },
    );
  }

  Widget _buildAlignChip(TileOriginAlignment align, String name) {
    final isSel = config.originAlignment == align;
    return ChoiceChip(
      label: Text(
        name,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      selected: isSel,
      selectedColor: const Color(0xFF0D9488).withValues(alpha: 0.25),
      onSelected: (_) {
        setState(() {
          config.originAlignment = align;
          config.offsetXCm = 0.0;
          config.offsetYCm = 0.0;
          _antiSliverMessage = null;
          _recompute();
        });
      },
    );
  }

  Widget _buildNudgeBtn(String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFF0D9488).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0D9488),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatBadge(Color color, String title, String count) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Column(
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 10,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              count,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEstimateRow(
    String label,
    String value,
    Color textCol, {
    bool isBold = false,
    double fontSize = 12,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: fontSize,
              color: isBold ? textCol : textCol.withValues(alpha: 0.75),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            color: textCol,
          ),
        ),
      ],
    );
  }
}
