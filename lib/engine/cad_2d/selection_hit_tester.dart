import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import '../../core/geometry/polygon_ops.dart';
import '../../core/geometry/segment_ops.dart';
import '../../core/geometry/topology_ops.dart';
import '../../core/geometry/vec2.dart';
import '../../domain/commands/wall_commands.dart';
import '../../domain/models/constructive_element.dart';
import '../../domain/models/dimension_line.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/electrical_item.dart';
import '../../domain/models/engineering_item.dart';
import '../../domain/models/interior_object.dart';
import '../../domain/models/project_document.dart';
import '../../domain/models/room_zone.dart';
import '../../domain/models/wall.dart';
import '../../domain/models/wall_opening.dart';
import 'cad_2d_painter.dart' show CadDerivedGeometryCache;

sealed class CadTapHitResult {
  const CadTapHitResult();
}

class HitZoneVertexInsert extends CadTapHitResult {
  final RoomZone zone;
  final int insertAfterIndex;
  final Offset projectedPt;

  const HitZoneVertexInsert({
    required this.zone,
    required this.insertAfterIndex,
    required this.projectedPt,
  });
}

class HitElectricalDistanceBadge extends CadTapHitResult {
  final ElectricalItem item;

  const HitElectricalDistanceBadge(this.item);
}

class HitLightDistanceBadge extends CadTapHitResult {
  final ElectricalItem item;
  final ({Wall wall, Offset proj, double distCm}) wallInfo;

  const HitLightDistanceBadge(this.item, this.wallInfo);
}

class HitElectricalItem extends CadTapHitResult {
  final ElectricalItem item;
  final int index;

  const HitElectricalItem(this.item, this.index);
}

class HitCustomDimension extends CadTapHitResult {
  final CustomDimensionLine dimension;
  final int index;

  const HitCustomDimension(this.dimension, this.index);
}

class HitOpening extends CadTapHitResult {
  final WallOpening opening;
  final int index;

  const HitOpening(this.opening, this.index);
}

class HitInteriorObject extends CadTapHitResult {
  final InteriorObject object;
  final int index;

  const HitInteriorObject(this.object, this.index);
}

class HitConstructiveElement extends CadTapHitResult {
  final ConstructiveElement element;
  final int index;

  const HitConstructiveElement(this.element, this.index);
}

class HitEngineeringItem extends CadTapHitResult {
  final EngineeringItem item;
  final int index;

  const HitEngineeringItem(this.item, this.index);
}

class HitHeatedFloorZone extends CadTapHitResult {
  final HeatedFloorZone zone;
  final int index;

  const HitHeatedFloorZone(this.zone, this.index);
}

class HitWallDimensionBadge extends CadTapHitResult {
  final Wall wall;
  final int index;

  const HitWallDimensionBadge(this.wall, this.index);
}

class HitWallBody extends CadTapHitResult {
  final Wall wall;
  final int index;

  const HitWallBody(this.wall, this.index);
}

class HitRoomZone extends CadTapHitResult {
  final RoomZone zone;
  final int index;

  const HitRoomZone(this.zone, this.index);
}

class HitEmptyCanvas extends CadTapHitResult {
  const HitEmptyCanvas();
}

sealed class CadDragHitResult {
  const CadDragHitResult();
}

class HitZoneVertexDrag extends CadDragHitResult {
  final RoomZone zone;
  final int vertexIndex;

  const HitZoneVertexDrag(this.zone, this.vertexIndex);
}

class HitDragElectrical extends CadDragHitResult {
  final ElectricalItem item;

  const HitDragElectrical(this.item);
}

class HitDragOpening extends CadDragHitResult {
  final WallOpening opening;

  const HitDragOpening(this.opening);
}

class HitDragObject extends CadDragHitResult {
  final InteriorObject object;

  const HitDragObject(this.object);
}

class HitDragConstructive extends CadDragHitResult {
  final ConstructiveElement element;

  const HitDragConstructive(this.element);
}

class HitDragEngineering extends CadDragHitResult {
  final EngineeringItem item;

  const HitDragEngineering(this.item);
}

class HitDragCorner extends CadDragHitResult {
  final Offset corner;
  final List<CornerHandle> handles;

  const HitDragCorner(this.corner, this.handles);
}

class HitBadgeNoOp extends CadDragHitResult {
  const HitBadgeNoOp();
}

class HitStartMarquee extends CadDragHitResult {
  const HitStartMarquee();
}

class MarqueeSelectionResult {
  final Set<String> wallIds;
  final Set<String> openingIds;
  final Set<String> objectIds;
  final Set<String> electricalIds;
  final Set<String> dimensionIds;
  final Set<String> constructiveIds;
  final Set<String> engineeringIds;
  final Set<String> heatedFloorIds;

  const MarqueeSelectionResult({
    this.wallIds = const {},
    this.openingIds = const {},
    this.objectIds = const {},
    this.electricalIds = const {},
    this.dimensionIds = const {},
    this.constructiveIds = const {},
    this.engineeringIds = const {},
    this.heatedFloorIds = const {},
  });
}

abstract final class SelectionHitTester {
  static bool _isEngineeringVisible(
    EngineeringItem item,
    ProjectDocument doc,
    RenovationPhaseFilter phaseFilter,
  ) {
    if (!isStatusVisibleInPhase(item.status, phaseFilter)) return false;
    final layers = doc.layerSettings;
    return switch (item.system) {
      EngineeringSystem.plumbing => layers.showPlumbingLayer,
      EngineeringSystem.heatedFloor => layers.showHeatedFloorLayer,
      EngineeringSystem.hvac => layers.showHvacLayer,
    };
  }

  static bool _hitEngineeringItem(
    EngineeringItem item,
    Offset worldPos,
    double canvasScale,
  ) {
    final wVec = Vec2(worldPos.dx, worldPos.dy);
    if (item.endPosition != null) {
      final d = SegmentOps.distanceToSegment(
        wVec,
        item.position,
        item.endPosition!,
      );
      return d < 18.0 / canvasScale;
    }
    if (item.kind == EngineeringKind.radiator) {
      final dx = worldPos.dx - item.position.x;
      final dy = worldPos.dy - item.position.y;
      final rad = item.rotationDeg * math.pi / 180.0;
      final cosR = math.cos(rad);
      final sinR = math.sin(rad);
      final lx = dx * cosR + dy * sinR;
      final ly = -dx * sinR + dy * cosR;
      return lx.abs() <= 44.0 + 8.0 / canvasScale &&
          ly.abs() <= 10.0 + 8.0 / canvasScale;
    }
    return (Offset(item.position.x, item.position.y) - worldPos).distance <
        20.0 / canvasScale;
  }
  static Offset _socketBadgeCenterAtScale({
    required Offset proj,
    required Offset roomDir,
    required Offset cornerCenter,
    required double halfThick,
    required double canvasScale,
  }) {
    final double r = 8.5 / canvasScale.clamp(0.6, 2.0);
    final cornerFace = cornerCenter + roomDir * halfThick;
    final socketFace = proj + roomDir * halfThick;
    final dimOffset = roomDir * (r + 18.0 / canvasScale);
    final dimP1 = cornerFace + dimOffset;
    final dimP2 = socketFace + dimOffset;
    return Offset((dimP1.dx + dimP2.dx) / 2.0, (dimP1.dy + dimP2.dy) / 2.0);
  }

  static CadTapHitResult hitTestTap({
    required Offset worldPos,
    required double canvasScale,
    required ProjectDocument doc,
    required CadDerivedGeometryCache derivedCache,
    RoomZone? editingBoundaryZone,
    RenovationPhaseFilter phaseFilter = RenovationPhaseFilter.all,
  }) {
    if (derivedCache.cachedRevision < 0 ||
        derivedCache.cachedPhaseFilter != phaseFilter) {
      derivedCache.ensureUpdated(
        doc,
        derivedCache.cachedRevision < 0 ? 0 : derivedCache.cachedRevision,
        phaseFilter: phaseFilter,
      );
    }

    final layers = doc.layerSettings;

    if (editingBoundaryZone != null) {
      final poly = editingBoundaryZone.polygon;
      for (int i = 0; i < poly.length; i++) {
        final p1 = poly[i];
        final p2 = poly[(i + 1) % poly.length];
        final proj = SegmentOps.projectPointOnSegment(
          Vec2(worldPos.dx, worldPos.dy),
          p1,
          p2,
        );
        final projOff = Offset(proj.x, proj.y);
        if ((worldPos - projOff).distance < 20.0 / canvasScale) {
          return HitZoneVertexInsert(
            zone: editingBoundaryZone,
            insertAfterIndex: i,
            projectedPt: projOff,
          );
        }
      }
      return const HitEmptyCanvas();
    }

    if (layers.showElectricalLayer) {
      if (layers.showDimensionsLayer && layers.showSocketDimensions) {
        for (int i = doc.electricalItems.length - 1; i >= 0; i--) {
          final item = doc.electricalItems[i];
          if (item.type == ElectricalType.light) continue;
          final base = derivedCache.electricalWallBindingsBase[item.id];
          if (base != null) {
            final cornerCenter = base.fromStart
                ? Offset(base.wall.start.x, base.wall.start.y)
                : Offset(base.wall.end.x, base.wall.end.y);
            final halfThick = base.side >= 0
                ? base.wall.halfSideACm
                : base.wall.halfSideBCm;
            final badgeCenter = _socketBadgeCenterAtScale(
              proj: Offset(base.proj.x, base.proj.y),
              roomDir: Offset(base.roomDir.x, base.roomDir.y),
              cornerCenter: cornerCenter,
              halfThick: halfThick,
              canvasScale: canvasScale,
            );
            if ((worldPos - badgeCenter).distance < 24.0 / canvasScale) {
              return HitElectricalDistanceBadge(item);
            }
          }
        }
      }

      if (layers.showDimensionsLayer && layers.showLightDimensions) {
        for (int i = doc.electricalItems.length - 1; i >= 0; i--) {
          final item = doc.electricalItems[i];
          if (item.type != ElectricalType.light) continue;
          final nearestWalls =
              derivedCache.lightNearestWalls[item.id] ?? const [];
          for (final wInfo in nearestWalls) {
            final midPt = Offset(
              (item.position.x + wInfo.proj.dx) / 2.0,
              (item.position.y + wInfo.proj.dy) / 2.0,
            );
            if ((worldPos - midPt).distance < 22.0 / canvasScale) {
              return HitLightDistanceBadge(item, wInfo);
            }
          }
        }
      }

      for (int i = doc.electricalItems.length - 1; i >= 0; i--) {
        final item = doc.electricalItems[i];
        final itemOff = Offset(item.position.x, item.position.y);
        if ((itemOff - worldPos).distance < 24.0 / canvasScale) {
          return HitElectricalItem(item, i);
        }
      }
    }

    if (layers.showDimensionsLayer) {
      for (int i = doc.customDimensions.length - 1; i >= 0; i--) {
        final dim = doc.customDimensions[i];
        final proj = SegmentOps.projectPointOnSegment(
          Vec2(worldPos.dx, worldPos.dy),
          dim.start,
          dim.end,
        );
        if ((worldPos - Offset(proj.x, proj.y)).distance < 22.0 / canvasScale) {
          return HitCustomDimension(dim, i);
        }
      }
    }

    for (int i = doc.engineeringItems.length - 1; i >= 0; i--) {
      final item = doc.engineeringItems[i];
      if (!_isEngineeringVisible(item, doc, phaseFilter)) continue;
      if (_hitEngineeringItem(item, worldPos, canvasScale)) {
        return HitEngineeringItem(item, i);
      }
    }

    for (int i = doc.openings.length - 1; i >= 0; i--) {
      final op = doc.openings[i];
      if (!isStatusVisibleInPhase(op.status, phaseFilter)) continue;
      final hw = doc.resolveOpeningHostWall(op);
      if (hw != null && !isStatusVisibleInPhase(hw.status, phaseFilter)) {
        continue;
      }
      if ((Offset(op.position.x, op.position.y) - worldPos).distance <
          math.max(op.widthMeters * 50.0, 25.0 / canvasScale)) {
        return HitOpening(op, i);
      }
    }

    for (int i = doc.objects.length - 1; i >= 0; i--) {
      final obj = doc.objects[i];
      if ((Offset(obj.position.x, obj.position.y) - worldPos).distance <
          math.max(obj.widthMeters, obj.depthMeters) * 50.0) {
        return HitInteriorObject(obj, i);
      }
    }

    for (int i = doc.constructiveElements.length - 1; i >= 0; i--) {
      final c = doc.constructiveElements[i];
      if (!isStatusVisibleInPhase(c.status, phaseFilter)) continue;
      final hitRadius = math.max(c.widthCm, c.depthCm) * 0.55 + 8.0 / canvasScale;
      if ((Offset(c.position.x, c.position.y) - worldPos).distance < hitRadius) {
        return HitConstructiveElement(c, i);
      }
    }

    if (layers.showDimensionsLayer) {
      for (int i = 0; i < doc.walls.length; i++) {
        final w = doc.walls[i];
        if (!isStatusVisibleInPhase(w.status, phaseFilter)) continue;
        final wStart = Offset(w.start.x, w.start.y);
        final wEnd = Offset(w.end.x, w.end.y);
        final axialLenPx = (wEnd - wStart).distance;
        if (axialLenPx >= 1.0) {
          final dir = (wEnd - wStart) / axialLenPx;
          final (startDed, endDed) =
              derivedCache.wallDeductionsById[w.id] ?? (0.0, 0.0);
          final innerStart = wStart + dir * startDed;
          final innerEnd = wEnd - dir * endDed;
          final badgeMid = Offset(
            (innerStart.dx + innerEnd.dx) / 2.0,
            (innerStart.dy + innerEnd.dy) / 2.0,
          );
          if ((worldPos - badgeMid).distance < 28.0 / canvasScale) {
            return HitWallDimensionBadge(w, i);
          }
        }
      }
    }

    for (int i = 0; i < doc.walls.length; i++) {
      final w = doc.walls[i];
      if (!isStatusVisibleInPhase(w.status, phaseFilter)) continue;
      final dist = TopologyOps.distanceToWall(
        Vec2(worldPos.dx, worldPos.dy),
        w.toGeo(),
      );
      if (dist < math.max(w.thicknessCm / 2.0 + 4.0, 18.0 / canvasScale)) {
        return HitWallBody(w, i);
      }
    }

    if (layers.showHeatedFloorLayer) {
      final wVec = Vec2(worldPos.dx, worldPos.dy);
      for (int i = doc.heatedFloorZones.length - 1; i >= 0; i--) {
        final hf = doc.heatedFloorZones[i];
        final hitThermostat = hf.thermostatPosition != null &&
            (Offset(hf.thermostatPosition!.x, hf.thermostatPosition!.y) -
                        worldPos)
                    .distance <
                18.0 / canvasScale;
        if (hitThermostat ||
            (hf.polygon.length >= 3 &&
                PolygonOps.pointInPolygon(wVec, hf.polygon))) {
          return HitHeatedFloorZone(hf, i);
        }
      }
    }

    if (layers.showZonesLayer) {
      final wVec = Vec2(worldPos.dx, worldPos.dy);
      for (int i = doc.zones.length - 1; i >= 0; i--) {
        final z = doc.zones[i];
        if (z.containsPoint(wVec) ||
            (Offset(z.visualCenter.x, z.visualCenter.y) - worldPos).distance <
                45.0 / canvasScale) {
          return HitRoomZone(z, i);
        }
      }
    }

    return const HitEmptyCanvas();
  }

  static CadDragHitResult hitTestDragStart({
    required Offset worldPos,
    required double canvasScale,
    required ProjectDocument doc,
    required CadDerivedGeometryCache derivedCache,
    RoomZone? editingBoundaryZone,
    RenovationPhaseFilter phaseFilter = RenovationPhaseFilter.all,
  }) {
    if (derivedCache.cachedRevision < 0 ||
        derivedCache.cachedPhaseFilter != phaseFilter) {
      derivedCache.ensureUpdated(
        doc,
        derivedCache.cachedRevision < 0 ? 0 : derivedCache.cachedRevision,
        phaseFilter: phaseFilter,
      );
    }

    final layers = doc.layerSettings;

    if (editingBoundaryZone != null) {
      for (int i = 0; i < editingBoundaryZone.polygon.length; i++) {
        final pt = editingBoundaryZone.polygon[i];
        if ((Offset(pt.x, pt.y) - worldPos).distance < 28.0 / canvasScale) {
          return HitZoneVertexDrag(editingBoundaryZone, i);
        }
      }
    }

    if (layers.showElectricalLayer) {
      for (final item in doc.electricalItems.reversed) {
        if ((Offset(item.position.x, item.position.y) - worldPos).distance <
            24.0 / canvasScale) {
          return HitDragElectrical(item);
        }
      }
    }

    for (final item in doc.engineeringItems.reversed) {
      if (!_isEngineeringVisible(item, doc, phaseFilter)) continue;
      if (_hitEngineeringItem(item, worldPos, canvasScale)) {
        return HitDragEngineering(item);
      }
    }

    for (final op in doc.openings.reversed) {
      if (!isStatusVisibleInPhase(op.status, phaseFilter)) continue;
      final hw = doc.resolveOpeningHostWall(op);
      if (hw != null && !isStatusVisibleInPhase(hw.status, phaseFilter)) {
        continue;
      }
      if ((Offset(op.position.x, op.position.y) - worldPos).distance <
          math.max(op.widthMeters * 50.0, 28.0 / canvasScale)) {
        return HitDragOpening(op);
      }
    }

    for (final obj in doc.objects.reversed) {
      if ((Offset(obj.position.x, obj.position.y) - worldPos).distance <
          math.max(obj.widthMeters, obj.depthMeters) * 50.0) {
        return HitDragObject(obj);
      }
    }

    for (final c in doc.constructiveElements.reversed) {
      if (!isStatusVisibleInPhase(c.status, phaseFilter)) continue;
      final hitR = math.max(c.widthCm, c.depthCm) * 0.55 + 8.0 / canvasScale;
      if ((Offset(c.position.x, c.position.y) - worldPos).distance < hitR) {
        return HitDragConstructive(c);
      }
    }

    for (final w in doc.walls) {
      if (!isStatusVisibleInPhase(w.status, phaseFilter)) continue;
      final wStart = Offset(w.start.x, w.start.y);
      if ((wStart - worldPos).distance < 28.0 / canvasScale) {
        return HitDragCorner(
          wStart,
          MoveCornerCommand.findHandlesAtCorner(doc, w.start),
        );
      }
      final wEnd = Offset(w.end.x, w.end.y);
      if ((wEnd - worldPos).distance < 28.0 / canvasScale) {
        return HitDragCorner(
          wEnd,
          MoveCornerCommand.findHandlesAtCorner(doc, w.end),
        );
      }
    }

    if (layers.showDimensionsLayer &&
        layers.showElectricalLayer &&
        layers.showSocketDimensions) {
      for (final item in doc.electricalItems) {
        if (item.type == ElectricalType.light) continue;
        final base = derivedCache.electricalWallBindingsBase[item.id];
        if (base != null) {
          final cornerCenter = base.fromStart
              ? Offset(base.wall.start.x, base.wall.start.y)
              : Offset(base.wall.end.x, base.wall.end.y);
          final halfThick = base.side >= 0
              ? base.wall.halfSideACm
              : base.wall.halfSideBCm;
          final badgeCenter = _socketBadgeCenterAtScale(
            proj: Offset(base.proj.x, base.proj.y),
            roomDir: Offset(base.roomDir.x, base.roomDir.y),
            cornerCenter: cornerCenter,
            halfThick: halfThick,
            canvasScale: canvasScale,
          );
          if ((badgeCenter - worldPos).distance < 24.0 / canvasScale) {
            return const HitBadgeNoOp();
          }
        }
      }
    }

    return const HitStartMarquee();
  }

  static MarqueeSelectionResult computeMarqueeSelection({
    required Rect marqueeWorld,
    required bool isLeftToRight,
    required double canvasScale,
    required ProjectDocument doc,
    RenovationPhaseFilter phaseFilter = RenovationPhaseFilter.all,
  }) {
    final objectIds = <String>{};
    final dimensionIds = <String>{};
    final electricalIds = <String>{};
    final wallIds = <String>{};
    final openingIds = <String>{};
    final constructiveIds = <String>{};
    final engineeringIds = <String>{};
    final heatedFloorIds = <String>{};

    final rect2 = Rect2(
      marqueeWorld.left,
      marqueeWorld.top,
      marqueeWorld.right,
      marqueeWorld.bottom,
    );

    for (final obj in doc.objects) {
      final objRect = Rect.fromCenter(
        center: Offset(obj.position.x, obj.position.y),
        width: obj.widthMeters * 100.0,
        height: obj.depthMeters * 100.0,
      );
      if (marqueeWorld.overlaps(objRect)) {
        objectIds.add(obj.id);
      }
    }

    for (final dim in doc.customDimensions) {
      if (SegmentOps.segmentIntersectsRect(dim.start, dim.end, rect2)) {
        dimensionIds.add(dim.id);
      }
    }

    if (doc.layerSettings.showElectricalLayer) {
      final inflated = marqueeWorld.inflate(12.0 / canvasScale);
      for (final eItem in doc.electricalItems) {
        final pt = Offset(eItem.position.x, eItem.position.y);
        if (marqueeWorld.contains(pt) || inflated.contains(pt)) {
          electricalIds.add(eItem.id);
        }
      }
    }

    if (isLeftToRight) {
      for (final c in doc.constructiveElements) {
        if (!isStatusVisibleInPhase(c.status, phaseFilter)) continue;
        final cRect = Rect.fromCenter(
          center: Offset(c.position.x, c.position.y),
          width: c.widthCm,
          height: c.depthCm,
        );
        if (marqueeWorld.overlaps(cRect)) {
          constructiveIds.add(c.id);
        }
      }
      for (final w in doc.walls) {
        if (!isStatusVisibleInPhase(w.status, phaseFilter)) continue;
        final wStart = Offset(w.start.x, w.start.y);
        final wEnd = Offset(w.end.x, w.end.y);
        if (marqueeWorld.contains(wStart) ||
            marqueeWorld.contains(wEnd) ||
            SegmentOps.segmentIntersectsRect(w.start, w.end, rect2)) {
          wallIds.add(w.id);
        }
      }
      for (final op in doc.openings) {
        if (!isStatusVisibleInPhase(op.status, phaseFilter)) continue;
        final hw = doc.resolveOpeningHostWall(op);
        if (hw != null && !isStatusVisibleInPhase(hw.status, phaseFilter)) {
          continue;
        }
        final opRect = Rect.fromCenter(
          center: Offset(op.position.x, op.position.y),
          width: op.widthMeters * 100.0,
          height: op.depthCm + 14.0,
        );
        if (marqueeWorld.overlaps(opRect)) {
          openingIds.add(op.id);
        }
      }
      for (final eng in doc.engineeringItems) {
        if (!_isEngineeringVisible(eng, doc, phaseFilter)) continue;
        if (eng.endPosition != null) {
          if (SegmentOps.segmentIntersectsRect(
            eng.position,
            eng.endPosition!,
            rect2,
          )) {
            engineeringIds.add(eng.id);
          }
        } else {
          final pt = Offset(eng.position.x, eng.position.y);
          if (marqueeWorld.inflate(12.0 / canvasScale).contains(pt)) {
            engineeringIds.add(eng.id);
          }
        }
      }
      if (doc.layerSettings.showHeatedFloorLayer) {
        for (final hf in doc.heatedFloorZones) {
          if (hf.polygon.length < 3) continue;
          double minX = hf.polygon[0].x, maxX = hf.polygon[0].x;
          double minY = hf.polygon[0].y, maxY = hf.polygon[0].y;
          for (final p in hf.polygon) {
            if (p.x < minX) minX = p.x;
            if (p.x > maxX) maxX = p.x;
            if (p.y < minY) minY = p.y;
            if (p.y > maxY) maxY = p.y;
          }
          if (marqueeWorld.overlaps(Rect.fromLTRB(minX, minY, maxX, maxY))) {
            heatedFloorIds.add(hf.id);
          }
        }
      }
    }

    return MarqueeSelectionResult(
      wallIds: wallIds,
      openingIds: openingIds,
      objectIds: objectIds,
      electricalIds: electricalIds,
      dimensionIds: dimensionIds,
      constructiveIds: constructiveIds,
      engineeringIds: engineeringIds,
      heatedFloorIds: heatedFloorIds,
    );
  }
}
