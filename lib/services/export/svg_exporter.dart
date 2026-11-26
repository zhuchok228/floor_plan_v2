import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/geometry/geo_dtos.dart';
import '../../core/geometry/topology_ops.dart';
import '../../core/geometry/vec2.dart';
import '../../core/geometry/wall_deductions.dart';
import '../../core/units/unit_formatter.dart';
import '../../domain/models/constructive_element.dart';
import '../../domain/models/editor_enums.dart';
import '../../domain/models/project_document.dart';
import '../../domain/models/wall.dart';

String escapeProjectHtmlText(String text) => htmlEscape.convert(text);

/// Pure-Dart architectural SVG exporter (zero Flutter / dart:ui imports).
abstract final class SvgExporter {
  static Uint8List exportPlanBytes(
    ProjectDocument doc, {
    bool includeGrid = true,
    bool includeDimensions = true,
  }) {
    return Uint8List.fromList(
      utf8.encode(
        exportPlan(
          doc,
          includeGrid: includeGrid,
          includeDimensions: includeDimensions,
        ),
      ),
    );
  }

  static String exportPlan(
    ProjectDocument doc, {
    bool includeGrid = true,
    bool includeDimensions = true,
  }) {
    final bounds = _computeBounds(doc);
    const double pad = 110.0;
    final vbX = bounds.minX - pad;
    final vbY = bounds.minY - pad;
    final vbW = math.max(200.0, (bounds.maxX - bounds.minX) + pad * 2.0);
    final vbH = math.max(200.0, (bounds.maxY - bounds.minY) + pad * 2.0);

    final svg = StringBuffer();
    svg.writeln(
      '<svg xmlns="http://www.w3.org/2000/svg" '
      'viewBox="${_f(vbX)} ${_f(vbY)} ${_f(vbW)} ${_f(vbH)}" '
      'width="100%" height="100%" '
      'style="background:#ffffff; font-family:Arial, sans-serif;">',
    );

    // 1. Optional 100cm grid
    if (includeGrid) {
      svg.writeln('<g id="grid" stroke="#e2e8f0" stroke-width="0.8">');
      for (double x = (vbX ~/ 100) * 100.0; x <= vbX + vbW; x += 100.0) {
        svg.writeln(
          '<line x1="${_f(x)}" y1="${_f(vbY)}" x2="${_f(x)}" y2="${_f(vbY + vbH)}"/>',
        );
      }
      for (double y = (vbY ~/ 100) * 100.0; y <= vbY + vbH; y += 100.0) {
        svg.writeln(
          '<line x1="${_f(vbX)}" y1="${_f(y)}" x2="${_f(vbX + vbW)}" y2="${_f(y)}"/>',
        );
      }
      svg.writeln('</g>');
    }

    // 2. Room zones with holes (evenodd fill-rule)
    if (doc.layerSettings.showZonesLayer) {
      svg.writeln('<g id="zones">');
      for (final z in doc.zones) {
        final poly = z.effectiveFloorPolygon;
        if (poly.length < 3) continue;
        final hex =
            '#${(z.colorArgb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
        final pathBuf = StringBuffer()..write(_ringToSvgPath(poly));
        for (final hole in z.holes) {
          if (hole.length >= 3) {
            pathBuf.write(' ${_ringToSvgPath(hole)}');
          }
        }
        svg.writeln(
          '<path d="${pathBuf.toString()}" fill="$hex" fill-opacity="0.28" '
          'fill-rule="evenodd" stroke="$hex" stroke-width="1.6"/>',
        );
      }
      svg.writeln('</g>');
    }

    // 3. Mitered walls using WallDeductions & totalEffectiveThicknessCm (+ arc walls & phase filter)
    final activeWalls = doc.walls
        .where((w) => isStatusVisibleInPhase(w.status, doc.renovationPhaseFilter))
        .toList();
    final List<WallGeo> wallGeos = activeWalls.map((w) => w.toGeo()).toList();
    svg.writeln('<g id="walls">');
    for (int i = 0; i < activeWalls.length; i++) {
      final w = activeWalls[i];
      final wGeo = wallGeos[i];
      final (fillCol, strokeCol, dashAttr) = switch (w.status) {
        RenovationStatus.existing => ('#334155', '#0f172a', ''),
        RenovationStatus.demolish => (
            '#fecaca',
            '#dc2626',
            ' stroke-dasharray="8 4"'
          ),
        RenovationStatus.newBuild => ('#16a34a', '#14532d', ''),
      };

      if (w.bulgeFactor.abs() >= 1e-4) {
        final arcPts = TopologyOps.tessellateArcPoints(
          w.start,
          w.end,
          w.bulgeFactor,
        );
        final outerA = <Vec2>[];
        final outerB = <Vec2>[];
        for (int k = 0; k < arcPts.length; k++) {
          final info = TopologyOps.pointOnArcAtT(
            w.start,
            w.end,
            w.bulgeFactor,
            k / (arcPts.length - 1),
          );
          outerA.add(info.point + info.normal * wGeo.halfSideACm);
          outerB.add(info.point - info.normal * wGeo.halfSideBCm);
        }
        final pts = [...outerA, ...outerB.reversed]
            .map((p) => '${_f(p.x)},${_f(p.y)}')
            .join(' ');
        svg.writeln(
          '<polygon points="$pts" fill="$fillCol" stroke="$strokeCol" '
          'stroke-width="1.2"$dashAttr/>',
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

      final pts = [pA1, pA2, pB2, pB1]
          .map((p) => '${_f(p.x)},${_f(p.y)}')
          .join(' ');
      svg.writeln(
        '<polygon points="$pts" fill="$fillCol" stroke="$strokeCol" '
        'stroke-width="1.2"$dashAttr/>',
      );
    }

    // Mitered wall corner junction patches
    _writeWallJunctionPatchesSvg(svg, activeWalls);

    // Constructive elements
    for (final c in doc.constructiveElements) {
      if (!isStatusVisibleInPhase(c.status, doc.renovationPhaseFilter)) continue;
      final poly = c.toFootprintPolygon();
      if (poly.length < 3) continue;
      final pts = poly.map((p) => '${_f(p.x)},${_f(p.y)}').join(' ');
      final dash = c.kind == ConstructiveKind.ceilingBeam
          ? ' fill="none" stroke="#d97706" stroke-dasharray="6 4"'
          : ' fill="#475569" stroke="#0f172a"';
      svg.writeln('<polygon points="$pts"$dash stroke-width="1.4"/>');
    }
    svg.writeln('</g>');

    // 4. Openings (doors with swing arcs, windows with frame & sill)
    svg.writeln('<g id="openings">');
    for (final op in doc.openings) {
      if (!isStatusVisibleInPhase(op.status, doc.renovationPhaseFilter)) {
        continue;
      }
      final hostWall =
          op.hostWallId != null ? doc.wallById(op.hostWallId!) : null;
      if (hostWall != null &&
          !isStatusVisibleInPhase(hostWall.status, doc.renovationPhaseFilter)) {
        continue;
      }
      final wallThick =
          hostWall != null ? hostWall.totalEffectiveThicknessCm : op.depthCm;
      final halfW = op.widthMeters * 50.0;
      final halfT = wallThick / 2.0;
      final deg = op.rotation * 180.0 / math.pi;

      svg.writeln(
        '<g transform="translate(${_f(op.position.x)},${_f(op.position.y)}) rotate(${_f(deg)})">',
      );
      if (op.type == OpeningType.door) {
        svg.writeln(
          '<rect x="${_f(-halfW)}" y="${_f(-halfT)}" width="${_f(halfW * 2)}" '
          'height="${_f(wallThick)}" fill="#ffffff" stroke="#92400e" stroke-width="1.8"/>',
        );
        final dirX = op.flipHorizontal ? -1.0 : 1.0;
        final dirY = op.flipVertical ? -1.0 : 1.0;
        final radius = op.widthMeters * 100.0;
        final hingeX = -halfW * dirX;
        final tipY = radius * dirY;

        svg.writeln(
          '<line x1="${_f(hingeX)}" y1="0" x2="${_f(hingeX)}" y2="${_f(tipY)}" '
          'stroke="#92400e" stroke-width="2.8" stroke-linecap="round"/>',
        );

        final closedTipX = hingeX + dirX * radius;
        final sweepFlag = (dirX * dirY > 0) ? 1 : 0;
        svg.writeln(
          '<path d="M ${_f(closedTipX)} 0 A ${_f(radius)} ${_f(radius)} 0 0 $sweepFlag '
          '${_f(hingeX)} ${_f(tipY)}" fill="none" stroke="#d97706" '
          'stroke-width="1.3" stroke-dasharray="4 3"/>',
        );
      } else {
        svg.writeln(
          '<rect x="${_f(-halfW)}" y="${_f(-halfT)}" width="${_f(halfW * 2)}" '
          'height="${_f(wallThick)}" fill="#ffffff" stroke="#0284c7" stroke-width="1.8"/>',
        );
        svg.writeln(
          '<line x1="${_f(-halfW)}" y1="-1.5" x2="${_f(halfW)}" y2="-1.5" '
          'stroke="#0284c7" stroke-width="1.2"/>',
        );
        svg.writeln(
          '<line x1="${_f(-halfW)}" y1="1.5" x2="${_f(halfW)}" y2="1.5" '
          'stroke="#0284c7" stroke-width="1.2"/>',
        );
      }
      svg.writeln('</g>');
    }
    svg.writeln('</g>');

    // 5. Furniture / Interior Objects
    if (doc.layerSettings.showFurnitureLayer) {
      svg.writeln('<g id="furniture">');
      for (final o in doc.objects) {
        final wPx = o.widthMeters * 100.0;
        final dPx = o.depthMeters * 100.0;
        final safeName = escapeProjectHtmlText(o.name);
        svg.writeln(
          '<g transform="translate(${_f(o.position.x)},${_f(o.position.y)}) rotate(${_f(o.rotationDeg)})">',
        );
        svg.writeln(
          '<rect x="${_f(-wPx / 2)}" y="${_f(-dPx / 2)}" width="${_f(wPx)}" '
          'height="${_f(dPx)}" rx="4" fill="#e2e8f0" stroke="#1e293b" stroke-width="1.5"/>',
        );
        svg.writeln(
          '<text x="0" y="-2" font-size="10" font-weight="bold" text-anchor="middle" '
          'fill="#0f172a">$safeName</text>',
        );
        svg.writeln(
          '<text x="0" y="11" font-size="8.5" text-anchor="middle" fill="#475569">'
          '${o.widthMeters.toStringAsFixed(2)}×${o.depthMeters.toStringAsFixed(2)} м</text>',
        );
        svg.writeln('</g>');
      }
      svg.writeln('</g>');
    }

    // 6. Electrical Items
    if (doc.layerSettings.showElectricalLayer) {
      svg.writeln('<g id="electrical">');
      for (final item in doc.electricalItems) {
        final x = item.position.x;
        final y = item.position.y;
        final safeLabel = escapeProjectHtmlText(
          item.groupLabel.isNotEmpty
              ? '${item.groupLabel} h=${item.heightFromFloorMm.round()}'
              : 'h=${item.heightFromFloorMm.round()}',
        );
        final color = switch (item.type) {
          ElectricalType.socket => '#0284c7',
          ElectricalType.switchItem => '#059669',
          ElectricalType.light => '#d97706',
        };
        svg.writeln(
          '<g transform="translate(${_f(x)},${_f(y)})">',
        );
        svg.writeln(
          '<circle cx="0" cy="0" r="7" fill="#ffffff" stroke="$color" stroke-width="1.8"/>',
        );
        if (item.type == ElectricalType.light) {
          svg.writeln(
            '<line x1="-4.8" y1="-4.8" x2="4.8" y2="4.8" stroke="$color" stroke-width="1.4"/>'
            '<line x1="-4.8" y1="4.8" x2="4.8" y2="-4.8" stroke="$color" stroke-width="1.4"/>',
          );
        } else if (item.type == ElectricalType.switchItem) {
          svg.writeln(
            '<line x1="0" y1="0" x2="9" y2="-9" stroke="$color" stroke-width="1.6"/>',
          );
        } else {
          svg.writeln(
            '<line x1="-6" y1="0" x2="6" y2="0" stroke="$color" stroke-width="1.4"/>',
          );
        }
        if (doc.layerSettings.showElectricalLabels && item.showLabel) {
          svg.writeln(
            '<text x="0" y="-11" font-size="8" font-weight="bold" text-anchor="middle" '
            'fill="$color">$safeLabel</text>',
          );
        }
        svg.writeln('</g>');
      }
      svg.writeln('</g>');
    }

    // 7. Wall & Custom Dimensions
    if (includeDimensions && doc.layerSettings.showDimensionsLayer) {
      svg.writeln('<g id="dimensions">');
      for (int i = 0; i < activeWalls.length; i++) {
        final w = activeWalls[i];
        final wGeo = wallGeos[i];
        final clearLenM = WallDeductions.calcWallInternalLength(wGeo, wallGeos);
        if (clearLenM <= 0.05) continue;
        final vec = w.end - w.start;
        final len = vec.length;
        if (len < 1e-3) continue;
        final norm = (vec / len).perp;
        final mid = (w.start + w.end) * 0.5 + norm * (wGeo.halfSideACm + 18.0);
        final txt = escapeProjectHtmlText(
          UnitFormatter.formatLength(clearLenM, doc.unitFormat),
        );
        svg.writeln(
          '<rect x="${_f(mid.x - 26)}" y="${_f(mid.y - 8)}" width="52" height="16" '
          'rx="3" fill="#ffffff" fill-opacity="0.92" stroke="#94a3b8" stroke-width="0.8"/>',
        );
        svg.writeln(
          '<text x="${_f(mid.x)}" y="${_f(mid.y + 3.5)}" font-size="9.5" '
          'font-weight="bold" text-anchor="middle" fill="#0f172a">$txt</text>',
        );
      }

      for (final dim in doc.customDimensions) {
        final vec = dim.end - dim.start;
        final len = vec.length;
        if (len < 1e-3) continue;
        final norm = (vec / len).perp;
        final s1 = dim.start - norm * 5.0;
        final s2 = dim.start + norm * 5.0;
        final e1 = dim.end - norm * 5.0;
        final e2 = dim.end + norm * 5.0;
        svg.writeln(
          '<line x1="${_f(dim.start.x)}" y1="${_f(dim.start.y)}" '
          'x2="${_f(dim.end.x)}" y2="${_f(dim.end.y)}" stroke="#0284c7" stroke-width="1.3"/>',
        );
        svg.writeln(
          '<line x1="${_f(s1.x)}" y1="${_f(s1.y)}" x2="${_f(s2.x)}" y2="${_f(s2.y)}" '
          'stroke="#0284c7" stroke-width="1.3"/>',
        );
        svg.writeln(
          '<line x1="${_f(e1.x)}" y1="${_f(e1.y)}" x2="${_f(e2.x)}" y2="${_f(e2.y)}" '
          'stroke="#0284c7" stroke-width="1.3"/>',
        );
        final mid = (dim.start + dim.end) * 0.5 + norm * 12.0;
        final txt = escapeProjectHtmlText(
          UnitFormatter.formatLength(dim.lengthInMeters, doc.unitFormat),
        );
        svg.writeln(
          '<text x="${_f(mid.x)}" y="${_f(mid.y + 3)}" font-size="9.5" '
          'font-weight="bold" text-anchor="middle" fill="#0369a1">$txt</text>',
        );
      }
      svg.writeln('</g>');
    }

    // 8. Zone area badges
    if (doc.layerSettings.showZonesLayer) {
      svg.writeln('<g id="zone-labels">');
      for (final z in doc.zones) {
        final c = z.visualCenter;
        final safeZone = escapeProjectHtmlText(z.name);
        svg.writeln(
          '<rect x="${_f(c.x - 48)}" y="${_f(c.y - 16)}" width="96" height="32" '
          'rx="5" fill="#ffffff" fill-opacity="0.92" stroke="#cbd5e1" stroke-width="0.9"/>',
        );
        svg.writeln(
          '<text x="${_f(c.x)}" y="${_f(c.y - 2)}" font-size="10.5" '
          'font-weight="bold" text-anchor="middle" fill="#0f172a">$safeZone</text>',
        );
        svg.writeln(
          '<text x="${_f(c.x)}" y="${_f(c.y + 11)}" font-size="10" '
          'font-weight="bold" text-anchor="middle" fill="#b45309">${z.areaSqM.toStringAsFixed(2)} м²</text>',
        );
      }
      svg.writeln('</g>');
    }

    svg.writeln('</svg>');
    return svg.toString();
  }

  static void _writeWallJunctionPatchesSvg(
    StringBuffer svg,
    List<Wall> walls,
  ) {
    if (walls.length < 2) return;
    final nodes = <Vec2>[];
    for (final w in walls) {
      for (final pt in [w.start, w.end]) {
        if (!nodes.any((n) => (n - pt).length < 2.5)) {
          nodes.add(pt);
        }
      }
    }

    for (final node in nodes) {
      final connected = <(Wall, Vec2)>[];
      for (final w in walls) {
        if ((w.start - node).length < 4.0) {
          final v = w.end - w.start;
          if (v.length > 1.0) connected.add((w, v.normalized));
        } else if ((w.end - node).length < 4.0) {
          final v = w.start - w.end;
          if (v.length > 1.0) connected.add((w, v.normalized));
        }
      }
      if (connected.length < 2) continue;
      connected.sort(
        (a, b) => math.atan2(a.$2.y, a.$2.x).compareTo(math.atan2(b.$2.y, b.$2.x)),
      );
      for (int i = 0; i < connected.length; i++) {
        final w1 = connected[i].$1;
        final d1 = connected[i].$2;
        final w2 = connected[(i + 1) % connected.length].$1;
        final d2 = connected[(i + 1) % connected.length].$2;
        final det = d1.cross(d2);
        if (det.abs() < 0.05) continue;

        final t1 = w1.totalEffectiveThicknessCm;
        final t2 = w2.totalEffectiveThicknessCm;
        final n1 = d1.perp;
        final n2 = -d2.perp;
        final e1 = node + n1 * (t1 / 2.0);
        final e2 = node + n2 * (t2 / 2.0);
        final diff = e2 - e1;
        final t = diff.cross(d2) / det;
        var miterPt = e1 + d1 * t;
        final maxDist = math.max(t1, t2) * 2.2;
        if ((miterPt - node).length > maxDist || t < -maxDist) {
          miterPt = (e1 + e2) * 0.5;
        }
        final pts = [node, e1, miterPt, e2]
            .map((p) => '${_f(p.x)},${_f(p.y)}')
            .join(' ');
        svg.writeln(
          '<polygon points="$pts" fill="#334155" stroke="#0f172a" stroke-width="0.6"/>',
        );
      }
    }
  }

  static String _ringToSvgPath(List<Vec2> ring) {
    final sb = StringBuffer();
    for (int i = 0; i < ring.length; i++) {
      sb.write(i == 0 ? 'M ' : ' L ');
      sb.write('${_f(ring[i].x)} ${_f(ring[i].y)}');
    }
    sb.write(' Z');
    return sb.toString();
  }

  static String _f(double v) => v.toStringAsFixed(2);

  static ({double minX, double minY, double maxX, double maxY}) _computeBounds(
    ProjectDocument doc,
  ) {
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
