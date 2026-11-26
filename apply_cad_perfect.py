with open(r'C:\Users\Artem\.gemini\antigravity\scratch\floor_plan_lab\lib\main.dart', 'r', encoding='utf-8') as f:
    text = f.read()

# 1. Update calcWallDeductions to use RoomZone and better geometric penetration
calc_start = text.find('(double, double) calcWallDeductions(Wall wall, List<Wall> allWalls)')
calc_end = text.find('Offset? _intersectInfiniteLines(')
assert calc_start != -1 and calc_end != -1, "calc block not found"

new_calc_code = """(double, double) calcWallDeductions(Wall wall, List<Wall> allWalls, [List<RoomZone>? allZones]) {
  final double axialLenPx = (wall.end - wall.start).distance;
  if (axialLenPx < 1.0) return (0.0, 0.0);
  final dir = (wall.end - wall.start) / axialLenPx;

  // 1. Приоритет: точный размер грани внутреннего помещения RoomZone (чистый внутренний просвет в свету)
  if (allZones != null && allZones.isNotEmpty) {
    for (final zone in allZones) {
      final poly = zone.polygon;
      final int n = poly.length;
      for (int i = 0; i < n; i++) {
        final p1 = poly[i];
        final p2 = poly[(i + 1) % n];
        final edgeVec = p2 - p1;
        final edgeLen = edgeVec.distance;
        if (edgeLen < 5.0) continue;
        final edgeDir = edgeVec / edgeLen;

        final double dot = (dir.dx * edgeDir.dx + dir.dy * edgeDir.dy).abs();
        if (dot >= 0.94) {
          final edgeMid = (p1 + p2) / 2.0;
          final projMid = _projectPointOnSegment(edgeMid, wall.start, wall.end);
          final distToWall = (edgeMid - projMid).distance;
          final maxAllowedDist = wall.totalEffectiveThicknessCm * 1.5;
          if (distToWall <= maxAllowedDist) {
            final t1 = (p1 - wall.start).dx * dir.dx + (p1 - wall.start).dy * dir.dy;
            final t2 = (p2 - wall.start).dx * dir.dx + (p2 - wall.start).dy * dir.dy;
            final minT = math.min(t1, t2).clamp(0.0, axialLenPx);
            final maxT = math.max(t1, t2).clamp(0.0, axialLenPx);
            if (maxT - minT >= 10.0) {
              final sDed = minT;
              final eDed = (axialLenPx - maxT).clamp(0.0, axialLenPx);
              return (sDed, eDed);
            }
          }
        }
      }
    }
  }

  // 2. Геометрический расчет по пересечениям граней смежных стен
  double startDeduction = 0.0;
  double endDeduction = 0.0;
  final double searchRadius = math.max(35.0, wall.totalEffectiveThicknessCm * 2.2);

  for (final other in allWalls) {
    if (identical(other, wall)) continue;
    final otherLen = (other.end - other.start).distance;
    if (otherLen < 1.0) continue;
    final otherDir = (other.end - other.start) / otherLen;
    final dot = (dir.dx * otherDir.dx + dir.dy * otherDir.dy).abs();
    if (dot >= 0.88) continue;

    final otherHalfT = other.totalEffectiveThicknessCm / 2.0;
    final otherNormal = Offset(-otherDir.dy, otherDir.dx);

    final projStart = _projectPointOnSegment(wall.start, other.start, other.end);
    if ((wall.start - projStart).distance <= searchRadius) {
      final d1 = ((other.start + otherNormal * otherHalfT) - wall.start).dx * dir.dx +
                 ((other.start + otherNormal * otherHalfT) - wall.start).dy * dir.dy;
      final d2 = ((other.start - otherNormal * otherHalfT) - wall.start).dx * dir.dx +
                 ((other.start - otherNormal * otherHalfT) - wall.start).dy * dir.dy;
      final maxD = math.max(d1, d2);
      if (maxD > 0 && maxD <= searchRadius) {
        startDeduction = math.max(startDeduction, maxD);
      } else {
        startDeduction = math.max(startDeduction, otherHalfT);
      }
    }

    final projEnd = _projectPointOnSegment(wall.end, other.start, other.end);
    if ((wall.end - projEnd).distance <= searchRadius) {
      final d1 = (wall.end - (other.start + otherNormal * otherHalfT)).dx * dir.dx +
                 (wall.end - (other.start + otherNormal * otherHalfT)).dy * dir.dy;
      final d2 = (wall.end - (other.start - otherNormal * otherHalfT)).dx * dir.dx +
                 (wall.end - (other.start - otherNormal * otherHalfT)).dy * dir.dy;
      final maxD = math.max(d1, d2);
      if (maxD > 0 && maxD <= searchRadius) {
        endDeduction = math.max(endDeduction, maxD);
      } else {
        endDeduction = math.max(endDeduction, otherHalfT);
      }
    }
  }

  return (startDeduction, endDeduction);
}

double calcWallInternalLength(Wall wall, List<Wall> allWalls, [List<RoomZone>? allZones]) {
  final double axialLenPx = (wall.end - wall.start).distance;
  if (axialLenPx < 1.0) return 0.0;
  final (startDeduction, endDeduction) = calcWallDeductions(wall, allWalls, allZones);
  return math.max(0.0, (axialLenPx - startDeduction - endDeduction) / 100.0);
}

"""

text = text[:calc_start] + new_calc_code + text[calc_end:]
print("1. calcWallDeductions updated.")

# 2. Update _parametricResizeWall to use snapThresh = 45cm and T-junction detection
old_param_fn_start = text.find('void _parametricResizeWall(Wall wall, double deltaLenPx, int mode) {')
old_param_fn_end = text.find('void _showQuickWallDimensionDialog(')
assert old_param_fn_start != -1 and old_param_fn_end != -1, "param_fn not found"

new_param_fn = """void _parametricResizeWall(Wall wall, double deltaLenPx, int mode) {
    if (deltaLenPx.abs() < 0.1) return;
    _recordSnapshotForUndo();

    final wallVec = wall.end - wall.start;
    final wallLen = wallVec.distance;
    if (wallLen < 1.0) return;
    final dir = wallVec / wallLen;

    void shiftEndpointAndConnected({
      required Offset targetEnd,
      required bool isStartPoint,
      required Offset shiftVec,
    }) {
      final oldPt = isStartPoint ? wall.start : wall.end;
      final newPt = oldPt + shiftVec;

      final double snapThresh = math.max(45.0, wall.totalEffectiveThicknessCm * 2.2);
      final List<Wall> connected = walls.where((w) {
        if (identical(w, wall)) return false;
        final dStart = (w.start - oldPt).distance;
        final dEnd = (w.end - oldPt).distance;
        if (dStart <= snapThresh || dEnd <= snapThresh) return true;
        final proj = _projectPointOnSegment(oldPt, w.start, w.end);
        return (oldPt - proj).distance <= snapThresh;
      }).toList();

      for (final adj in connected) {
        final adjVec = adj.end - adj.start;
        final adjLen = adjVec.distance;
        if (adjLen < 1.0) continue;
        final adjDir = adjVec / adjLen;
        final double dot = (dir.dx * adjDir.dx + dir.dy * adjDir.dy).abs();

        final bool adjStartMatches = (adj.start - oldPt).distance <= (adj.end - oldPt).distance;
        final Offset otherAdjEnd = adjStartMatches ? adj.end : adj.start;

        if (dot < 0.35) {
          // Перпендикулярная стена: смещаем целиком параллельно
          adj.start += shiftVec;
          adj.end += shiftVec;

          for (final op in openings) {
            final proj = _projectPointOnSegment(op.position, adj.start - shiftVec, adj.end - shiftVec);
            if ((op.position - proj).distance < 12.0) {
              op.position += shiftVec;
            }
          }
          for (final el in electricalItems) {
            final proj = _projectPointOnSegment(el.position, adj.start - shiftVec, adj.end - shiftVec);
            if ((el.position - proj).distance < 12.0) {
              el.position += shiftVec;
            }
          }

          for (final nextWall in walls) {
            if (identical(nextWall, adj) || identical(nextWall, wall)) continue;
            if ((nextWall.start - otherAdjEnd).distance <= snapThresh) {
              final nextVec = nextWall.end - nextWall.start;
              final nextLen = nextVec.distance;
              if (nextLen > 1.0) {
                final nextDot = (dir.dx * (nextVec.dx / nextLen) + dir.dy * (nextVec.dy / nextLen)).abs();
                if (nextDot > 0.65) {
                  nextWall.start += shiftVec;
                }
              }
            } else if ((nextWall.end - otherAdjEnd).distance <= snapThresh) {
              final nextVec = nextWall.end - nextWall.start;
              final nextLen = nextVec.distance;
              if (nextLen > 1.0) {
                final nextDot = (dir.dx * (nextVec.dx / nextLen) + dir.dy * (nextVec.dy / nextLen)).abs();
                if (nextDot > 0.65) {
                  nextWall.end += shiftVec;
                }
              }
            }
          }
        } else {
          if (adjStartMatches) {
            adj.start = newPt;
          } else {
            adj.end = newPt;
          }
        }
      }

      if (isStartPoint) {
        wall.start = newPt;
      } else {
        wall.end = newPt;
      }
    }

    if (mode == 1) {
      shiftEndpointAndConnected(targetEnd: wall.end, isStartPoint: false, shiftVec: dir * deltaLenPx);
    } else if (mode == -1) {
      shiftEndpointAndConnected(targetEnd: wall.start, isStartPoint: true, shiftVec: -dir * deltaLenPx);
    } else {
      final halfDelta = deltaLenPx / 2.0;
      shiftEndpointAndConnected(targetEnd: wall.start, isStartPoint: true, shiftVec: -dir * halfDelta);
      shiftEndpointAndConnected(targetEnd: wall.end, isStartPoint: false, shiftVec: dir * halfDelta);
    }

    _rebuildAutoZonesFromWalls();
    _autoSaveCurrentProject();
  }

  """

text = text[:old_param_fn_start] + new_param_fn + text[old_param_fn_end:]
print("2. _parametricResizeWall upgraded with robust snapping.")

# 3. In _drawWall: replace old deduction loop and restrict highlight to visible inner face [innerStart, innerEnd]
drawwall_start = text.find('// Расчёт вычетов на сопряжённые угловые и примыкающие стены (чистый внутренний размер в свету)')
drawwall_end = text.find('// Отрисовка слоев отделки стены (штукатурка, плитка, клей)')
assert drawwall_start != -1 and drawwall_end != -1, "drawwall deduction block not found"

new_drawwall_ded = """// Расчёт вычетов с максимальной точностью по RoomZone или сопряжённым граням
    final (startDeduction, endDeduction) = calcWallDeductions(wall, walls, zones);
    final double internalLenPx = (axialLenPx - startDeduction - endDeduction).clamp(0.0, double.infinity);
    final double internalLenM = internalLenPx / 100.0;

    // Внутренние опорные точки грани стены (чистый размер в свету для раскладки плитки)
    final innerStart = wall.start + dir * startDeduction;
    final innerEnd = wall.end - dir * endDeduction;
    final mid = Offset((innerStart.dx + innerEnd.dx) / 2, (innerStart.dy + innerEnd.dy) / 2);

    // Подсветка выделенной стены: строго видимая внутренняя часть (куда кладётся плитка)
    if (isSel || selectedWalls.contains(wall)) {
      final selPaint = Paint()
        ..color = const Color(0xFFF59E0B)
        ..strokeWidth = math.max(3.5 / canvasScale, wall.thicknessCm * 0.45)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(innerStart, innerEnd, selPaint);
      canvas.drawCircle(innerStart, 5.0 / canvasScale, Paint()..color = const Color(0xFF0D99FF));
      canvas.drawCircle(innerEnd, 5.0 / canvasScale, Paint()..color = const Color(0xFF0D99FF));
    }

    """

text = text[:drawwall_start] + new_drawwall_ded + text[drawwall_end:]
print("3. _drawWall deduction and visible inner face highlight updated.")

# 4. Continuous wall chain drawing in _finishDrawingShape
old_finish_wall = """    if (selectedTool == EditorTool.drawWall) {
      if ((currentEnd! - currentStart!).distance >= 5.0) {
        _recordSnapshotForUndo();
        walls.add(Wall(currentStart!, currentEnd!, thicknessCm: currentThicknessCm));
        _rebuildAutoZonesFromWalls();
      }
    }"""

new_finish_wall = """    if (selectedTool == EditorTool.drawWall) {
      if ((currentEnd! - currentStart!).distance >= 5.0) {
        _recordSnapshotForUndo();
        final newEnd = currentEnd!;
        walls.add(Wall(currentStart!, newEnd, thicknessCm: currentThicknessCm));
        _rebuildAutoZonesFromWalls();
        _autoSaveCurrentProject();

        bool closedLoop = walls.any((w) => (w.start - newEnd).distance < 8.0 && !identical(w, walls.last));
        if (closedLoop) {
          currentStart = null;
          currentEnd = null;
          selectedTool = EditorTool.overview;
        } else {
          currentStart = newEnd;
          currentEnd = newEnd;
        }
        return;
      }
    }"""

assert old_finish_wall in text, "old_finish_wall not found"
text = text.replace(old_finish_wall, new_finish_wall, 1)
print("4. Continuous wall chain drawing enabled.")

# 5. Live floating dimension badge while drawing
old_preview_wall = """      if (selectedTool == EditorTool.drawWall) {
        _drawWall(canvas, Wall(currentStart!, currentEnd!, thicknessCm: currentThicknessCm), isPreview: true);
      }"""

new_preview_wall = """      if (selectedTool == EditorTool.drawWall) {
        _drawWall(canvas, Wall(currentStart!, currentEnd!, thicknessCm: currentThicknessCm), isPreview: true);
        final pVec = currentEnd! - currentStart!;
        final pLen = pVec.distance;
        if (pLen > 5.0) {
          final liveLenM = pLen / 100.0;
          final liveLenText = (unitFormat == UnitFormat.millimeters)
              ? '${(liveLenM * 1000.0).round()} мм'
              : '${liveLenM.toStringAsFixed(2)} м';
          final pMid = (currentStart! + currentEnd!) / 2.0;
          final pDir = pVec / pLen;
          final pNorm = Offset(-pDir.dy, pDir.dx);
          final badgeCenter = pMid + pNorm * (currentThicknessCm / 2.0 + 16.0 / canvasScale);
          
          final tp = TextPainter(
            text: TextSpan(
              text: liveLenText,
              style: TextStyle(
                color: Colors.white,
                fontSize: 11 / canvasScale.clamp(0.5, 2.0),
                fontWeight: FontWeight.bold,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          final bg = Rect.fromCenter(
            center: badgeCenter,
            width: tp.width + 12 / canvasScale,
            height: tp.height + 6 / canvasScale,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(bg, Radius.circular(6 / canvasScale)),
            Paint()..color = const Color(0xFF0284C7).withValues(alpha: 0.95),
          );
          tp.paint(canvas, badgeCenter - Offset(tp.width / 2, tp.height / 2));
        }
      }"""

assert old_preview_wall in text, "old_preview_wall not found"
text = text.replace(old_preview_wall, new_preview_wall, 1)
print("5. Live floating dimension badge while drawing enabled.")

with open(r'C:\Users\Artem\.gemini\antigravity\scratch\floor_plan_lab\lib\main.dart', 'w', encoding='utf-8') as f:
    f.write(text)

print("SUCCESS: ALL CAD IMPROVEMENTS APPLIED!")
