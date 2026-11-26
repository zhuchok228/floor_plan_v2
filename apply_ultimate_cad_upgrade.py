with open(r'C:\Users\Artem\.gemini\antigravity\scratch\floor_plan_lab\lib\main.dart', 'r', encoding='utf-8') as f:
    content = f.read()

# Replace the old local deduction loop in _drawWall with calcWallDeductions(wall, walls, zones)
old_drawwall_ded = """    // Расчёт вычетов на сопряжённые угловые и примыкающие стены (чистый внутренний размер в свету)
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

      // Проверка примыкания начала текущей стены к other (угол или T-стык)
      final projStart = _projectPointOnSegment(wall.start, other.start, other.end);
      if ((wall.start - projStart).distance <= math.max(25.0, otherHalfT + 8.0)) {
        startDeduction = math.max(startDeduction, otherHalfT.clamp(0.0, axialLenPx / 2.0));
      }

      // Проверка примыкания конца текущей стены к other (угол или T-стык)
      final projEnd = _projectPointOnSegment(wall.end, other.start, other.end);
      if ((wall.end - projEnd).distance <= math.max(25.0, otherHalfT + 8.0)) {
        endDeduction = math.max(endDeduction, otherHalfT.clamp(0.0, axialLenPx / 2.0));
      }
    }

    final double internalLenPx = (axialLenPx - startDeduction - endDeduction).clamp(0.0, double.infinity);
    final double internalLenM = internalLenPx / 100.0;

    // Внутренние опорные точки грани стены
    final innerStart = wall.start + dir * startDeduction;
    final innerEnd = wall.end - dir * endDeduction;
    final mid = Offset((innerStart.dx + innerEnd.dx) / 2, (innerStart.dy + innerEnd.dy) / 2);

// Засечки убраны для монолитности стыков углов"""

new_drawwall_ded = """    // Расчёт вычетов с максимальной точностью по RoomZone или сопряжённым граням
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
    }"""

assert old_drawwall_ded in content, "old_drawwall_ded not found"
content = content.replace(old_drawwall_ded, new_drawwall_ded, 1)
print("3. Replaced old deduction loop in _drawWall with calcWallDeductions(wall, walls, zones).")

# 4. Continuous wall chain drawing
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

assert old_finish_wall in content, "old_finish_wall not found"
content = content.replace(old_finish_wall, new_finish_wall, 1)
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

assert old_preview_wall in content, "old_preview_wall not found"
content = content.replace(old_preview_wall, new_preview_wall, 1)
print("5. Live floating dimension badge while drawing enabled.")

with open(r'C:\Users\Artem\.gemini\antigravity\scratch\floor_plan_lab\lib\main.dart', 'w', encoding='utf-8') as f:
    f.write(content)

print("ALL CHANGES WRITTEN SUCCESSFULLY!")
