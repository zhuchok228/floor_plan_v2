import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/document_store.dart';
import '../../app/selection_store.dart';
import '../../app/ui_chrome_store.dart';
import '../../app/viewport_store.dart';
import '../../core/geometry/clearance_ops.dart';
import '../../core/geometry/electrical_snap.dart';
import '../../core/geometry/topology_ops.dart';
import '../../core/geometry/validation_service.dart';
import '../../core/geometry/vec2.dart';
import '../../core/geometry/wall_deductions.dart';
import '../../core/units/unit_formatter.dart';
import '../../domain/models/constructive_element.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/project_document.dart';
import '../../domain/models/tile_layout_config.dart';
import '../../domain/models/wall.dart';
import '../../features/electrical_pro/electrical_pro_calculator.dart';
import '../../features/engineering/engineering_calculator.dart';
import '../../features/tile_studio/tile_calculator.dart';
import '../../features/tile_studio/tile_models.dart';
import 'dimension_painter.dart';
import 'electrical_painter.dart';
import 'engineering_painter.dart';
import 'wall_opening_painter.dart';

class CadTextPainterCache {
  final int maxEntries;
  final LinkedHashMap<Object, TextPainter> _cache =
      LinkedHashMap<Object, TextPainter>();

  CadTextPainterCache({this.maxEntries = 512});

  static double quantizeScale(
    double scale, {
    double min = 0.5,
    double max = 2.0,
  }) {
    final clamped = scale.clamp(min, max);
    return (clamped * 20.0).round() / 20.0;
  }

  int get length => _cache.length;

  TextPainter getOrLayout({
    required String text,
    required double fontSize,
    required int colorArgb,
    FontWeight fontWeight = FontWeight.bold,
    TextAlign textAlign = TextAlign.left,
  }) {
    final sizeDeciPx = (fontSize * 10.0).round();
    final key = (text, sizeDeciPx, colorArgb, fontWeight.value, textAlign.index);
    final existing = _cache.remove(key);
    if (existing != null) {
      _cache[key] = existing;
      return existing;
    }

    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: Color(colorArgb),
          fontSize: sizeDeciPx / 10.0,
          fontWeight: fontWeight,
        ),
      ),
      textAlign: textAlign,
      textDirection: TextDirection.ltr,
    )..layout();

    _cache[key] = tp;
    while (_cache.length > maxEntries) {
      final oldestKey = _cache.keys.first;
      _cache.remove(oldestKey)?.dispose();
    }
    return tp;
  }

  TextPainter getOrLayoutRich({
    required Object cacheKey,
    required InlineSpan span,
    TextAlign textAlign = TextAlign.center,
  }) {
    final existing = _cache.remove(cacheKey);
    if (existing != null) {
      _cache[cacheKey] = existing;
      return existing;
    }

    final tp = TextPainter(
      text: span,
      textAlign: textAlign,
      textDirection: TextDirection.ltr,
    )..layout();

    _cache[cacheKey] = tp;
    while (_cache.length > maxEntries) {
      final oldestKey = _cache.keys.first;
      _cache.remove(oldestKey)?.dispose();
    }
    return tp;
  }

  void dispose() {
    for (final tp in _cache.values) {
      tp.dispose();
    }
    _cache.clear();
  }
}

class CadShaderCache {
  int _lastEpoch = -1;
  final Map<(String, int), ui.ImageShader> _shaders = {};

  ui.ImageShader getOrCreateShader({
    required String textureId,
    required ui.Image image,
    required int assetEpoch,
    required double scale,
  }) {
    if (_lastEpoch != assetEpoch) {
      for (final s in _shaders.values) {
        s.dispose();
      }
      _shaders.clear();
      _lastEpoch = assetEpoch;
    }
    final scaleMilli = (scale * 1000.0).round();
    final key = (textureId, scaleMilli);
    final existing = _shaders[key];
    if (existing != null) return existing;

    final s = scaleMilli / 1000.0;
    final matrix = Float64List(16)
      ..[0] = s
      ..[5] = s
      ..[10] = 1.0
      ..[15] = 1.0;

    final shader = ui.ImageShader(
      image,
      ui.TileMode.repeated,
      ui.TileMode.repeated,
      matrix,
    );
    _shaders[key] = shader;
    return shader;
  }

  void dispose() {
    for (final s in _shaders.values) {
      s.dispose();
    }
    _shaders.clear();
  }
}

class CadDerivedGeometryCache {
  int cachedRevision = -1;
  RenovationPhaseFilter cachedPhaseFilter = RenovationPhaseFilter.all;
  int recomputeCount = 0;
  int tileCalculateCount = 0;

  Map<String, Wall> wallById = {};
  Map<String, (double startDed, double endDed)> wallDeductionsById = {};
  List<List<Offset>> wallJunctionPatches = [];
  Map<String, ({Wall? hostWall, bool plusYIsInterior})> openingBindings = {};
  Map<String, ElectricalWallBindingResult?> electricalWallBindingsBase = {};
  Map<String, List<({Wall wall, Offset proj, double distCm})>>
      lightNearestWalls = {};
  Map<String, FurnitureWallDistances> furnitureClearances = {};
  Map<String, ({Path roomPath, TileCalculationReport report, int configHash})>
      zoneTileReports = {};
  Map<String, Path> zonePaths = {};
  List<ValidationIssue> validationIssues = const [];
  ElectricalProReport? electricalProReport;

  void ensureUpdated(
    ProjectDocument doc,
    int revision, {
    RenovationPhaseFilter phaseFilter = RenovationPhaseFilter.all,
  }) {
    if (cachedRevision == revision && cachedPhaseFilter == phaseFilter) return;
    cachedRevision = revision;
    cachedPhaseFilter = phaseFilter;
    recomputeCount++;

    final visibleWalls = doc.walls
        .where((w) => isStatusVisibleInPhase(w.status, phaseFilter))
        .toList();
    final visibleWallGeos = visibleWalls.map((w) => w.toGeo()).toList();
    wallById = {for (final w in doc.walls) w.id: w};

    // 1. Wall deductions (only active phase-visible walls)
    final nextDeductions = <String, (double, double)>{};
    for (int i = 0; i < visibleWalls.length; i++) {
      final w = visibleWalls[i];
      nextDeductions[w.id] = WallDeductions.calcWallDeductions(
        visibleWallGeos[i],
        visibleWallGeos,
      );
    }
    wallDeductionsById = nextDeductions;

    // 2. Wall junction patches (only active phase-visible walls)
    wallJunctionPatches = _buildJunctionPatches(visibleWalls);

    // 3. Opening bindings & window interior direction
    final nextOpenings =
        <String, ({Wall? hostWall, bool plusYIsInterior})>{};
    for (final op in doc.openings) {
      final Wall? host = doc.resolveOpeningHostWall(op);
      bool plusYIsInterior = false;
      if (op.type == OpeningType.window) {
        final double wallThick =
            host != null ? host.totalEffectiveThicknessCm : op.depthCm;
        final dir = Vec2(math.cos(op.rotation), math.sin(op.rotation));
        final norm = Vec2(-dir.y, dir.x);
        final probeInt = op.position + norm * (wallThick / 2.0 + 20.0);
        for (final z in doc.zones) {
          if (z.containsPoint(probeInt)) {
            plusYIsInterior = true;
            break;
          }
        }
      }
      nextOpenings[op.id] =
          (hostWall: host, plusYIsInterior: plusYIsInterior);
    }
    openingBindings = nextOpenings;

    // 4. Electrical wall bindings & light nearest walls (active phase-visible walls)
    final nextElecBase = <String, ElectricalWallBindingResult?>{};
    final nextLightWalls =
        <String, List<({Wall wall, Offset proj, double distCm})>>{};
    for (final item in doc.electricalItems) {
      if (item.type == ElectricalType.light) {
        final res = ElectricalSnap.findNearestWallsForLightOnWalls(
          item.position,
          visibleWallGeos,
        );
        final out = <({Wall wall, Offset proj, double distCm})>[];
        for (final r in res) {
          final w = wallById[r.wall.id];
          if (w != null) {
            out.add((
              wall: w,
              proj: Offset(r.proj.x, r.proj.y),
              distCm: r.distCm,
            ));
          }
        }
        nextLightWalls[item.id] = out;
      } else {
        nextElecBase[item.id] = ElectricalSnap.getElectricalWallBinding(
          item.toGeo(),
          visibleWallGeos,
          1.0,
        );
      }
    }
    electricalWallBindingsBase = nextElecBase;
    lightNearestWalls = nextLightWalls;

    // 5. Furniture clearances (active phase-visible walls)
    final nextClearances = <String, FurnitureWallDistances>{};
    for (final obj in doc.objects) {
      nextClearances[obj.id] = ClearanceOps.computeFurnitureWallDistances(
        obj.toGeo(),
        visibleWallGeos,
      );
    }
    furnitureClearances = nextClearances;

    // 6. Zone paths & tile layouts (computed ONCE per revision!)
    final nextZonePaths = <String, Path>{};
    final nextTileReports =
        <String, ({Path roomPath, TileCalculationReport report, int configHash})>{};
    for (final zone in doc.zones) {
      if (zone.polygon.length < 3) continue;
      final path = Path()
        ..fillType = PathFillType.evenOdd
        ..addPolygon(
          zone.polygon.map((p) => Offset(p.x, p.y)).toList(),
          true,
        );
      for (final hole in zone.holes) {
        if (hole.length >= 3) {
          path.addPolygon(
            hole.map((p) => Offset(p.x, p.y)).toList(),
            true,
          );
        }
      }
      nextZonePaths[zone.id] = path;

      if (zone.tileConfig != null) {
        final cfg = zone.tileConfig!;
        final cfgHash = _tileConfigHash(cfg);
        tileCalculateCount++;
        final report = TileLayoutCalculator.calculate(
          zone.effectiveFloorPolygon,
          cfg,
          holes: zone.holes,
        );
        nextTileReports[zone.id] = (
          roomPath: path,
          report: report,
          configHash: cfgHash,
        );
      }
    }
    zonePaths = nextZonePaths;
    zoneTileReports = nextTileReports;

    // 7. Ergonomics & collision validation (pure Dart, memoized per revision & phase)
    final visibleOpenings = doc.openings.where((op) {
      if (!isStatusVisibleInPhase(op.status, phaseFilter)) return false;
      final host = nextOpenings[op.id]?.hostWall;
      if (host != null && !isStatusVisibleInPhase(host.status, phaseFilter)) {
        return false;
      }
      return true;
    }).toList();
    final visibleConstructives = doc.constructiveElements
        .where((c) => isStatusVisibleInPhase(c.status, phaseFilter))
        .toList();
    validationIssues = [
      ...ValidationService.validate(
        walls: visibleWallGeos,
        openings: visibleOpenings.map((o) => o.toGeo()).toList(),
        objects: doc.objects.map((o) => o.toGeo()).toList(),
        electrical: doc.electricalItems.map((e) => e.toGeo()).toList(),
        constructives: visibleConstructives.map((c) => c.toGeo()).toList(),
        zones: doc.zones.map((z) => z.toSeed()).toList(),
      ),
      ...EngineeringCalculator.validateEngineering(doc),
    ];
    electricalProReport = ElectricalProCalculator.calculate(doc);
  }

  static int _tileConfigHash(TileLayoutConfig c) => Object.hash(
        c.tileWidthMm,
        c.tileHeightMm,
        c.jointWidthMm,
        c.jointColorArgb,
        c.pattern,
        c.originAlignment,
        c.offsetXCm,
        c.offsetYCm,
        c.rotationDeg,
        c.showCutColors,
        c.showTileNumbers,
        c.tileTextureId,
      );

  static List<List<Offset>> _buildJunctionPatches(List<Wall> walls) {
    if (walls.length < 2) return const [];
    final nodes = <Offset>[];
    for (final w in walls) {
      for (final pt in [
        Offset(w.start.x, w.start.y),
        Offset(w.end.x, w.end.y),
      ]) {
        if (!nodes.any((n) => (n - pt).distance < 2.5)) {
          nodes.add(pt);
        }
      }
    }

    final patches = <List<Offset>>[];
    for (final node in nodes) {
      final connected = <(Wall, Offset)>[];
      for (final w in walls) {
        final wS = Offset(w.start.x, w.start.y);
        final wE = Offset(w.end.x, w.end.y);
        if ((wS - node).distance < 3.5) {
          final len = (wE - wS).distance;
          if (len > 1.0) connected.add((w, (wE - wS) / len));
        } else if ((wE - node).distance < 3.5) {
          final len = (wS - wE).distance;
          if (len > 1.0) connected.add((w, (wS - wE) / len));
        }
      }
      if (connected.length < 2) continue;

      connected.sort(
        (a, b) => math.atan2(a.$2.dy, a.$2.dx).compareTo(
              math.atan2(b.$2.dy, b.$2.dx),
            ),
      );

      final k = connected.length;
      for (int i = 0; i < k; i++) {
        final w1 = connected[i].$1;
        final dir1 = connected[i].$2;
        final w2 = connected[(i + 1) % k].$1;
        final dir2 = connected[(i + 1) % k].$2;

        final det = dir1.dx * dir2.dy - dir1.dy * dir2.dx;
        if (det.abs() < 0.05) continue;

        final t1 = w1.totalEffectiveThicknessCm;
        final t2 = w2.totalEffectiveThicknessCm;
        final n1 = Offset(-dir1.dy, dir1.dx);
        final n2 = Offset(dir2.dy, -dir2.dx);

        final e1 = node + n1 * (t1 / 2.0);
        final e2 = node + n2 * (t2 / 2.0);

        final diff = e2 - e1;
        final t = (diff.dx * dir2.dy - diff.dy * dir2.dx) / det;
        Offset miterPt = e1 + dir1 * t;

        final maxCornerDist = math.max(t1, t2) * 2.2;
        if ((miterPt - node).distance > maxCornerDist || t < -maxCornerDist) {
          miterPt = (e1 + e2) / 2.0;
        }

        patches.add([node, e1, miterPt, e2]);
      }
    }
    return patches;
  }
}

class Cad2DRenderCache {
  final CadDerivedGeometryCache derivedCache = CadDerivedGeometryCache();
  final CadTextPainterCache textCache = CadTextPainterCache();
  final CadShaderCache shaderCache = CadShaderCache();

  ui.Picture? _staticWorldPicture;
  (int, bool, bool, bool, int, String?, int)? _staticPictureKey;
  int staticPictureRecordCount = 0;

  ui.Picture getOrRecordStaticWorldPicture({
    required ProjectDocument doc,
    required int docRevision,
    required bool isDarkTheme,
    required bool showZonesLayer,
    required bool showFurnitureLayer,
    required int assetEpoch,
    required String? editingZoneId,
    required ui.Image? Function(String?) resolveImage,
    RenovationPhaseFilter phaseFilter = RenovationPhaseFilter.all,
  }) {
    derivedCache.ensureUpdated(doc, docRevision, phaseFilter: phaseFilter);

    final key = (
      docRevision,
      isDarkTheme,
      showZonesLayer,
      showFurnitureLayer,
      assetEpoch,
      editingZoneId,
      phaseFilter.index,
    );

    if (_staticWorldPicture != null && _staticPictureKey == key) {
      return _staticWorldPicture!;
    }

    _staticWorldPicture?.dispose();
    _staticWorldPicture = null;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // 1. Zones (base fills + non-mosaic tiles)
    if (showZonesLayer || editingZoneId != null) {
      for (final zone in doc.zones) {
        if (!showZonesLayer && editingZoneId != zone.id) continue;
        final path = derivedCache.zonePaths[zone.id];
        if (path == null) continue;

        final fillPaint = Paint();
        final zoneImg = resolveImage(zone.textureId);
        if (zoneImg != null && zone.textureId != null) {
          final double scaleFactor = 100.0 / zoneImg.width;
          fillPaint.shader = shaderCache.getOrCreateShader(
            textureId: zone.textureId!,
            image: zoneImg,
            assetEpoch: assetEpoch,
            scale: scaleFactor,
          );
        } else {
          fillPaint.color = Color(zone.colorArgb)
              .withValues(alpha: zone.isOpenContour ? 0.24 : 0.34);
        }
        canvas.drawPath(path, fillPaint);

        // Non-mosaic or medium tile layouts (<= 25000 pieces) baked into static Picture
        final tileData = derivedCache.zoneTileReports[zone.id];
        if (tileData != null && tileData.report.pieces.length <= 25000) {
          _drawZoneTilesToCanvas(
            canvas: canvas,
            roomPath: tileData.roomPath,
            cfg: zone.tileConfig!,
            report: tileData.report,
            isDarkTheme: isDarkTheme,
            canvasScaleForStroke: 1.0,
          );
        }
      }
    }

    // 2. Furniture fills/textures (static body; crisp outline & labels in dynamic pass)
    if (showFurnitureLayer) {
      for (final obj in doc.objects) {
        canvas.save();
        canvas.translate(obj.position.x, obj.position.y);
        canvas.rotate(obj.rotationDeg * math.pi / 180.0);
        final rect = Rect.fromCenter(
          center: Offset.zero,
          width: obj.widthMeters * 100.0,
          height: obj.depthMeters * 100.0,
        );
        final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(6));

        final objTex = resolveImage(obj.textureId);
        if (objTex != null && obj.textureId != null) {
          final double texScale = math.min(
            1.0,
            math.max(0.15, (obj.widthMeters * 100.0) / objTex.width),
          );
          canvas.drawRRect(
            rrect,
            Paint()
              ..shader = shaderCache.getOrCreateShader(
                textureId: obj.textureId!,
                image: objTex,
                assetEpoch: assetEpoch,
                scale: texScale,
              ),
          );
        } else {
          final prevImg = resolveImage(obj.previewImagePath);
          if (prevImg != null) {
            canvas.drawImageRect(
              prevImg,
              Rect.fromLTWH(
                0,
                0,
                prevImg.width.toDouble(),
                prevImg.height.toDouble(),
              ),
              rect,
              Paint(),
            );
          } else {
            canvas.drawRRect(
              rrect,
              Paint()
                ..color = obj.model3dPath != null
                    ? const Color(0xFFA7F3D0)
                    : Colors.blueGrey.shade200,
            );
          }
        }
        canvas.restore();
      }
    }

    // 3. Walls + finishing layers + junction patches
    final wallDefaultPaint = Paint()
      ..color = isDarkTheme ? const Color(0xFF64748B) : const Color(0xFF1E293B)
      ..strokeCap = StrokeCap.butt;
    final layerPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke;

    for (final wall in doc.walls) {
      if (!isStatusVisibleInPhase(wall.status, phaseFilter)) continue;
      final wStart = Offset(wall.start.x, wall.start.y);
      final wEnd = Offset(wall.end.x, wall.end.y);
      final isArc = wall.bulgeFactor.abs() >= 1e-4;
      final arcPts = isArc
          ? TopologyOps.tessellateArcPoints(
              wall.start,
              wall.end,
              wall.bulgeFactor,
            ).map((p) => Offset(p.x, p.y)).toList()
          : const <Offset>[];

      final isDemoStyle = wall.status == RenovationStatus.demolish &&
          phaseFilter != RenovationPhaseFilter.beforeExisting;
      final isNewStyle = wall.status == RenovationStatus.newBuild &&
          phaseFilter != RenovationPhaseFilter.afterFinal;

      final texId = wall.textureSideA ?? wall.textureSideB;
      final wallImg = resolveImage(texId);
      final Paint wallPaint;
      if (isDemoStyle) {
        wallPaint = Paint()
          ..color = const Color(0xFFEF4444).withValues(alpha: 0.78)
          ..strokeWidth = wall.thicknessCm
          ..strokeCap = StrokeCap.butt
          ..style = PaintingStyle.stroke;
      } else if (isNewStyle) {
        wallPaint = Paint()
          ..color = const Color(0xFF0284C7)
          ..strokeWidth = wall.thicknessCm
          ..strokeCap = StrokeCap.butt
          ..style = PaintingStyle.stroke;
      } else if (wallImg != null && texId != null) {
        final double scale =
            math.min(1.0, math.max(0.2, (wall.thicknessCm * 2.0) / wallImg.width));
        wallPaint = Paint()
          ..strokeWidth = wall.thicknessCm
          ..strokeCap = StrokeCap.butt
          ..style = PaintingStyle.stroke
          ..shader = shaderCache.getOrCreateShader(
            textureId: texId,
            image: wallImg,
            assetEpoch: assetEpoch,
            scale: scale,
          );
      } else {
        wallDefaultPaint
          ..strokeWidth = wall.thicknessCm
          ..style = PaintingStyle.stroke;
        wallPaint = wallDefaultPaint;
      }

      if (isArc && arcPts.length >= 2) {
        final path = Path()..addPolygon(arcPts, false);
        canvas.drawPath(path, wallPaint);
        if (isDarkTheme && !isDemoStyle && !isNewStyle) {
          final edgePaint = Paint()
            ..color = const Color(0xFF94A3B8)
            ..strokeWidth = 1.2
            ..style = PaintingStyle.stroke;
          canvas.drawPath(path, edgePaint);
        }
      } else {
        canvas.drawLine(wStart, wEnd, wallPaint);
        if (isDarkTheme && !isDemoStyle && !isNewStyle) {
          final vec = wEnd - wStart;
          final len = vec.distance;
          if (len > 1.0) {
            final dir = vec / len;
            final normal = Offset(-dir.dy, dir.dx);
            final edgePaint = Paint()
              ..color = const Color(0xFF94A3B8)
              ..strokeWidth = 1.2;
            final halfThick = wall.thicknessCm / 2.0;
            canvas.drawLine(wStart + normal * halfThick,
                wEnd + normal * halfThick, edgePaint);
            canvas.drawLine(wStart - normal * halfThick,
                wEnd - normal * halfThick, edgePaint);
          }
        }
      }

      if (isDemoStyle && !isArc) {
        final vec = wEnd - wStart;
        final len = vec.distance;
        if (len > 4.0) {
          final dir = vec / len;
          final norm = Offset(-dir.dy, dir.dx);
          final hatchPaint = Paint()
            ..color = Colors.white.withValues(alpha: 0.85)
            ..strokeWidth = 1.6;
          for (double s = 6.0; s < len - 4.0; s += 16.0) {
            final c = wStart + dir * s;
            canvas.drawLine(
              c - norm * (wall.thicknessCm * 0.42),
              c + norm * (wall.thicknessCm * 0.42),
              hatchPaint,
            );
          }
        }
      }

      final thickA = wall.layersThicknessSideACm;
      final thickB = wall.layersThicknessSideBCm;
      if ((thickA > 0 || thickB > 0) && !isDemoStyle) {
        if (isArc && arcPts.length >= 2) {
          if (thickA > 0) {
            final pA = Path();
            for (int k = 0; k < arcPts.length; k++) {
              final info = TopologyOps.pointOnArcAtT(
                wall.start,
                wall.end,
                wall.bulgeFactor,
                k / (arcPts.length - 1),
              );
              final pt = info.point +
                  info.normal * (wall.thicknessCm / 2.0 + thickA / 2.0);
              if (k == 0) {
                pA.moveTo(pt.x, pt.y);
              } else {
                pA.lineTo(pt.x, pt.y);
              }
            }
            layerPaint.strokeWidth = thickA;
            canvas.drawPath(pA, layerPaint);
          }
          if (thickB > 0) {
            final pB = Path();
            for (int k = 0; k < arcPts.length; k++) {
              final info = TopologyOps.pointOnArcAtT(
                wall.start,
                wall.end,
                wall.bulgeFactor,
                k / (arcPts.length - 1),
              );
              final pt = info.point -
                  info.normal * (wall.thicknessCm / 2.0 + thickB / 2.0);
              if (k == 0) {
                pB.moveTo(pt.x, pt.y);
              } else {
                pB.lineTo(pt.x, pt.y);
              }
            }
            layerPaint.strokeWidth = thickB;
            canvas.drawPath(pB, layerPaint);
          }
        } else {
          final vec = wEnd - wStart;
          final len = vec.distance;
          if (len > 1.0) {
            final dir = vec / len;
            final normal = Offset(-dir.dy, dir.dx);
            if (thickA > 0) {
              final offA = normal * (wall.thicknessCm / 2.0 + thickA / 2.0);
              layerPaint.strokeWidth = thickA;
              canvas.drawLine(wStart + offA, wEnd + offA, layerPaint);
            }
            if (thickB > 0) {
              final offB = -normal * (wall.thicknessCm / 2.0 + thickB / 2.0);
              layerPaint.strokeWidth = thickB;
              canvas.drawLine(wStart + offB, wEnd + offB, layerPaint);
            }
          }
        }
      }
    }

    // 3b. Constructive columns, shafts & wall niches (solid + BTI hatch)
    for (final c in doc.constructiveElements) {
      if (!isStatusVisibleInPhase(c.status, phaseFilter)) continue;
      if (c.kind == ConstructiveKind.ceilingBeam) continue;

      final poly = c
          .toFootprintPolygon()
          .map((p) => Offset(p.x, p.y))
          .toList();
      if (poly.length < 3) continue;
      final path = Path()..addPolygon(poly, true);

      if (c.kind == ConstructiveKind.wallNiche) {
        canvas.drawPath(
          path,
          Paint()
            ..color = isDarkTheme
                ? const Color(0xFF0F172A)
                : const Color(0xFFE2E8F0),
        );
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFF38BDF8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      } else {
        canvas.drawPath(
          path,
          Paint()
            ..color = c.kind == ConstructiveKind.shaft
                ? const Color(0xFF334155)
                : const Color(0xFF475569),
        );
        canvas.save();
        canvas.clipPath(path);
        final bounds = path.getBounds();
        final hatchPaint = Paint()
          ..color = const Color(0xFFCBD5E1).withValues(alpha: 0.75)
          ..strokeWidth = 1.2;
        final span = bounds.width + bounds.height;
        for (double d = -bounds.height; d <= span; d += 10.0) {
          canvas.drawLine(
            Offset(bounds.left + d, bounds.top),
            Offset(bounds.left + d - bounds.height, bounds.bottom),
            hatchPaint,
          );
        }
        if (c.kind == ConstructiveKind.shaft) {
          canvas.drawLine(bounds.topLeft, bounds.bottomRight, hatchPaint);
          canvas.drawLine(bounds.topRight, bounds.bottomLeft, hatchPaint);
        }
        canvas.restore();
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFF0F172A)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }
    }

    final junctionPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.fill;
    for (final quad in derivedCache.wallJunctionPatches) {
      if (quad.length < 3) continue;
      final p = Path()..addPolygon(quad, true);
      canvas.drawPath(p, junctionPaint);
    }

    // 4. Static opening geometry
    for (final op in doc.openings) {
      if (!isStatusVisibleInPhase(op.status, phaseFilter)) continue;
      final binding = derivedCache.openingBindings[op.id];
      final hostWall = binding?.hostWall;
      if (hostWall != null &&
          !isStatusVisibleInPhase(hostWall.status, phaseFilter)) {
        continue;
      }
      WallOpeningPainter.paintStaticGeometry(
        canvas,
        op,
        binding?.hostWall,
        binding?.plusYIsInterior ?? false,
        isDarkTheme,
        shaderCache,
        resolveImage,
        assetEpoch,
      );
    }

    final pic = recorder.endRecording();
    _staticWorldPicture = pic;
    _staticPictureKey = key;
    staticPictureRecordCount++;
    return pic;
  }

  static void _drawZoneTilesToCanvas({
    required Canvas canvas,
    required Path roomPath,
    required TileLayoutConfig cfg,
    required TileCalculationReport report,
    required bool isDarkTheme,
    required double canvasScaleForStroke,
    Rect2? worldViewRect,
  }) {
    if (report.pieces.isEmpty) return;
    final tileWCm = cfg.tileWidthMm / 10.0;
    final tileHCm = cfg.tileHeightMm / 10.0;
    final minScreenPx = math.min(tileWCm, tileHCm) * canvasScaleForStroke;

    canvas.save();
    canvas.clipPath(roomPath);

    if (worldViewRect != null && minScreenPx < 4.0) {
      canvas.drawPath(
        roomPath,
        Paint()
          ..color = cfg.showCutColors
              ? const Color(0x2810B981)
              : Color(cfg.jointColorArgb).withValues(alpha: 0.25),
      );
      canvas.restore();
      return;
    }

    final jointPaint = Paint()
      ..color = Color(cfg.jointColorArgb)
      ..style = PaintingStyle.stroke
      ..strokeWidth =
          math.max(0.6 / canvasScaleForStroke, cfg.jointWidthMm / 10.0);

    final fullTilePaint = Paint()
      ..color = isDarkTheme ? const Color(0x3310B981) : const Color(0x2810B981)
      ..style = PaintingStyle.fill;
    final largeCutPaint = Paint()
      ..color = isDarkTheme ? const Color(0x33F59E0B) : const Color(0x28F59E0B)
      ..style = PaintingStyle.fill;
    final smallCutPaint = Paint()
      ..color = isDarkTheme ? const Color(0x333B82F6) : const Color(0x283B82F6)
      ..style = PaintingStyle.fill;
    final critCutPaint = Paint()
      ..color = isDarkTheme ? const Color(0x55EF4444) : const Color(0x40EF4444)
      ..style = PaintingStyle.fill;
    final neutralTilePaint = Paint()
      ..color = isDarkTheme ? const Color(0x18FFFFFF) : const Color(0x1F000000)
      ..style = PaintingStyle.fill;

    final fullPath = Path();
    final largePath = Path();
    final smallPath = Path();
    final critPath = Path();
    final neutralPath = Path();
    final jointPath = Path();

    for (final piece in report.pieces) {
      if (worldViewRect != null && !piece.bounds.overlaps(worldViewRect)) {
        continue;
      }
      final targetFillPath = cfg.showCutColors
          ? switch (piece.cutType) {
              TileCutType.full => fullPath,
              TileCutType.large => largePath,
              TileCutType.small => smallPath,
              TileCutType.critical => critPath,
            }
          : neutralPath;

      for (final poly in piece.renderPolygons) {
        if (poly.length < 3) continue;
        final pts = [for (final v in poly) Offset(v.x, v.y)];
        targetFillPath.addPolygon(pts, true);
        jointPath.addPolygon(pts, true);
      }
    }

    if (cfg.showCutColors) {
      canvas.drawPath(fullPath, fullTilePaint);
      canvas.drawPath(largePath, largeCutPaint);
      canvas.drawPath(smallPath, smallCutPaint);
      canvas.drawPath(critPath, critCutPaint);
    } else {
      canvas.drawPath(neutralPath, neutralTilePaint);
    }
    canvas.drawPath(jointPath, jointPaint);

    canvas.restore();
  }

  void dispose() {
    _staticWorldPicture?.dispose();
    _staticWorldPicture = null;
    textCache.dispose();
    shaderCache.dispose();
  }
}

class Cad2DPainter extends CustomPainter {
  final DocumentStore documentStore;
  final ViewportStore viewportStore;
  final SelectionStore selectionStore;
  final UiChromeStore uiChromeStore;
  final Listenable assetListenable;
  final ui.Image? Function(String?) resolveImage;
  final int Function() assetEpochProvider;
  final ui.Image? Function()? underlayImageProvider;
  final int Function()? underlayEpochProvider;
  final Cad2DRenderCache renderCache;

  final int _docRev;
  final int _vpTick;
  final int _selVer;
  final int _uiVer;
  final int _assetEpoch;
  final int _underlayEpoch;
  final int _layerStateMask;

  static int _computeLayerStateMask(
    DocumentStore documentStore,
    UiChromeStore uiChromeStore,
  ) {
    final doc = documentStore.document;
    final l = doc.layerSettings;
    return (l.showFurnitureLayer ? 1 : 0) |
        (l.showElectricalLayer ? 2 : 0) |
        (l.showDimensionsLayer ? 4 : 0) |
        (l.showZonesLayer ? 8 : 0) |
        (l.showElectricalLabels ? 16 : 0) |
        (l.showSocketDimensions ? 32 : 0) |
        (l.showLightDimensions ? 64 : 0) |
        (uiChromeStore.showGrid ? 128 : 0) |
        (uiChromeStore.isDarkTheme ? 256 : 0) |
        (doc.unitFormat.index << 9) |
        (uiChromeStore.renovationPhaseFilter.index << 12) |
        (l.showCableRouting ? (1 << 15) : 0) |
        (l.showSwitchLinks ? (1 << 16) : 0) |
        (l.showPlumbingLayer ? (1 << 17) : 0) |
        (l.showHeatedFloorLayer ? (1 << 18) : 0) |
        (l.showHvacLayer ? (1 << 19) : 0);
  }

  Cad2DPainter({
    required this.documentStore,
    required this.viewportStore,
    required this.selectionStore,
    required this.uiChromeStore,
    required this.assetListenable,
    required this.resolveImage,
    required this.assetEpochProvider,
    required this.renderCache,
    this.underlayImageProvider,
    this.underlayEpochProvider,
  })  : _docRev = documentStore.revision,
        _vpTick = viewportStore.viewportTick,
        _selVer = selectionStore.version,
        _uiVer = uiChromeStore.version,
        _assetEpoch = assetEpochProvider(),
        _underlayEpoch = underlayEpochProvider?.call() ?? 0,
        _layerStateMask = _computeLayerStateMask(documentStore, uiChromeStore),
        super(
          repaint: Listenable.merge([
            documentStore,
            viewportStore,
            selectionStore,
            uiChromeStore,
            assetListenable,
          ]),
        );

  @override
  void paint(Canvas canvas, Size size) {
    final doc = documentStore.document;
    final docRev = documentStore.revision;
    final canvasOffset = viewportStore.canvasOffset;
    final canvasScale = viewportStore.canvasScale;
    final isDarkTheme = uiChromeStore.isDarkTheme;
    final showGrid = uiChromeStore.showGrid;
    final layers = doc.layerSettings;
    final assetEpoch = assetEpochProvider();

    final editingZone = selectionStore.resolveEditingBoundaryZone(doc);
    final selectedWall = selectionStore.resolvePrimaryWall(doc);
    final selectedOpening = selectionStore.resolvePrimaryOpening(doc);
    final selectedObject = selectionStore.resolvePrimaryObject(doc);
    final selectedDimension = selectionStore.resolvePrimaryDimension(doc);
    final selectedElectricalItem = selectionStore.resolvePrimaryElectrical(doc);
    final selectedWallIds = selectionStore.selectedWallIds;
    final selectedObjectIds = selectionStore.selectedObjectIds;
    final selectedDimensionIds = selectionStore.selectedDimensionIds;
    final selectedElectricalIds = selectionStore.selectedElectricalIds;

    canvas.save();
    canvas.translate(canvasOffset.dx, canvasOffset.dy);
    canvas.scale(canvasScale);

    final left = -canvasOffset.dx / canvasScale;
    final top = -canvasOffset.dy / canvasScale;
    final right = (size.width - canvasOffset.dx) / canvasScale;
    final bottom = (size.height - canvasOffset.dy) / canvasScale;
    final worldViewRect = Rect2(left, top, right, bottom);

    // 0. BTI / Photo Underlay Layer (underneath grid & walls)
    final underlay = doc.underlay;
    final underlayImg = underlayImageProvider?.call();
    if (underlay != null && underlay.visible && underlayImg != null) {
      canvas.save();
      canvas.translate(underlay.offsetWorld.x, underlay.offsetWorld.y);
      canvas.rotate(underlay.rotationDeg * math.pi / 180.0);
      canvas.scale(underlay.scaleCmPerPx);
      final uPaint = Paint()
        ..color = Color.fromRGBO(
          255,
          255,
          255,
          underlay.opacity.clamp(0.05, 1.0),
        )
        ..filterQuality = FilterQuality.medium;
      if (underlay.highContrastBw) {
        uPaint.colorFilter = const ColorFilter.matrix([
          0.66, 1.29, 0.14, 0, -140,
          0.66, 1.29, 0.14, 0, -140,
          0.66, 1.29, 0.14, 0, -140,
          0, 0, 0, 1, 0,
        ]);
      }
      canvas.drawImage(underlayImg, Offset.zero, uPaint);
      canvas.restore();
    }

    // 1. Grid
    if (showGrid) {
      if (canvasScale > 0.45) {
        final subGrid = Paint()
          ..color = isDarkTheme
              ? const Color(0xFF28282A)
              : Colors.blueGrey.withValues(alpha: 0.12)
          ..strokeWidth = 1.0 / canvasScale;
        for (double x = (left / 10).floor() * 10.0; x <= right; x += 10) {
          canvas.drawLine(Offset(x, top), Offset(x, bottom), subGrid);
        }
        for (double y = (top / 10).floor() * 10.0; y <= bottom; y += 10) {
          canvas.drawLine(Offset(left, y), Offset(right, y), subGrid);
        }
      }

      final mainGrid = Paint()
        ..color = isDarkTheme
            ? const Color(0xFF38383C)
            : Colors.blueGrey.withValues(alpha: 0.28)
        ..strokeWidth = (isDarkTheme ? 1.2 : 1.5) / canvasScale;
      for (double x = (left / 100).floor() * 100.0; x <= right; x += 100) {
        canvas.drawLine(Offset(x, top), Offset(x, bottom), mainGrid);
      }
      for (double y = (top / 100).floor() * 100.0; y <= bottom; y += 100) {
        canvas.drawLine(Offset(left, y), Offset(right, y), mainGrid);
      }
    }

    // 2. Static cached world picture (O(1) drawPicture during pan/zoom/hover!)
    final staticPic = renderCache.getOrRecordStaticWorldPicture(
      doc: doc,
      docRevision: docRev,
      isDarkTheme: isDarkTheme,
      showZonesLayer: layers.showZonesLayer,
      showFurnitureLayer: layers.showFurnitureLayer,
      assetEpoch: assetEpoch,
      editingZoneId: editingZone?.id,
      resolveImage: resolveImage,
      phaseFilter: uiChromeStore.renovationPhaseFilter,
    );
    canvas.drawPicture(staticPic);

    final derived = renderCache.derivedCache;
    final textCache = renderCache.textCache;
    final qScale = CadTextPainterCache.quantizeScale(canvasScale);

    // 3. Mosaic/large tile layouts (> 2000 pieces) & tile numbers with viewport + LOD culling
    if (layers.showZonesLayer || editingZone != null) {
      for (final zone in doc.zones) {
        if (!layers.showZonesLayer && editingZone?.id != zone.id) continue;
        final tileData = derived.zoneTileReports[zone.id];
        if (tileData != null) {
          final cfg = zone.tileConfig!;
          if (tileData.report.pieces.length > 25000) {
            Cad2DRenderCache._drawZoneTilesToCanvas(
              canvas: canvas,
              roomPath: tileData.roomPath,
              cfg: cfg,
              report: tileData.report,
              isDarkTheme: isDarkTheme,
              canvasScaleForStroke: canvasScale,
              worldViewRect: worldViewRect,
            );
          }
          if (cfg.showTileNumbers &&
              (cfg.tileWidthMm / 10.0) * canvasScale >= 24.0 &&
              (cfg.tileHeightMm / 10.0) * canvasScale >= 16.0) {
            canvas.save();
            canvas.clipPath(tileData.roomPath);
            for (final piece in tileData.report.pieces) {
              if (!piece.bounds.overlaps(worldViewRect)) continue;
              final tp = textCache.getOrLayout(
                text: '${piece.id}',
                fontSize: 8.0 / qScale,
                colorArgb: isDarkTheme ? 0xB3FFFFFF : 0xFF334155,
                fontWeight: FontWeight.bold,
              );
              final c = piece.bounds.center;
              tp.paint(canvas, Offset(c.x - tp.width / 2, c.y - tp.height / 2));
            }
            canvas.restore();
          }
        }

        if (zone.isOpenContour || editingZone?.id == zone.id) {
          final path = derived.zonePaths[zone.id];
          if (path != null) {
            canvas.drawPath(
              path,
              Paint()
                ..color = editingZone?.id == zone.id
                    ? const Color(0xFF059669)
                    : Color(zone.colorArgb).withValues(alpha: 0.85)
                ..style = PaintingStyle.stroke
                ..strokeWidth =
                    (editingZone?.id == zone.id ? 3.0 : 1.8) / canvasScale,
            );
          }
        }
      }
    }

    // 4. Snap green guides
    final guidePaint = Paint()
      ..color = const Color(0xFF10B981)
      ..strokeWidth = 2.0 / canvasScale
      ..style = PaintingStyle.stroke;

    for (final g in viewportStore.activeGreenGuides) {
      final gFrom = Offset(g.from.x, g.from.y);
      final gTo = Offset(g.to.x, g.to.y);
      DimensionPainter.paintDashedLine(
        canvas,
        gFrom,
        gTo,
        guidePaint,
        canvasScale,
      );
      canvas.drawCircle(
        gFrom,
        5 / canvasScale,
        Paint()..color = const Color(0xFF10B981),
      );
      if (g.label.isNotEmpty && g.from != g.to) {
        final mid = Offset((gFrom.dx + gTo.dx) / 2, (gFrom.dy + gTo.dy) / 2);
        final tp = textCache.getOrLayout(
          text: g.label,
          fontSize: 9.0 / qScale,
          colorArgb: 0xFFFFFFFF,
          fontWeight: FontWeight.bold,
        );
        final bg = Rect.fromCenter(
          center: mid,
          width: tp.width + 6 / canvasScale,
          height: tp.height + 4 / canvasScale,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(bg, Radius.circular(3 / canvasScale)),
          Paint()..color = const Color(0xFF059669).withValues(alpha: 0.90),
        );
        tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
      }
    }

    final phaseFilter = uiChromeStore.renovationPhaseFilter;
    final visibleWalls = doc.walls
        .where((w) => isStatusVisibleInPhase(w.status, phaseFilter))
        .toList();

    // 5. Furniture borders, labels & clearances (scale-crisp)
    if (layers.showFurnitureLayer) {
      for (final obj in doc.objects) {
        final bool isSel =
            selectedObject?.id == obj.id || selectedObjectIds.contains(obj.id);
        final wPx = obj.widthMeters * 100.0;
        final dPx = obj.depthMeters * 100.0;

        canvas.save();
        canvas.translate(obj.position.x, obj.position.y);
        canvas.rotate(obj.rotationDeg * math.pi / 180.0);
        final rect = Rect.fromCenter(
          center: Offset.zero,
          width: wPx,
          height: dPx,
        );
        final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(6));
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = isSel
                ? const Color(0xFF0D99FF)
                : (isDarkTheme ? Colors.white38 : Colors.black38)
            ..style = PaintingStyle.stroke
            ..strokeWidth = (isSel ? 2.5 : 1.2) / canvasScale,
        );

        final tp = textCache.getOrLayout(
          text:
              '${obj.name}\n${obj.widthMeters.toStringAsFixed(2)}×${obj.depthMeters.toStringAsFixed(2)} м',
          fontSize: 10.0 /
              CadTextPainterCache.quantizeScale(canvasScale, min: 0.6, max: 1.5),
          colorArgb: 0xFF0F172A,
          fontWeight: FontWeight.bold,
          textAlign: TextAlign.center,
        );
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();

        final bool showRadar = uiChromeStore.showClearanceRadar;
        if (layers.showDimensionsLayer && (selectedObject?.id == obj.id || showRadar)) {
          DimensionPainter.paintFurnitureClearances(
            canvas,
            obj,
            visibleWalls,
            canvasScale,
            doc.unitFormat,
            selectedObject?.id == obj.id,
            textCache,
            precomputedDists: derived.furnitureClearances[obj.id],
            radarMode: showRadar,
          );
        }
      }
    }

    // 6. Selected wall glow & wall dimension badges
    for (final wall in visibleWalls) {
      final bool isSel =
          selectedWall?.id == wall.id || selectedWallIds.contains(wall.id);
      final deductions = derived.wallDeductionsById[wall.id] ?? (0.0, 0.0);

      if (isSel) {
        final wStart = Offset(wall.start.x, wall.start.y);
        final wEnd = Offset(wall.end.x, wall.end.y);
        if (wall.bulgeFactor.abs() >= 1e-4) {
          final arcPts = TopologyOps.tessellateArcPoints(
            wall.start,
            wall.end,
            wall.bulgeFactor,
          ).map((p) => Offset(p.x, p.y)).toList();
          if (arcPts.length >= 2) {
            canvas.drawPath(
              Path()..addPolygon(arcPts, false),
              Paint()
                ..color = const Color(0xFF0D99FF)
                ..strokeWidth = (wall.thicknessCm + 6.0)
                ..strokeCap = StrokeCap.round
                ..style = PaintingStyle.stroke,
            );
          }
        } else {
          canvas.drawLine(
            wStart,
            wEnd,
            Paint()
              ..color = const Color(0xFF0D99FF)
              ..strokeWidth = (wall.thicknessCm + 6.0)
              ..strokeCap = StrokeCap.round
              ..style = PaintingStyle.stroke,
          );
        }
        canvas.drawCircle(
          wStart,
          4.0 / canvasScale,
          Paint()..color = const Color(0xFF0D99FF),
        );
        canvas.drawCircle(
          wEnd,
          4.0 / canvasScale,
          Paint()..color = const Color(0xFF0D99FF),
        );

        final axialLenPx = (wEnd - wStart).distance;
        if (axialLenPx >= 1.0) {
          final dir = (wEnd - wStart) / axialLenPx;
          final innerStart = wStart + dir * deductions.$1;
          final innerEnd = wEnd - dir * deductions.$2;
          canvas.drawLine(
            innerStart,
            innerEnd,
            Paint()
              ..color = const Color(0xFF0D99FF).withValues(alpha: 0.35)
              ..strokeWidth = math.max(7.0 / canvasScale, wall.thicknessCm * 0.85)
              ..strokeCap = StrokeCap.round,
          );
          canvas.drawLine(
            innerStart,
            innerEnd,
            Paint()
              ..color = const Color(0xFFF59E0B)
              ..strokeWidth = math.max(3.5 / canvasScale, wall.thicknessCm * 0.45)
              ..strokeCap = StrokeCap.round,
          );
          canvas.drawCircle(
            innerStart,
            5.5 / canvasScale,
            Paint()..color = const Color(0xFF0D99FF),
          );
          canvas.drawCircle(
            innerEnd,
            5.5 / canvasScale,
            Paint()..color = const Color(0xFF0D99FF),
          );
          canvas.drawCircle(
            innerStart,
            3.0 / canvasScale,
            Paint()..color = Colors.white,
          );
          canvas.drawCircle(
            innerEnd,
            3.0 / canvasScale,
            Paint()..color = Colors.white,
          );
        }
      }

      if (uiChromeStore.isFreeformDimensioningMode) {
        final hasLength = uiChromeStore.freeformWallLengths.containsKey(wall.id);
        final labelText = hasLength
            ? '${uiChromeStore.freeformWallLengths[wall.id]!.round()} мм'
            : '? мм';
        final mid = (wall.start + wall.end) * 0.5;
        final tp = textCache.getOrLayout(
          text: labelText,
          fontSize: 11.5 / CadTextPainterCache.quantizeScale(canvasScale),
          colorArgb: 0xFFFFFFFF,
          fontWeight: FontWeight.bold,
        );
        final bgPaint = Paint()
          ..color = hasLength ? const Color(0xFF10B981) : const Color(0xFFF59E0B);
        final badgeRect = Rect.fromCenter(
          center: Offset(mid.x, mid.y),
          width: tp.width + 14.0 / canvasScale,
          height: tp.height + 8.0 / canvasScale,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(badgeRect, Radius.circular(6.0 / canvasScale)),
          bgPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(badgeRect, Radius.circular(6.0 / canvasScale)),
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2 / canvasScale,
        );
        tp.paint(canvas, Offset(mid.x - tp.width * 0.5, mid.y - tp.height * 0.5));
      } else if (layers.showDimensionsLayer) {
        DimensionPainter.paintWallDimensionBadge(
          canvas,
          wall,
          deductions,
          canvasScale,
          doc.unitFormat,
          textCache,
        );
      }
    }

    // 7. Custom dimensions
    if (layers.showDimensionsLayer) {
      for (final dim in doc.customDimensions) {
        final isSel = selectedDimensionIds.contains(dim.id) ||
            selectedDimension?.id == dim.id;
        DimensionPainter.paintCustomDimension(
          canvas,
          Offset(dim.start.x, dim.start.y),
          Offset(dim.end.x, dim.end.y),
          canvasScale: canvasScale,
          unitFormat: doc.unitFormat,
          textCache: textCache,
          isSelected: isSel,
        );
      }
    }

    // 8. Active drawing preview (honoring live numeric HUD input when typed!)
    if (viewportStore.previewStart != null && viewportStore.previewEnd != null) {
      final pStart = viewportStore.previewStart!;
      Offset pEnd = viewportStore.previewEnd!;
      if (viewportStore.hasNumericInput) {
        pEnd = _computeNumericPreviewEnd(
          pStart,
          pEnd,
          uiChromeStore.selectedTool,
          doc.unitFormat,
        );
      }
      if (uiChromeStore.selectedTool == EditorTool.drawWall) {
        DimensionPainter.paintWallPreview(
          canvas,
          pStart,
          pEnd,
          uiChromeStore.currentThicknessCm,
          canvasScale,
          doc.unitFormat,
          textCache,
        );
      } else if (uiChromeStore.selectedTool == EditorTool.drawDimension) {
        DimensionPainter.paintCustomDimension(
          canvas,
          pStart,
          pEnd,
          canvasScale: canvasScale,
          unitFormat: doc.unitFormat,
          textCache: textCache,
          isPreview: true,
        );
      } else if (uiChromeStore.selectedTool == EditorTool.drawRoomBox) {
        DimensionPainter.paintRoomBoxPreview(
          canvas,
          Rect.fromPoints(pStart, pEnd),
          uiChromeStore.currentThicknessCm,
          canvasScale,
          textCache,
        );
      } else if (uiChromeStore.selectedTool == EditorTool.drawHeatedFloorZone) {
        EngineeringPainter.paintHeatedFloorZonePreview(
          canvas,
          Rect.fromPoints(pStart, pEnd),
          canvasScale: canvasScale,
          isDarkTheme: isDarkTheme,
          textCache: textCache,
        );
      } else if (uiChromeStore.pendingEngineeringPreset != null) {
        EngineeringPainter.paintPipePreview(
          canvas,
          start: pStart,
          end: pEnd,
          kind: uiChromeStore.pendingEngineeringPreset!.kind,
          canvasScale: canvasScale,
          unitFormat: doc.unitFormat,
          isDarkTheme: isDarkTheme,
          textCache: textCache,
        );
      }
    }

    // 9. Openings dynamic overlays & dimensions
    for (final op in doc.openings) {
      if (!isStatusVisibleInPhase(op.status, phaseFilter)) continue;
      final binding = derived.openingBindings[op.id];
      final host = binding?.hostWall;
      if (host != null && !isStatusVisibleInPhase(host.status, phaseFilter)) {
        continue;
      }
      final isSel = selectedOpening?.id == op.id ||
          selectionStore.selectedOpeningIds.contains(op.id);
      WallOpeningPainter.paintDynamicOverlay(
        canvas,
        op,
        host,
        binding?.plusYIsInterior ?? false,
        isSel,
        canvasScale,
        isDarkTheme,
        doc.unitFormat,
        textCache,
      );
      if (layers.showDimensionsLayer && host != null) {
        DimensionPainter.paintOpeningDimensions(
          canvas,
          op,
          host,
          canvasScale,
          doc.unitFormat,
          textCache,
        );
      }
    }

    // 9b. Engineering Systems (VK, Heated Floor, HVAC)
    EngineeringPainter.paint(
      canvas,
      doc,
      canvasScale: canvasScale,
      isDarkTheme: isDarkTheme,
      phaseFilter: phaseFilter,
      textCache: textCache,
      selectedEngineeringIds: selectionStore.selectedEngineeringIds,
      selectedHeatedFloorIds: selectionStore.selectedHeatedFloorIds,
    );

    // 10. Electrical items, cable routing, switch links & preview
    if (layers.showElectricalLayer) {
      ElectricalPainter.paintCableRoutingAndLinks(
        canvas,
        doc,
        proReport: derived.electricalProReport,
        showCableRouting: layers.showCableRouting,
        showSwitchLinks: layers.showSwitchLinks,
        selectedElectricalId: selectedElectricalItem?.id,
        canvasScale: canvasScale,
        isDarkTheme: isDarkTheme,
        textCache: textCache,
      );
      for (final item in doc.electricalItems) {
        final isSel = selectedElectricalItem?.id == item.id ||
            selectedElectricalIds.contains(item.id);
        ElectricalPainter.paintItem(
          canvas,
          item,
          isSelected: isSel,
          isDarkTheme: isDarkTheme,
          canvasScale: canvasScale,
          unitFormat: doc.unitFormat,
          showDimensionsLayer: layers.showDimensionsLayer,
          showSocketDimensions: layers.showSocketDimensions,
          showLightDimensions: layers.showLightDimensions,
          showElectricalLabels: layers.showElectricalLabels,
          derivedCache: derived,
          textCache: textCache,
        );
      }
      if (uiChromeStore.pendingElectricalPreset != null &&
          viewportStore.electricalPreviewPos != null) {
        ElectricalPainter.paintPlacementPreview(
          canvas,
          uiChromeStore.pendingElectricalPreset!,
          viewportStore.electricalPreviewPos!,
          walls: visibleWalls,
          canvasScale: canvasScale,
          isDarkTheme: isDarkTheme,
          unitFormat: doc.unitFormat,
          textCache: textCache,
        );
      }
    }

    // 11. Zone center badges
    if (layers.showZonesLayer) {
      final zScale =
          CadTextPainterCache.quantizeScale(canvasScale, min: 0.6, max: 1.8);
      for (final zone in doc.zones) {
        final center = Offset(zone.visualCenter.x, zone.visualCenter.y);
        final tp = textCache.getOrLayoutRich(
          cacheKey: (
            'zone_badge',
            zone.id,
            zone.name,
            zone.areaSqM.toStringAsFixed(2),
            (zScale * 20).round(),
          ),
          span: TextSpan(
            children: [
              TextSpan(
                text: '${zone.name}\n',
                style: TextStyle(
                  color: const Color(0xFF1E293B),
                  fontSize: 13 / zScale,
                  fontWeight: FontWeight.w800,
                ),
              ),
              TextSpan(
                text: '${zone.areaSqM.toStringAsFixed(2)} м²',
                style: TextStyle(
                  color: const Color(0xFFB45309),
                  fontSize: 12.5 / zScale,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
        final bg = Rect.fromCenter(
          center: center,
          width: tp.width + 18 / canvasScale,
          height: tp.height + 10 / canvasScale,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(bg, Radius.circular(10 / canvasScale)),
          Paint()..color = Colors.white.withValues(alpha: 0.92),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(bg, Radius.circular(10 / canvasScale)),
          Paint()
            ..color = Color(zone.colorArgb).withValues(alpha: 0.9)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0 / canvasScale,
        );
        tp.paint(
          canvas,
          Offset(center.dx - tp.width / 2, center.dy - tp.height / 2),
        );
      }
    }

    // 12. Boundary zone edit handles
    if (editingZone != null) {
      for (final pt in editingZone.polygon) {
        final ptOff = Offset(pt.x, pt.y);
        canvas.drawCircle(
          ptOff,
          9 / canvasScale,
          Paint()..color = const Color(0xFF10B981),
        );
        canvas.drawCircle(
          ptOff,
          9 / canvasScale,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5 / canvasScale,
        );
      }
    }

    // 13. Snap highlight
    if (viewportStore.snappedPointHighlight != null) {
      final sp = viewportStore.snappedPointHighlight!;
      canvas.drawCircle(
        sp,
        11 / canvasScale,
        Paint()
          ..color = const Color(0xFF10B981)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 / canvasScale,
      );
      canvas.drawRect(
        Rect.fromCenter(
          center: sp,
          width: 10 / canvasScale,
          height: 10 / canvasScale,
        ),
        Paint()
          ..color = const Color(0xFF10B981)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 / canvasScale,
      );
    }

    // 14. Constructive ceiling beams & selection highlights
    final primaryConsId = selectionStore.primaryConstructiveId;
    final selectedConsIds = selectionStore.selectedConstructiveIds;
    for (final c in doc.constructiveElements) {
      if (!isStatusVisibleInPhase(c.status, phaseFilter)) continue;
      final poly = c.toFootprintPolygon().map((p) => Offset(p.x, p.y)).toList();
      if (poly.length < 3) continue;
      final isSel = primaryConsId == c.id || selectedConsIds.contains(c.id);
      if (c.kind == ConstructiveKind.ceilingBeam) {
        final beamPaint = Paint()
          ..color = isSel ? const Color(0xFF0D99FF) : const Color(0xFFF59E0B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (isSel ? 2.4 : 1.6) / canvasScale;
        for (int i = 0; i < poly.length; i++) {
          DimensionPainter.paintDashedLine(
            canvas,
            poly[i],
            poly[(i + 1) % poly.length],
            beamPaint,
            canvasScale,
          );
        }
        final tp = textCache.getOrLayout(
          text: c.name,
          fontSize: 9.0 / qScale,
          colorArgb: 0xFFD97706,
          fontWeight: FontWeight.bold,
        );
        tp.paint(
          canvas,
          Offset(c.position.x - tp.width / 2, c.position.y - tp.height / 2),
        );
      } else if (isSel) {
        canvas.drawPath(
          Path()..addPolygon(poly, true),
          Paint()
            ..color = const Color(0xFF0D99FF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6 / canvasScale,
        );
      }
    }

    // 15. Validation collision & ergonomics overlays
    for (final issue in derived.validationIssues) {
      if (issue.code.startsWith('door_') && issue.highlightPolygon.length >= 3) {
        final pts = [
          for (final v in issue.highlightPolygon) Offset(v.x, v.y),
        ];
        final p = Path()..addPolygon(pts, true);
        canvas.drawPath(
          p,
          Paint()..color = const Color(0xFFEF4444).withValues(alpha: 0.16),
        );
        final stroke = Paint()
          ..color = const Color(0xFFEF4444)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 / canvasScale;
        for (int i = 0; i < pts.length; i++) {
          DimensionPainter.paintDashedLine(
            canvas,
            pts[i],
            pts[(i + 1) % pts.length],
            stroke,
            canvasScale,
          );
        }
      } else if (issue.code == 'narrow_passage' &&
          issue.highlightSegmentA != null &&
          issue.highlightSegmentB != null) {
        final a = Offset(issue.highlightSegmentA!.x, issue.highlightSegmentA!.y);
        final b = Offset(issue.highlightSegmentB!.x, issue.highlightSegmentB!.y);
        DimensionPainter.paintDashedLine(
          canvas,
          a,
          b,
          Paint()
            ..color = const Color(0xFFF97316)
            ..strokeWidth = 2.2 / canvasScale,
          canvasScale,
        );
      } else if (issue.code == 'pue_wet_zone' || issue.code == 'blocked_socket') {
        final c = Offset(issue.worldPosition.x, issue.worldPosition.y);
        canvas.drawCircle(
          c,
          14.0 / canvasScale,
          Paint()
            ..color = issue.code == 'pue_wet_zone'
                ? const Color(0xFFEF4444)
                : const Color(0xFFF59E0B)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2 / canvasScale,
        );
      }
    }

    // 16. Underlay 2-point calibration overlay
    if (uiChromeStore.isCalibratingUnderlay) {
      final ptA = uiChromeStore.underlayCalibPointAWorld;
      final ptB = uiChromeStore.underlayCalibPointBWorld ??
          viewportStore.cursorWorldPos;
      if (ptA != null) {
        canvas.drawCircle(
          ptA,
          8.0 / canvasScale,
          Paint()..color = const Color(0xFF10B981),
        );
        if (ptB != null) {
          DimensionPainter.paintDashedLine(
            canvas,
            ptA,
            ptB,
            Paint()
              ..color = const Color(0xFF10B981)
              ..strokeWidth = 2.2 / canvasScale,
            canvasScale,
          );
          canvas.drawCircle(
            ptB,
            7.0 / canvasScale,
            Paint()..color = const Color(0xFF0D99FF),
          );
        }
      }
    }

    // 17. Marquee selection box
    final marquee = selectionStore.marqueeRect;
    if (marquee != null) {
      final isLtr = selectionStore.isMarqueeLeftToRight;
      final Color marqueeColor =
          isLtr ? const Color(0xFF0D99FF) : const Color(0xFF10B981);
      canvas.drawRect(
        marquee,
        Paint()..color = marqueeColor.withValues(alpha: 0.16),
      );
      canvas.drawRect(
        marquee,
        Paint()
          ..color = marqueeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / canvasScale,
      );

      final label = isLtr ? 'Выделение: Всё' : 'Выделение: Только мебель';
      final tp = textCache.getOrLayout(
        text: label,
        fontSize: 10.0 / qScale,
        colorArgb: 0xFFFFFFFF,
        fontWeight: FontWeight.bold,
      );
      final lblRect = Rect.fromLTWH(
        marquee.left + 4 / canvasScale,
        marquee.top + 4 / canvasScale,
        tp.width + 4 / canvasScale,
        tp.height + 2 / canvasScale,
      );
      canvas.drawRect(
        lblRect,
        Paint()..color = marqueeColor.withValues(alpha: 0.85),
      );
      tp.paint(canvas, Offset(lblRect.left + 2 / canvasScale, lblRect.top + 1 / canvasScale));
    }

    canvas.restore();
  }

  Offset _computeNumericPreviewEnd(
    Offset start,
    Offset currentEnd,
    EditorTool tool,
    UnitFormat unit,
  ) {
    if (tool == EditorTool.drawRoomBox ||
        tool == EditorTool.drawHeatedFloorZone) {
      final rawW = viewportStore.parseNumericPrimary();
      final rawH = viewportStore.parseNumericSecondary();
      final delta = currentEnd - start;
      final signX = delta.dx < -1e-3 ? -1.0 : 1.0;
      final signY = delta.dy < -1e-3 ? -1.0 : 1.0;
      final wM = (rawW != null && rawW > 0)
          ? UnitFormatter.parseInputToMeters(
              viewportStore.numericPrimaryBuffer,
              unit,
            )
          : null;
      final hM = (rawH != null && rawH > 0)
          ? UnitFormatter.parseInputToMeters(
              viewportStore.numericSecondaryBuffer,
              unit,
            )
          : null;
      final wCm = wM != null ? wM * 100.0 : math.max(10.0, delta.dx.abs());
      final hCm = hM != null ? hM * 100.0 : math.max(10.0, delta.dy.abs());
      return start + Offset(signX * wCm, signY * hCm);
    }

    final rawLen = viewportStore.parseNumericPrimary();
    final rawAngle = viewportStore.parseNumericSecondary();
    final delta = currentEnd - start;
    final lenM = (rawLen != null && rawLen > 0)
        ? UnitFormatter.parseInputToMeters(
            viewportStore.numericPrimaryBuffer,
            unit,
          )
        : null;
    final lenCm = lenM != null
        ? lenM * 100.0
        : (delta.distance > 1.0 ? delta.distance : 100.0);
    final angleRad = rawAngle != null
        ? rawAngle * math.pi / 180.0
        : (delta.distance > 1e-3 ? math.atan2(delta.dy, delta.dx) : 0.0);
    return start + Offset(math.cos(angleRad), math.sin(angleRad)) * lenCm;
  }

  @override
  bool shouldRepaint(covariant Cad2DPainter oldDelegate) {
    return oldDelegate._docRev != _docRev ||
        oldDelegate._vpTick != _vpTick ||
        oldDelegate._selVer != _selVer ||
        oldDelegate._uiVer != _uiVer ||
        oldDelegate._assetEpoch != _assetEpoch ||
        oldDelegate._underlayEpoch != _underlayEpoch ||
        oldDelegate._layerStateMask != _layerStateMask;
  }
}
