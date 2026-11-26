# -*- coding: utf-8 -*-
import sys
import re

with open('C:/Users/Artem/.gemini/antigravity/scratch/floor_plan_lab/lib/main.dart', 'r', encoding='utf-8') as f:
    text = f.read()

# 1. Update _getWallInternalLength
old_internal_len = '''  double _getWallInternalLength(Wall wall) {
    final double axialLenPx = (wall.end - wall.start).distance;
    if (axialLenPx < 1.0) return 0.0;
    final dir = (wall.end - wall.start) / axialLenPx;

    double startDeduction = 0.0;
    double endDeduction = 0.0;

    for (final other in walls) {
      if (identical(other, wall)) continue;
      if ((other.start - wall.start).distance <= 15.0 || (other.end - wall.start).distance <= 15.0) {
        final otherLen = (other.end - other.start).distance;
        if (otherLen > 1.0) {
          final otherDir = (other.end - other.start) / otherLen;
          final dot = (dir.dx * otherDir.dx + dir.dy * otherDir.dy).abs();
          if (dot < 0.90) {
            startDeduction = (other.thicknessCm / 2.0).clamp(0.0, axialLenPx / 2.0);
          }
        }
      }
      if ((other.start - wall.end).distance <= 15.0 || (other.end - wall.end).distance <= 15.0) {
        final otherLen = (other.end - other.start).distance;
        if (otherLen > 1.0) {
          final otherDir = (other.end - other.start) / otherLen;
          final dot = (dir.dx * otherDir.dx + dir.dy * otherDir.dy).abs();
          if (dot < 0.90) {
            endDeduction = (other.thicknessCm / 2.0).clamp(0.0, axialLenPx / 2.0);
          }
        }
      }
    }

    final double internalLenPx = (axialLenPx - startDeduction - endDeduction).clamp(0.0, double.infinity);
    return internalLenPx / 100.0;
  }'''

new_internal_len = '''  double _getWallInternalLength(Wall wall) {
    final double axialLenPx = (wall.end - wall.start).distance;
    if (axialLenPx < 1.0) return 0.0;
    final dir = (wall.end - wall.start) / axialLenPx;

    double startDeduction = 0.0;
    double endDeduction = 0.0;

    for (final other in walls) {
      if (identical(other, wall)) continue;
      final otherLen = (other.end - other.start).distance;
      if (otherLen < 1.0) continue;
      final otherDir = (other.end - other.start) / otherLen;
      final dot = (dir.dx * otherDir.dx + dir.dy * otherDir.dy).abs();
      if (dot >= 0.88) continue; // параллельные стены пропускаем

      final double otherHalfT = other.totalEffectiveThicknessCm / 2.0;

      // Примыкание начала текущей стены к other (угол или T-стык)
      final projStart = _projectPointOnSegment(wall.start, other.start, other.end);
      if ((wall.start - projStart).distance <= math.max(25.0, otherHalfT + 8.0)) {
        startDeduction = math.max(startDeduction, otherHalfT.clamp(0.0, axialLenPx / 2.0));
      }

      // Примыкание конца текущей стены к other (угол или T-стык)
      final projEnd = _projectPointOnSegment(wall.end, other.start, other.end);
      if ((wall.end - projEnd).distance <= math.max(25.0, otherHalfT + 8.0)) {
        endDeduction = math.max(endDeduction, otherHalfT.clamp(0.0, axialLenPx / 2.0));
      }
    }

    final double internalLenPx = (axialLenPx - startDeduction - endDeduction).clamp(0.0, double.infinity);
    return internalLenPx / 100.0;
  }'''

if old_internal_len in text:
    text = text.replace(old_internal_len, new_internal_len, 1)
    print('Updated _getWallInternalLength')
else:
    print('WARNING: old_internal_len not found')

# 2. Update _snapPoint and add _intersectInfiniteLines
old_snap_point = '''  Offset _snapPoint(Offset rawWorldPoint, {Offset? referenceStart, Offset? ignorePoint, bool allowOrtho = true}) {
    final double snapRadius = 26.0 / canvasScale;
    final double alignRadius = 15.0 / canvasScale;

    snappedPointHighlight = null;
    activeGreenGuides.clear();

    double x = rawWorldPoint.dx;
    double y = rawWorldPoint.dy;

    if (snapConfig.snapToEndpoints) {
      Offset? bestCorner;
      double minDist = snapRadius;
      for (final wall in walls) {
        for (final corner in [wall.start, wall.end]) {
          if (ignorePoint != null && (corner - ignorePoint).distance < 2.0) continue;
          final d = (corner - rawWorldPoint).distance;
          if (d < minDist) {
            minDist = d;
            bestCorner = corner;
          }
        }
      }
      if (bestCorner != null) {
        snappedPointHighlight = bestCorner;
        return bestCorner;
      }
    }

    if (snapConfig.snapToMidpoints) {
      for (final wall in walls) {
        if (ignorePoint != null && ((wall.start - ignorePoint).distance < 2.0 || (wall.end - ignorePoint).distance < 2.0)) {
          continue;
        }
        final mid = Offset((wall.start.dx + wall.end.dx) / 2, (wall.start.dy + wall.end.dy) / 2);
        if ((mid - rawWorldPoint).distance < snapRadius * 0.85) {
          snappedPointHighlight = mid;
          activeGreenGuides.add(SnapGuideLine(wall.start, wall.end, label: 'Середина'));
          return mid;
        }
      }
    }

    bool snappedX = false;
    bool snappedY = false;

    if (allowOrtho && snapConfig.snapOrtho90 && referenceStart != null) {
      if ((x - referenceStart.dx).abs() < alignRadius) {
        x = referenceStart.dx;
        snappedX = true;
        activeGreenGuides.add(SnapGuideLine(referenceStart, Offset(x, y), label: '90°'));
      }
      if ((y - referenceStart.dy).abs() < alignRadius) {
        y = referenceStart.dy;
        snappedY = true;
        activeGreenGuides.add(SnapGuideLine(referenceStart, Offset(x, y), label: '0°'));
      }
    }

    if (snapConfig.snapAlignmentLines) {
      for (final wall in walls) {
        for (final corner in [wall.start, wall.end]) {
          if (ignorePoint != null && (corner - ignorePoint).distance < 2.0) continue;
          if (!snappedX && (x - corner.dx).abs() < alignRadius) {
            x = corner.dx;
            snappedX = true;
            activeGreenGuides.add(SnapGuideLine(corner, Offset(x, y)));
          }
          if (!snappedY && (y - corner.dy).abs() < alignRadius) {
            y = corner.dy;
            snappedY = true;
            activeGreenGuides.add(SnapGuideLine(corner, Offset(x, y)));
          }
        }
      }
    }

    if (snapConfig.snapToWallLines) {
      Wall? hitWall;
      Offset? hitProj;
      double bestWallDist = snapRadius * 0.85;

      for (final wall in walls) {
        if (ignorePoint != null && ((wall.start - ignorePoint).distance < 2.0 || (wall.end - ignorePoint).distance < 2.0)) {
          continue;
        }
        final proj = _projectPointOnSegment(Offset(x, y), wall.start, wall.end);
        final d = (Offset(x, y) - proj).distance;
        if (d < bestWallDist) {
          bestWallDist = d;
          hitWall = wall;
          hitProj = proj;
        }
      }

      if (hitWall != null && hitProj != null) {
        snappedPointHighlight = hitProj;
        activeGreenGuides.add(SnapGuideLine(hitWall.start, hitWall.end));
        return hitProj;
      }
    }

    if (snapConfig.snapToGrid) {
      final step = snapConfig.gridStepCm;
      x = snappedX ? x : (x / step).round() * step;
      y = snappedY ? y : (y / step).round() * step;
    }

    final result = Offset(x, y);
    if (snappedX || snappedY) {
      snappedPointHighlight = result;
    }
    return result;
  }'''

new_snap_point = '''  Offset? _intersectInfiniteLines(Offset p1, Offset d1, Offset p2, Offset d2) {
    final denom = d1.dx * d2.dy - d1.dy * d2.dx;
    if (denom.abs() < 1e-4) return null;
    final dx = p2.dx - p1.dx;
    final dy = p2.dy - p1.dy;
    final t = (dx * d2.dy - dy * d2.dx) / denom;
    return Offset(p1.dx + d1.dx * t, p1.dy + d1.dy * t);
  }

  Offset _snapPoint(
    Offset rawWorldPoint, {
    Offset? referenceStart,
    Offset? ignorePoint,
    bool allowOrtho = true,
    bool preferWallFaces = false,
  }) {
    final double snapRadius = 26.0 / canvasScale;
    final double alignRadius = 15.0 / canvasScale;

    snappedPointHighlight = null;
    activeGreenGuides.clear();

    double x = rawWorldPoint.dx;
    double y = rawWorldPoint.dy;

    // =========================================================================
    // 1. ПРИВЯЗКА К ГРАНЯМ И ВНУТРЕННИМ/ВНЕШНИМ УГЛАМ СТЕН (Рулетка и чистовые размеры)
    // =========================================================================
    if (snapConfig.snapToWallFaces || preferWallFaces) {
      final List<({Offset pt, String label})> faceCorners = [];
      final List<({Offset start, Offset end, Wall wall, String label})> faceSegments = [];

      for (int i = 0; i < walls.length; i++) {
        final w = walls[i];
        final wVec = w.end - w.start;
        final wLen = wVec.distance;
        if (wLen < 1.0) continue;
        final dir = wVec / wLen;
        final norm = Offset(-dir.dy, dir.dx);
        final halfA = w.thicknessCm / 2.0 + w.layersThicknessSideACm;
        final halfB = w.thicknessCm / 2.0 + w.layersThicknessSideBCm;

        final faStart = w.start + norm * halfA;
        final faEnd = w.end + norm * halfA;
        final fbStart = w.start - norm * halfB;
        final fbEnd = w.end - norm * halfB;

        faceSegments.add((start: faStart, end: faEnd, wall: w, label: 'Грань стены'));
        faceSegments.add((start: fbStart, end: fbEnd, wall: w, label: 'Грань стены'));

        // Концевые точки незамкнутых граней
        faceCorners.add((pt: faStart, label: 'Край стены'));
        faceCorners.add((pt: faEnd, label: 'Край стены'));
        faceCorners.add((pt: fbStart, label: 'Край стены'));
        faceCorners.add((pt: fbEnd, label: 'Край стены'));

        // Расчёт точных точек пересечения граней смежных стен на стыках (внутренние и внешние углы)
        for (int j = i + 1; j < walls.length; j++) {
          final w2 = walls[j];
          final w2Vec = w2.end - w2.start;
          final w2Len = w2Vec.distance;
          if (w2Len < 1.0) continue;
          final dir2 = w2Vec / w2Len;
          final norm2 = Offset(-dir2.dy, dir2.dx);
          final half2A = w2.thicknessCm / 2.0 + w2.layersThicknessSideACm;
          final half2B = w2.thicknessCm / 2.0 + w2.layersThicknessSideBCm;

          final w2FaStart = w2.start + norm2 * half2A;
          final w2FbStart = w2.start - norm2 * half2B;

          // Проверяем близость стыка
          for (final c1 in [w.start, w.end]) {
            for (final c2 in [w2.start, w2.end]) {
              if ((c1 - c2).distance <= math.max(30.0, w.totalEffectiveThicknessCm + w2.totalEffectiveThicknessCm)) {
                final junction = Offset((c1.dx + c2.dx) / 2, (c1.dy + c2.dy) / 2);
                final maxDist = (w.totalEffectiveThicknessCm + w2.totalEffectiveThicknessCm) * 1.5;

                for (final f1 in [(faStart, dir), (fbStart, dir)]) {
                  for (final f2 in [(w2FaStart, dir2), (w2FbStart, dir2)]) {
                    final inter = _intersectInfiniteLines(f1.$1, f1.$2, f2.$1, f2.$2);
                    if (inter != null && (inter - junction).distance <= maxDist) {
                      faceCorners.add((pt: inter, label: 'Угол стены'));
                    }
                  }
                }
              }
            }
          }
        }
      }

      // Откосы проемов (двери, окна) вдоль граней
      for (final op in openings) {
        Wall? host;
        for (final w in walls) {
          if ((_projectPointOnSegment(op.position, w.start, w.end) - op.position).distance <= w.thicknessCm) {
            host = w;
            break;
          }
        }
        if (host != null) {
          final hVec = host.end - host.start;
          final hLen = hVec.distance;
          if (hLen > 1.0) {
            final hDir = hVec / hLen;
            final hNorm = Offset(-hDir.dy, hDir.dx);
            final halfA = host.thicknessCm / 2.0 + host.layersThicknessSideACm;
            final halfB = host.thicknessCm / 2.0 + host.layersThicknessSideBCm;
            final halfW = (op.widthMeters * 100.0) / 2.0;

            final j1A = (op.position - hDir * halfW) + hNorm * halfA;
            final j2A = (op.position + hDir * halfW) + hNorm * halfA;
            final j1B = (op.position - hDir * halfW) - hNorm * halfB;
            final j2B = (op.position + hDir * halfW) - hNorm * halfB;

            faceCorners.add((pt: j1A, label: 'Откос проема'));
            faceCorners.add((pt: j2A, label: 'Откос проема'));
            faceCorners.add((pt: j1B, label: 'Откос проема'));
            faceCorners.add((pt: j2B, label: 'Откос проема'));
          }
        }
      }

      // Электрика (розетки, выключатели, светильники)
      if (showElectricalLayer) {
        for (final item in electricalItems) {
          faceCorners.add((pt: item.position, label: item.name));
        }
      }

      // 1.1.1 Сначала ищем ближайший угол/откос/точку грани
      ({Offset pt, String label})? bestCorner;
      double minCornerDist = snapRadius;
      for (final fc in faceCorners) {
        if (ignorePoint != null && (fc.pt - ignorePoint).distance < 2.0) continue;
        final d = (fc.pt - rawWorldPoint).distance;
        if (d < minCornerDist) {
          minCornerDist = d;
          bestCorner = fc;
        }
      }
      if (bestCorner != null) {
        snappedPointHighlight = bestCorner.pt;
        activeGreenGuides.add(SnapGuideLine(bestCorner.pt, bestCorner.pt, label: bestCorner.label));
        return bestCorner.pt;
      }

      // 1.1.2 Ортогональная перпендикулярная проекция от referenceStart к грани стены
      if (allowOrtho && snapConfig.snapOrtho90 && referenceStart != null) {
        for (final seg in faceSegments) {
          final segVec = seg.end - seg.start;
          final segLen = segVec.distance;
          if (segLen < 1.0) continue;
          final segDir = segVec / segLen;
          final t = (referenceStart.dx - seg.start.dx) * segDir.dx + (referenceStart.dy - seg.start.dy) * segDir.dy;
          if (t >= -10.0 && t <= segLen + 10.0) {
            final orthoPt = Offset(seg.start.dx + t * segDir.dx, seg.start.dy + t * segDir.dy);
            if ((rawWorldPoint - orthoPt).distance < snapRadius * 1.25) {
              snappedPointHighlight = orthoPt;
              activeGreenGuides.add(SnapGuideLine(referenceStart, orthoPt, label: '90° к грани'));
              return orthoPt;
            }
          }
        }
      }

      // 1.1.3 Проекция курсора на продольную линию грани стены
      Offset? bestFaceProj;
      String bestFaceLabel = 'Грань стены';
      Offset? bestFaceStart, bestFaceEnd;
      double minFaceDist = snapRadius * 0.95;

      for (final seg in faceSegments) {
        final proj = _projectPointOnSegment(rawWorldPoint, seg.start, seg.end);
        final d = (rawWorldPoint - proj).distance;
        if (d < minFaceDist) {
          minFaceDist = d;
          bestFaceProj = proj;
          bestFaceLabel = seg.label;
          bestFaceStart = seg.start;
          bestFaceEnd = seg.end;
        }
      }

      if (bestFaceProj != null) {
        snappedPointHighlight = bestFaceProj;
        activeGreenGuides.add(SnapGuideLine(bestFaceStart!, bestFaceEnd!, label: bestFaceLabel));
        return bestFaceProj;
      }

      // Если режим инструмента "Рулетка / Размер" - строго НЕ привязываемся к осевым линиям стен!
      if (preferWallFaces) {
        if (snapConfig.snapToGrid) {
          final step = snapConfig.gridStepCm;
          x = (x / step).round() * step;
          y = (y / step).round() * step;
          final result = Offset(x, y);
          snappedPointHighlight = result;
          return result;
        }
        return rawWorldPoint;
      }
    }

    // =========================================================================
    // 2. СТАНДАРТНЫЕ ПРИВЯЗКИ CAD (Осевые вершины, середины, направляющие, сетка)
    // =========================================================================
    if (snapConfig.snapToEndpoints) {
      Offset? bestCorner;
      double minDist = snapRadius;
      for (final wall in walls) {
        for (final corner in [wall.start, wall.end]) {
          if (ignorePoint != null && (corner - ignorePoint).distance < 2.0) continue;
          final d = (corner - rawWorldPoint).distance;
          if (d < minDist) {
            minDist = d;
            bestCorner = corner;
          }
        }
      }
      if (bestCorner != null) {
        snappedPointHighlight = bestCorner;
        return bestCorner;
      }
    }

    if (snapConfig.snapToMidpoints) {
      for (final wall in walls) {
        if (ignorePoint != null && ((wall.start - ignorePoint).distance < 2.0 || (wall.end - ignorePoint).distance < 2.0)) {
          continue;
        }
        final mid = Offset((wall.start.dx + wall.end.dx) / 2, (wall.start.dy + wall.end.dy) / 2);
        if ((mid - rawWorldPoint).distance < snapRadius * 0.85) {
          snappedPointHighlight = mid;
          activeGreenGuides.add(SnapGuideLine(wall.start, wall.end, label: 'Середина'));
          return mid;
        }
      }
    }

    bool snappedX = false;
    bool snappedY = false;

    if (allowOrtho && snapConfig.snapOrtho90 && referenceStart != null) {
      if ((x - referenceStart.dx).abs() < alignRadius) {
        x = referenceStart.dx;
        snappedX = true;
        activeGreenGuides.add(SnapGuideLine(referenceStart, Offset(x, y), label: '90°'));
      }
      if ((y - referenceStart.dy).abs() < alignRadius) {
        y = referenceStart.dy;
        snappedY = true;
        activeGreenGuides.add(SnapGuideLine(referenceStart, Offset(x, y), label: '0°'));
      }
    }

    if (snapConfig.snapAlignmentLines) {
      for (final wall in walls) {
        for (final corner in [wall.start, wall.end]) {
          if (ignorePoint != null && (corner - ignorePoint).distance < 2.0) continue;
          if (!snappedX && (x - corner.dx).abs() < alignRadius) {
            x = corner.dx;
            snappedX = true;
            activeGreenGuides.add(SnapGuideLine(corner, Offset(x, y)));
          }
          if (!snappedY && (y - corner.dy).abs() < alignRadius) {
            y = corner.dy;
            snappedY = true;
            activeGreenGuides.add(SnapGuideLine(corner, Offset(x, y)));
          }
        }
      }
    }

    if (snapConfig.snapToWallLines) {
      Wall? hitWall;
      Offset? hitProj;
      double bestWallDist = snapRadius * 0.85;

      for (final wall in walls) {
        if (ignorePoint != null && ((wall.start - ignorePoint).distance < 2.0 || (wall.end - ignorePoint).distance < 2.0)) {
          continue;
        }
        final proj = _projectPointOnSegment(Offset(x, y), wall.start, wall.end);
        final d = (Offset(x, y) - proj).distance;
        if (d < bestWallDist) {
          bestWallDist = d;
          hitWall = wall;
          hitProj = proj;
        }
      }

      if (hitWall != null && hitProj != null) {
        snappedPointHighlight = hitProj;
        activeGreenGuides.add(SnapGuideLine(hitWall.start, hitWall.end));
        return hitProj;
      }
    }

    if (snapConfig.snapToGrid) {
      final step = snapConfig.gridStepCm;
      x = snappedX ? x : (x / step).round() * step;
      y = snappedY ? y : (y / step).round() * step;
    }

    final result = Offset(x, y);
    if (snappedX || snappedY) {
      snappedPointHighlight = result;
    }
    return result;
  }'''

if old_snap_point in text:
    text = text.replace(old_snap_point, new_snap_point, 1)
    print('Updated _snapPoint and added _intersectInfiniteLines')
else:
    print('WARNING: old_snap_point not found')

# 3. Update call sites in onScaleStart and onScaleUpdate
old_scale_start = '''                    if (selectedTool == EditorTool.drawWall ||
                        selectedTool == EditorTool.drawRoomBox ||
                        selectedTool == EditorTool.drawDimension) {
                      setState(() {
                        currentStart = _snapPoint(worldPos, allowOrtho: false);
                        currentEnd = currentStart;
                      });'''

new_scale_start = '''                    if (selectedTool == EditorTool.drawWall ||
                        selectedTool == EditorTool.drawRoomBox ||
                        selectedTool == EditorTool.drawDimension) {
                      setState(() {
                        currentStart = _snapPoint(
                          worldPos,
                          allowOrtho: false,
                          preferWallFaces: selectedTool == EditorTool.drawDimension,
                        );
                        currentEnd = currentStart;
                      });'''

if old_scale_start in text:
    text = text.replace(old_scale_start, new_scale_start, 1)
    print('Updated onScaleStart')
else:
    print('WARNING: old_scale_start not found')

old_scale_update = '''                    if ((selectedTool == EditorTool.drawWall || selectedTool == EditorTool.drawDimension) &&
                        currentStart != null) {
                      _startOrUpdateAutoPan(screenPos);
                      setState(() => currentEnd = _snapPoint(worldPos, referenceStart: currentStart, allowOrtho: true));'''

new_scale_update = '''                    if ((selectedTool == EditorTool.drawWall || selectedTool == EditorTool.drawDimension) &&
                        currentStart != null) {
                      _startOrUpdateAutoPan(screenPos);
                      setState(() => currentEnd = _snapPoint(
                        worldPos,
                        referenceStart: currentStart,
                        allowOrtho: true,
                        preferWallFaces: selectedTool == EditorTool.drawDimension,
                      ));'''

if old_scale_update in text:
    text = text.replace(old_scale_update, new_scale_update, 1)
    print('Updated onScaleUpdate')
else:
    print('WARNING: old_scale_update not found')

# 4. Update _startOrUpdateAutoPan
old_autopan = '''          } else if ((selectedTool == EditorTool.drawWall || selectedTool == EditorTool.drawDimension) &&
              currentStart != null) {
            currentEnd = _snapPoint(worldPos, referenceStart: currentStart);'''

new_autopan = '''          } else if ((selectedTool == EditorTool.drawWall || selectedTool == EditorTool.drawDimension) &&
              currentStart != null) {
            currentEnd = _snapPoint(
              worldPos,
              referenceStart: currentStart,
              preferWallFaces: selectedTool == EditorTool.drawDimension,
            );'''

if old_autopan in text:
    text = text.replace(old_autopan, new_autopan, 1)
    print('Updated _startOrUpdateAutoPan')
else:
    print('WARNING: old_autopan not found')

# 5. Add onPointerHover to Listener for real-time snap highlight when hovering with drawDimension
old_listener = '''                onPointerSignal: (event) {'''

new_listener = '''                onPointerHover: (event) {
                  if (selectedTool == EditorTool.drawDimension && !is3DMode) {
                    final worldPos = _screenToWorld(event.localPosition);
                    setState(() {
                      _snapPoint(worldPos, allowOrtho: false, preferWallFaces: true);
                    });
                  }
                },
                onPointerSignal: (event) {'''

if old_listener in text:
    text = text.replace(old_listener, new_listener, 1)
    print('Added onPointerHover to Listener')
else:
    print('WARNING: old_listener not found')

# 6. Add snapToWallFaces switch to _buildSettingsFlyoutContent
old_settings_switches = '''        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Привязка к вершинам и серединам стен', style: TextStyle(fontSize: 11)),
          value: snapConfig.snapToEndpoints,
          onChanged: (v) => setState(() => snapConfig.snapToEndpoints = v ?? true),
        ),'''

new_settings_switches = '''        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Привязка к краям (граням) стен (рулетка)', style: TextStyle(fontSize: 11)),
          value: snapConfig.snapToWallFaces,
          onChanged: (v) => setState(() => snapConfig.snapToWallFaces = v ?? true),
        ),
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Привязка к вершинам и серединам стен', style: TextStyle(fontSize: 11)),
          value: snapConfig.snapToEndpoints,
          onChanged: (v) => setState(() => snapConfig.snapToEndpoints = v ?? true),
        ),'''

if old_settings_switches in text:
    text = text.replace(old_settings_switches, new_settings_switches, 1)
    print('Updated _buildSettingsFlyoutContent')
else:
    print('WARNING: old_settings_switches not found')

# 7. Add snapToWallFaces switch to _showSnapSettingsModal
old_modal_switches = '''              SwitchListTile(
                title: const Text('К концам стен (Endpoint)'),'''

new_modal_switches = '''              SwitchListTile(
                title: const Text('К граням (краям) стен (Face/Edge)'),
                subtitle: const Text('Для точной рулетки и чистовых размеров'),
                value: snapConfig.snapToWallFaces,
                onChanged: (v) {
                  setModalState(() => snapConfig.snapToWallFaces = v);
                  setState(() {});
                },
              ),
              SwitchListTile(
                title: const Text('К концам стен (Endpoint)'),'''

if old_modal_switches in text:
    text = text.replace(old_modal_switches, new_modal_switches, 1)
    print('Updated _showSnapSettingsModal')
else:
    print('WARNING: old_modal_switches not found')

# 8. Draw guide line label badge if present in GridAndWallsPainter
old_guides_draw = '''    for (final g in greenGuides) {
      _drawDashedLine(canvas, g.from, g.to, guidePaint);
      canvas.drawCircle(g.from, 5 / canvasScale, Paint()..color = const Color(0xFF10B981));
    }'''

new_guides_draw = '''    for (final g in greenGuides) {
      _drawDashedLine(canvas, g.from, g.to, guidePaint);
      canvas.drawCircle(g.from, 5 / canvasScale, Paint()..color = const Color(0xFF10B981));
      if (g.label.isNotEmpty && g.from != g.to) {
        final mid = Offset((g.from.dx + g.to.dx) / 2, (g.from.dy + g.to.dy) / 2);
        final tp = TextPainter(
          text: TextSpan(
            text: g.label,
            style: TextStyle(
              color: Colors.white,
              fontSize: 9.0 / canvasScale.clamp(0.5, 2.0),
              fontWeight: FontWeight.bold,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final bg = Rect.fromCenter(center: mid, width: tp.width + 6 / canvasScale, height: tp.height + 4 / canvasScale);
        canvas.drawRRect(
          RRect.fromRectAndRadius(bg, Radius.circular(3 / canvasScale)),
          Paint()..color = const Color(0xFF059669).withValues(alpha: 0.90),
        );
        tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
      }
    }'''

if old_guides_draw in text:
    text = text.replace(old_guides_draw, new_guides_draw, 1)
    print('Updated GridAndWallsPainter guides')
else:
    print('WARNING: old_guides_draw not found')

with open('C:/Users/Artem/.gemini/antigravity/scratch/floor_plan_lab/lib/main.dart', 'w', encoding='utf-8') as f:
    f.write(text)

print('All changes applied successfully!')
