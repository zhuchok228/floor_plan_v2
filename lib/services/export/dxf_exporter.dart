import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/geometry/topology_ops.dart';
import '../../core/geometry/vec2.dart';
import '../../core/geometry/wall_deductions.dart';
import '../../core/units/unit_formatter.dart';
import '../../domain/models/constructive_element.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/project_document.dart';

/// Pure-Dart ASCII AutoCAD DXF (`AC1015` / AutoCAD 2000) exporter.
///
/// World units in [ProjectDocument] are centimeters (`1 px = 1 cm`) with +Y down.
/// Exported DXF uses millimeters (`1 DXF unit = 1 mm`, `$INSUNITS = 4`) with
/// +Y up (`x_mm = x_cm * 10`, `y_mm = -y_cm * 10`).
abstract final class DxfExporter {
  static const List<({String name, int aciColor, String ltype})> layers = [
    (name: 'A-WALL', aciColor: 7, ltype: 'CONTINUOUS'),
    (name: 'A-DOOR', aciColor: 30, ltype: 'CONTINUOUS'),
    (name: 'A-WIND', aciColor: 4, ltype: 'CONTINUOUS'),
    (name: 'A-FURN', aciColor: 3, ltype: 'CONTINUOUS'),
    (name: 'E-ELEC', aciColor: 1, ltype: 'CONTINUOUS'),
    (name: 'A-DIMS', aciColor: 8, ltype: 'CONTINUOUS'),
    (name: 'A-AREA', aciColor: 5, ltype: 'CONTINUOUS'),
    (name: 'P-PLUMB', aciColor: 4, ltype: 'CONTINUOUS'),
    (name: 'H-HEAT', aciColor: 30, ltype: 'DASHED'),
    (name: 'M-HVAC', aciColor: 2, ltype: 'CONTINUOUS'),
  ];

  static Uint8List exportBytes(
    ProjectDocument doc, {
    bool includeGrid = false,
  }) {
    return Uint8List.fromList(utf8.encode(export(doc, includeGrid: includeGrid)));
  }

  static String export(
    ProjectDocument doc, {
    bool includeGrid = false,
  }) {
    final buf = StringBuffer();

    final bounds = _computeWorldBoundsCm(doc);
    final extMinX = _dx(bounds.minX);
    final extMinY = _dy(bounds.maxY);
    final extMaxX = _dx(bounds.maxX);
    final extMaxY = _dy(bounds.minY);

    // 1. HEADER SECTION
    _writePair(buf, 0, 'SECTION');
    _writePair(buf, 2, 'HEADER');
    _writePair(buf, 9, r'$ACADVER');
    _writePair(buf, 1, 'AC1015');
    _writePair(buf, 9, r'$INSUNITS');
    _writePair(buf, 70, '4'); // 4 = Millimeters
    _writePair(buf, 9, r'$MEASUREMENT');
    _writePair(buf, 70, '1'); // 1 = Metric
    _writePair(buf, 9, r'$EXTMIN');
    _writePair(buf, 10, _fmt(extMinX));
    _writePair(buf, 20, _fmt(extMinY));
    _writePair(buf, 30, '0.0');
    _writePair(buf, 9, r'$EXTMAX');
    _writePair(buf, 10, _fmt(extMaxX));
    _writePair(buf, 20, _fmt(extMaxY));
    _writePair(buf, 30, '0.0');
    _writePair(buf, 0, 'ENDSEC');

    // 2. TABLES SECTION (LTYPE + LAYER)
    _writePair(buf, 0, 'SECTION');
    _writePair(buf, 2, 'TABLES');

    _writePair(buf, 0, 'TABLE');
    _writePair(buf, 2, 'LTYPE');
    _writePair(buf, 70, '2');
    _writeLType(buf, 'CONTINUOUS', 'Solid line', const []);
    _writeLType(buf, 'DASHED', 'Dashed __ __ __', const [120.0, -60.0]);
    _writePair(buf, 0, 'ENDTAB');

    _writePair(buf, 0, 'TABLE');
    _writePair(buf, 2, 'LAYER');
    _writePair(buf, 70, '${layers.length}');
    for (final l in layers) {
      _writePair(buf, 0, 'LAYER');
      _writePair(buf, 2, l.name);
      _writePair(buf, 70, '0');
      _writePair(buf, 62, '${l.aciColor}');
      _writePair(buf, 6, l.ltype);
    }
    _writePair(buf, 0, 'ENDTAB');
    _writePair(buf, 0, 'ENDSEC');

    // 3. ENTITIES SECTION
    _writePair(buf, 0, 'SECTION');
    _writePair(buf, 2, 'ENTITIES');

    if (includeGrid) {
      final stepCm = math.max(5.0, doc.snapSettings.gridStepCm);
      final gxStart = (bounds.minX / stepCm).floor() * stepCm;
      final gyStart = (bounds.minY / stepCm).floor() * stepCm;
      for (double gx = gxStart; gx <= bounds.maxX; gx += stepCm) {
        _writeLineCm(
          buf,
          'A-DIMS',
          Vec2(gx, bounds.minY),
          Vec2(gx, bounds.maxY),
          aciColor: 9,
        );
      }
      for (double gy = gyStart; gy <= bounds.maxY; gy += stepCm) {
        _writeLineCm(
          buf,
          'A-DIMS',
          Vec2(bounds.minX, gy),
          Vec2(bounds.maxX, gy),
          aciColor: 9,
        );
      }
    }

    // 3a. Room zones (A-AREA)
    for (final z in doc.zones) {
      final poly = z.effectiveFloorPolygon;
      if (poly.length >= 3) {
        _writeLwPolylineCm(buf, 'A-AREA', poly, closed: true);
        for (final hole in z.holes) {
          if (hole.length >= 3) {
            _writeLwPolylineCm(buf, 'A-AREA', hole, closed: true);
          }
        }
        final center = z.visualCenter;
        _writeTextCm(
          buf,
          'A-AREA',
          center,
          '${z.name} (${z.areaSqM.toStringAsFixed(2)} m2)',
          heightMm: 140.0,
        );
      }
    }

    // 3b. Walls (A-WALL) with side deductions / effective thicknesses + arc walls
    final activeWalls = doc.walls
        .where((w) => isStatusVisibleInPhase(w.status, doc.renovationPhaseFilter))
        .toList();
    final wallGeos = activeWalls.map((w) => w.toGeo()).toList();
    for (int i = 0; i < activeWalls.length; i++) {
      final w = activeWalls[i];
      final wGeo = wallGeos[i];
      final int? statusColor = switch (w.status) {
        RenovationStatus.existing => null,
        RenovationStatus.demolish => 1, // Red
        RenovationStatus.newBuild => 3, // Green
      };
      final String? ltype =
          w.status == RenovationStatus.demolish ? 'DASHED' : null;

      if (w.bulgeFactor.abs() >= 1e-4) {
        final arcPts = TopologyOps.tessellateArcPoints(
          w.start,
          w.end,
          w.bulgeFactor,
        );
        final halfA = wGeo.halfSideACm;
        final halfB = wGeo.halfSideBCm;
        final outerA = <Vec2>[];
        final outerB = <Vec2>[];
        for (int k = 0; k < arcPts.length; k++) {
          final info = TopologyOps.pointOnArcAtT(
            w.start,
            w.end,
            w.bulgeFactor,
            k / (arcPts.length - 1),
          );
          outerA.add(info.point + info.normal * halfA);
          outerB.add(info.point - info.normal * halfB);
        }
        _writeLwPolylineCm(
          buf,
          'A-WALL',
          [...outerA, ...outerB.reversed],
          closed: true,
          aciColor: statusColor,
          ltype: ltype,
        );
        continue;
      }

      final vec = w.end - w.start;
      final len = vec.length;
      if (len < 1e-3) continue;
      final dir = vec / len;
      final norm = dir.perp;

      final halfA = wGeo.halfSideACm;
      final halfB = wGeo.halfSideBCm;
      final ded = WallDeductions.calcWallDeductionsBySide(wGeo, wallGeos);

      final sA = math.min(ded.startSideACm, len * 0.48);
      final eA = math.min(ded.endSideACm, len * 0.48);
      final sB = math.min(ded.startSideBCm, len * 0.48);
      final eB = math.min(ded.endSideBCm, len * 0.48);

      final pA1 = w.start + dir * sA + norm * halfA;
      final pA2 = w.end - dir * eA + norm * halfA;
      final pB2 = w.end - dir * eB - norm * halfB;
      final pB1 = w.start + dir * sB - norm * halfB;

      _writeLwPolylineCm(
        buf,
        'A-WALL',
        [pA1, pA2, pB2, pB1],
        closed: true,
        aciColor: statusColor,
        ltype: ltype,
      );

      // Wall internal clear length dimension on A-DIMS
      final clearLenM = WallDeductions.calcWallInternalLength(wGeo, wallGeos);
      if (clearLenM > 0.05) {
        final mid = (w.start + w.end) * 0.5 + norm * (halfA + 24.0);
        final label = UnitFormatter.formatLength(clearLenM, doc.unitFormat);
        final angleDeg = _dxfAngleDegFromVec(dir);
        _writeTextCm(
          buf,
          'A-DIMS',
          mid,
          label,
          heightMm: 110.0,
          rotationDeg: angleDeg,
        );
      }
    }

    // 3b2. Constructive elements (columns, shafts, beams, niches)
    for (final c in doc.constructiveElements) {
      if (!isStatusVisibleInPhase(c.status, doc.renovationPhaseFilter)) continue;
      final poly = c.toFootprintPolygon();
      if (poly.length >= 3) {
        _writeLwPolylineCm(
          buf,
          'A-WALL',
          poly,
          closed: true,
          ltype: c.kind == ConstructiveKind.ceilingBeam ? 'DASHED' : null,
        );
      }
    }

    // 3c. Openings (A-DOOR / A-WIND)
    for (final op in doc.openings) {
      if (!isStatusVisibleInPhase(op.status, doc.renovationPhaseFilter)) {
        continue;
      }
      final hostWall = doc.resolveOpeningHostWall(op);
      if (hostWall != null &&
          !isStatusVisibleInPhase(hostWall.status, doc.renovationPhaseFilter)) {
        continue;
      }
      final wallThickCm =
          hostWall != null ? hostWall.totalEffectiveThicknessCm : op.depthCm;
      final halfW = op.widthMeters * 50.0;
      final halfT = wallThickCm / 2.0;
      final cosR = math.cos(op.rotation);
      final sinR = math.sin(op.rotation);

      Vec2 toWorld(double lx, double ly) => Vec2(
            op.position.x + lx * cosR - ly * sinR,
            op.position.y + lx * sinR + ly * cosR,
          );

      if (op.type == OpeningType.door) {
        // Jamb lines
        _writeLineCm(
          buf,
          'A-DOOR',
          toWorld(-halfW, -halfT),
          toWorld(-halfW, halfT),
        );
        _writeLineCm(
          buf,
          'A-DOOR',
          toWorld(halfW, -halfT),
          toWorld(halfW, halfT),
        );

        // Door leaf & swing arc matching WallOpeningPainter
        final dirX = op.flipHorizontal ? -1.0 : 1.0;
        final dirY = op.flipVertical ? -1.0 : 1.0;
        final hingeLocal = Vec2(-halfW * dirX, 0.0);
        final radiusCm = op.widthMeters * 100.0;
        final tipLocal = Vec2(-halfW * dirX, radiusCm * dirY);
        _writeLineCm(
          buf,
          'A-DOOR',
          toWorld(hingeLocal.x, hingeLocal.y),
          toWorld(tipLocal.x, tipLocal.y),
        );

        final localStartRad = dirX > 0
            ? (dirY > 0 ? 0.0 : -math.pi / 2.0)
            : (dirY > 0 ? math.pi / 2.0 : -math.pi);
        final localEndRad = localStartRad + math.pi / 2.0;

        // Y-up DXF reverses sweep direction relative to Y-down world space
        final dxfStartDeg =
            _normalizeDeg(-(localEndRad + op.rotation) * 180.0 / math.pi);
        final dxfEndDeg =
            _normalizeDeg(-(localStartRad + op.rotation) * 180.0 / math.pi);

        _writeArcCm(
          buf,
          'A-DOOR',
          toWorld(hingeLocal.x, hingeLocal.y),
          radiusCm,
          dxfStartDeg,
          dxfEndDeg,
        );
      } else {
        // Window frame, glass lines, jambs, sill
        _writeLwPolylineCm(
          buf,
          'A-WIND',
          [
            toWorld(-halfW, -halfT),
            toWorld(halfW, -halfT),
            toWorld(halfW, halfT),
            toWorld(-halfW, halfT),
          ],
          closed: true,
        );
        _writeLineCm(
          buf,
          'A-WIND',
          toWorld(-halfW, -1.5),
          toWorld(halfW, -1.5),
        );
        _writeLineCm(
          buf,
          'A-WIND',
          toWorld(-halfW, 1.5),
          toWorld(halfW, 1.5),
        );
      }
    }

    // 3d. Furniture / Interior Objects (A-FURN)
    for (final obj in doc.objects) {
      final hw = obj.widthMeters * 50.0;
      final hd = obj.depthMeters * 50.0;
      final rad = obj.rotationDeg * math.pi / 180.0;
      final cosR = math.cos(rad);
      final sinR = math.sin(rad);

      Vec2 corner(double lx, double ly) => Vec2(
            obj.position.x + lx * cosR - ly * sinR,
            obj.position.y + lx * sinR + ly * cosR,
          );

      _writeLwPolylineCm(
        buf,
        'A-FURN',
        [
          corner(-hw, -hd),
          corner(hw, -hd),
          corner(hw, hd),
          corner(-hw, hd),
        ],
        closed: true,
      );
      _writeTextCm(
        buf,
        'A-FURN',
        obj.position,
        '${obj.name} (${obj.widthMeters.toStringAsFixed(2)}x${obj.depthMeters.toStringAsFixed(2)}m)',
        heightMm: 95.0,
        rotationDeg: _normalizeDeg(-obj.rotationDeg),
      );
    }

    // 3e. Electrical Items (E-ELEC)
    for (final item in doc.electricalItems) {
      final pos = item.position;
      const rCm = 8.0;
      _writeCircleCm(buf, 'E-ELEC', pos, rCm);
      if (item.type == ElectricalType.light) {
        _writeLineCm(
          buf,
          'E-ELEC',
          pos + const Vec2(-rCm * 0.7, -rCm * 0.7),
          pos + const Vec2(rCm * 0.7, rCm * 0.7),
        );
        _writeLineCm(
          buf,
          'E-ELEC',
          pos + const Vec2(-rCm * 0.7, rCm * 0.7),
          pos + const Vec2(rCm * 0.7, -rCm * 0.7),
        );
      } else if (item.type == ElectricalType.switchItem) {
        final rad = item.rotationDeg * math.pi / 180.0;
        final arm = Vec2(math.cos(rad), math.sin(rad)) * (rCm * 1.6);
        _writeLineCm(buf, 'E-ELEC', pos, pos + arm);
      } else {
        _writeLineCm(
          buf,
          'E-ELEC',
          pos + const Vec2(-rCm, 0),
          pos + const Vec2(rCm, 0),
        );
      }
      final lbl = item.groupLabel.isNotEmpty
          ? '${item.groupLabel} h=${item.heightFromFloorMm.round()}'
          : 'h=${item.heightFromFloorMm.round()}';
      _writeTextCm(
        buf,
        'E-ELEC',
        pos + const Vec2(0, -14.0),
        lbl,
        heightMm: 80.0,
      );
    }

    // 3f. Custom Dimensions (A-DIMS)
    for (final dim in doc.customDimensions) {
      final vec = dim.end - dim.start;
      final len = vec.length;
      if (len < 1e-3) continue;
      final dir = vec / len;
      final norm = dir.perp;

      _writeLineCm(buf, 'A-DIMS', dim.start, dim.end);
      _writeLineCm(buf, 'A-DIMS', dim.start - norm * 6.0, dim.start + norm * 6.0);
      _writeLineCm(buf, 'A-DIMS', dim.end - norm * 6.0, dim.end + norm * 6.0);

      final mid = (dim.start + dim.end) * 0.5 + norm * 12.0;
      final txt = UnitFormatter.formatLength(dim.lengthInMeters, doc.unitFormat);
      _writeTextCm(
        buf,
        'A-DIMS',
        mid,
        txt,
        heightMm: 100.0,
        rotationDeg: _dxfAngleDegFromVec(dir),
      );
    }

    // 3g. Engineering Systems (P-PLUMB, H-HEAT, M-HVAC)
    for (final hf in doc.heatedFloorZones) {
      if (hf.polygon.length >= 3) {
        _writeLwPolylineCm(buf, 'H-HEAT', hf.polygon, closed: true, ltype: 'DASHED');
      }
      if (hf.thermostatPosition != null) {
        _writeCircleCm(buf, 'H-HEAT', hf.thermostatPosition!, 6.0);
      }
    }
    for (final eng in doc.engineeringItems) {
      if (!isStatusVisibleInPhase(eng.status, doc.renovationPhaseFilter)) {
        continue;
      }
      final layer = switch (eng.system) {
        EngineeringSystem.plumbing => 'P-PLUMB',
        EngineeringSystem.heatedFloor => 'H-HEAT',
        EngineeringSystem.hvac => 'M-HVAC',
      };
      if (eng.endPosition != null) {
        _writeLineCm(buf, layer, eng.position, eng.endPosition!);
      } else {
        _writeCircleCm(buf, layer, eng.position, 8.0);
      }
      _writeTextCm(
        buf,
        layer,
        eng.position + const Vec2(0, -12.0),
        eng.name,
        heightMm: 75.0,
      );
    }

    _writePair(buf, 0, 'ENDSEC');
    _writePair(buf, 0, 'EOF');
    return buf.toString();
  }

  static double _dx(double xCm) => xCm * 10.0;
  static double _dy(double yCm) => -yCm * 10.0;

  static String _fmt(double v) => v.toStringAsFixed(3);

  static String _sanitizeText(String raw) =>
      raw.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();

  static double _normalizeDeg(double deg) {
    double d = deg % 360.0;
    if (d < 0) d += 360.0;
    return d;
  }

  static double _dxfAngleDegFromVec(Vec2 dirWorld) {
    // World +Y down -> DXF +Y up => dy negated
    double deg = math.atan2(-dirWorld.y, dirWorld.x) * 180.0 / math.pi;
    if (deg > 90.0 && deg <= 270.0) deg -= 180.0;
    if (deg < -90.0 && deg >= -270.0) deg += 180.0;
    return _normalizeDeg(deg);
  }

  static void _writePair(StringBuffer buf, int code, String value) {
    buf.writeln(code);
    buf.writeln(_sanitizeText(value));
  }

  static void _writeLType(
    StringBuffer buf,
    String name,
    String desc,
    List<double> pattern,
  ) {
    _writePair(buf, 0, 'LTYPE');
    _writePair(buf, 2, name);
    _writePair(buf, 70, '0');
    _writePair(buf, 3, desc);
    _writePair(buf, 72, '65');
    _writePair(buf, 73, '${pattern.length}');
    final totalLen = pattern.fold<double>(0.0, (s, v) => s + v.abs());
    _writePair(buf, 40, _fmt(totalLen));
    for (final seg in pattern) {
      _writePair(buf, 49, _fmt(seg));
    }
  }

  static void _writeLineCm(
    StringBuffer buf,
    String layer,
    Vec2 a,
    Vec2 b, {
    int? aciColor,
  }) {
    _writePair(buf, 0, 'LINE');
    _writePair(buf, 8, layer);
    if (aciColor != null) _writePair(buf, 62, '$aciColor');
    _writePair(buf, 10, _fmt(_dx(a.x)));
    _writePair(buf, 20, _fmt(_dy(a.y)));
    _writePair(buf, 30, '0.0');
    _writePair(buf, 11, _fmt(_dx(b.x)));
    _writePair(buf, 21, _fmt(_dy(b.y)));
    _writePair(buf, 31, '0.0');
  }

  static void _writeLwPolylineCm(
    StringBuffer buf,
    String layer,
    List<Vec2> pts, {
    bool closed = false,
    int? aciColor,
    String? ltype,
  }) {
    if (pts.length < 2) return;
    _writePair(buf, 0, 'LWPOLYLINE');
    _writePair(buf, 8, layer);
    if (aciColor != null) _writePair(buf, 62, '$aciColor');
    if (ltype != null) _writePair(buf, 6, ltype);
    _writePair(buf, 90, '${pts.length}');
    _writePair(buf, 70, closed ? '1' : '0');
    for (final p in pts) {
      _writePair(buf, 10, _fmt(_dx(p.x)));
      _writePair(buf, 20, _fmt(_dy(p.y)));
    }
  }

  static void _writeCircleCm(
    StringBuffer buf,
    String layer,
    Vec2 center,
    double radiusCm,
  ) {
    _writePair(buf, 0, 'CIRCLE');
    _writePair(buf, 8, layer);
    _writePair(buf, 10, _fmt(_dx(center.x)));
    _writePair(buf, 20, _fmt(_dy(center.y)));
    _writePair(buf, 30, '0.0');
    _writePair(buf, 40, _fmt(radiusCm * 10.0));
  }

  static void _writeArcCm(
    StringBuffer buf,
    String layer,
    Vec2 center,
    double radiusCm,
    double startAngleDeg,
    double endAngleDeg,
  ) {
    _writePair(buf, 0, 'ARC');
    _writePair(buf, 8, layer);
    _writePair(buf, 10, _fmt(_dx(center.x)));
    _writePair(buf, 20, _fmt(_dy(center.y)));
    _writePair(buf, 30, '0.0');
    _writePair(buf, 40, _fmt(radiusCm * 10.0));
    _writePair(buf, 50, _fmt(startAngleDeg));
    _writePair(buf, 51, _fmt(endAngleDeg));
  }

  static void _writeTextCm(
    StringBuffer buf,
    String layer,
    Vec2 pos,
    String text, {
    double heightMm = 120.0,
    double rotationDeg = 0.0,
  }) {
    final clean = _sanitizeText(text);
    if (clean.isEmpty) return;
    _writePair(buf, 0, 'TEXT');
    _writePair(buf, 8, layer);
    _writePair(buf, 10, _fmt(_dx(pos.x)));
    _writePair(buf, 20, _fmt(_dy(pos.y)));
    _writePair(buf, 30, '0.0');
    _writePair(buf, 40, _fmt(heightMm));
    _writePair(buf, 50, _fmt(rotationDeg));
    _writePair(buf, 1, clean);
  }

  static ({double minX, double minY, double maxX, double maxY})
      _computeWorldBoundsCm(ProjectDocument doc) {
    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = -double.infinity;
    double maxY = -double.infinity;

    void expand(Vec2 p) {
      if (p.x < minX) minX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.x > maxX) maxX = p.x;
      if (p.y > maxY) maxY = p.y;
    }

    for (final w in doc.walls) {
      expand(w.start);
      expand(w.end);
    }
    for (final z in doc.zones) {
      for (final p in z.polygon) {
        expand(p);
      }
    }
    for (final o in doc.objects) {
      final r = math.max(o.widthMeters, o.depthMeters) * 50.0;
      expand(o.position - Vec2(r, r));
      expand(o.position + Vec2(r, r));
    }
    for (final e in doc.electricalItems) {
      expand(e.position);
    }
    for (final d in doc.customDimensions) {
      expand(d.start);
      expand(d.end);
    }

    if (minX > maxX) {
      return (minX: 0.0, minY: 0.0, maxX: 800.0, maxY: 600.0);
    }
    return (minX: minX, minY: minY, maxX: maxX, maxY: maxY);
  }
}
