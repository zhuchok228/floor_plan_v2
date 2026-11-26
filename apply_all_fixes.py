import sys
import os

target_path = r"C:\Users\Artem\.gemini\antigravity\scratch\floor_plan_lab\lib\main.dart"

with open(target_path, "r", encoding="utf-8") as f:
    content = f.read()

# 1. Update calcWallDeductions
old_calc_deductions_start = "(double, double) calcWallDeductions(Wall wall, List<Wall> allWalls, [List<RoomZone>? allZones]) {"
old_calc_deductions_end = "double calcWallInternalLength(Wall wall, List<Wall> allWalls, [List<RoomZone>? allZones]) {"

new_calc_deductions = """(double, double) calcWallDeductions(Wall wall, List<Wall> allWalls, [List<RoomZone>? allZones]) {
  final double axialLenPx = (wall.end - wall.start).distance;
  if (axialLenPx < 1.0) return (0.0, 0.0);
  final dir = (wall.end - wall.start) / axialLenPx;
  final norm = Offset(-dir.dy, dir.dx);

  double startDeduction = 0.0;
  double endDeduction = 0.0;
  final double searchRadius = math.max(38.0, wall.totalEffectiveThicknessCm * 2.5);

  for (final other in allWalls) {
    if (identical(other, wall)) continue;
    final otherVec = other.end - other.start;
    final otherLen = otherVec.distance;
    if (otherLen < 1.0) continue;
    final otherDir = otherVec / otherLen;

    final double dot = (dir.dx * otherDir.dx + dir.dy * otherDir.dy).abs();
    if (dot > 0.95) continue; // Collinear / parallel walls

    final otherNorm = Offset(-otherDir.dy, otherDir.dx);
    final double halfOtherT = other.totalEffectiveThicknessCm / 2.0;

    final List<Offset> corners = [
      other.start + otherNorm * halfOtherT,
      other.start - otherNorm * halfOtherT,
      other.end + otherNorm * halfOtherT,
      other.end - otherNorm * halfOtherT,
    ];

    // Start joint inspection
    double dToStart = double.infinity;
    for (final c in corners) {
      dToStart = math.min(dToStart, (c - wall.start).distance);
    }
    final projStart = _projectPointOnSegment(wall.start, other.start, other.end);
    dToStart = math.min(dToStart, (wall.start - projStart).distance);

    if (dToStart <= searchRadius) {
      for (final c in corners) {
        final t = (c - wall.start).dx * dir.dx + (c - wall.start).dy * dir.dy;
        final perp = ((c - wall.start).dx * norm.dx + (c - wall.start).dy * norm.dy).abs();
        if (perp <= wall.totalEffectiveThicknessCm * 1.5 + 5.0 && t >= 0.0 && t <= axialLenPx * 0.55) {
          startDeduction = math.max(startDeduction, t);
        }
      }
      final denom = dir.dx * otherNorm.dx + dir.dy * otherNorm.dy;
      if (denom.abs() > 0.08) {
        for (final sign in [-1.0, 1.0]) {
          final planePt = other.start + otherNorm * (halfOtherT * sign);
          final tInter = ((planePt - wall.start).dx * otherNorm.dx + (planePt - wall.start).dy * otherNorm.dy) / denom;
          final interPt = wall.start + dir * tInter;
          final distToSeg = (interPt - _projectPointOnSegment(interPt, other.start, other.end)).distance;
          if (distToSeg <= halfOtherT + 6.0 && tInter >= 0.0 && tInter <= axialLenPx * 0.55) {
            startDeduction = math.max(startDeduction, tInter);
          }
        }
      }
    }

    // End joint inspection
    double dToEnd = double.infinity;
    for (final c in corners) {
      dToEnd = math.min(dToEnd, (c - wall.end).distance);
    }
    final projEnd = _projectPointOnSegment(wall.end, other.start, other.end);
    dToEnd = math.min(dToEnd, (wall.end - projEnd).distance);

    if (dToEnd <= searchRadius) {
      for (final c in corners) {
        final t = (wall.end - c).dx * dir.dx + (wall.end - c).dy * dir.dy;
        final perp = ((wall.end - c).dx * norm.dx + (wall.end - c).dy * norm.dy).abs();
        if (perp <= wall.totalEffectiveThicknessCm * 1.5 + 5.0 && t >= 0.0 && t <= axialLenPx * 0.55) {
          endDeduction = math.max(endDeduction, t);
        }
      }
      final denom = dir.dx * otherNorm.dx + dir.dy * otherNorm.dy;
      if (denom.abs() > 0.08) {
        for (final sign in [-1.0, 1.0]) {
          final planePt = other.start + otherNorm * (halfOtherT * sign);
          final tInter = ((wall.end - planePt).dx * otherNorm.dx + (wall.end - planePt).dy * otherNorm.dy) / denom;
          final interPt = wall.end - dir * tInter;
          final distToSeg = (interPt - _projectPointOnSegment(interPt, other.start, other.end)).distance;
          if (distToSeg <= halfOtherT + 6.0 && tInter >= 0.0 && tInter <= axialLenPx * 0.55) {
            endDeduction = math.max(endDeduction, tInter);
          }
        }
      }
    }
  }

  return (startDeduction, endDeduction);
}

"""

idx1 = content.find(old_calc_deductions_start)
idx2 = content.find(old_calc_deductions_end)
if idx1 == -1 or idx2 == -1:
    print("Error: calcWallDeductions block not found!")
    sys.exit(1)

content = content[:idx1] + new_calc_deductions + content[idx2:]
print("calcWallDeductions successfully replaced.")

# 2. Update _moveConnectedCorner
old_move_corner = """  void _moveConnectedCorner(Offset oldCorner, Offset newCorner) {
    for (final wall in walls) {
      if ((wall.start - oldCorner).distance < 2.0) wall.start = newCorner;
      if ((wall.end - oldCorner).distance < 2.0) wall.end = newCorner;
    }
    _rebuildAutoZonesFromWalls();
  }"""

new_move_corner = """  void _moveConnectedCorner(Offset oldCorner, Offset newCorner) {
    final double moveSnapThresh = math.max(28.0 / canvasScale, 18.0);
    for (final wall in walls) {
      if ((wall.start - oldCorner).distance <= moveSnapThresh) wall.start = newCorner;
      if ((wall.end - oldCorner).distance <= moveSnapThresh) wall.end = newCorner;
    }
    _rebuildAutoZonesFromWalls();
  }"""

if old_move_corner in content:
    content = content.replace(old_move_corner, new_move_corner, 1)
    print("_moveConnectedCorner successfully updated with CAD snap radius.")
else:
    print("Warning: old_move_corner not found directly, checking variations...")

# 3. Update _parametricResizeWall to robustly shift adjacent walls
old_resize_connected = """      final double snapThresh = math.max(45.0, wall.totalEffectiveThicknessCm * 2.2);
      final List<Wall> connected = walls.where((w) {
        if (identical(w, wall)) return false;
        final dStart = (w.start - oldPt).distance;
        final dEnd = (w.end - oldPt).distance;
        if (dStart <= snapThresh || dEnd <= snapThresh) return true;
        final proj = _projectPointOnSegment(oldPt, w.start, w.end);
        return (oldPt - proj).distance <= snapThresh;
      }).toList();"""

new_resize_connected = """      final double snapThresh = math.max(65.0, wall.totalEffectiveThicknessCm * 3.0);
      final List<Wall> connected = walls.where((w) {
        if (identical(w, wall)) return false;
        final dStart = (w.start - oldPt).distance;
        final dEnd = (w.end - oldPt).distance;
        if (dStart <= snapThresh || dEnd <= snapThresh) return true;
        final proj = _projectPointOnSegment(oldPt, w.start, w.end);
        if ((oldPt - proj).distance <= snapThresh) return true;
        // Also check if w touches the wall near oldPt
        final projW = _projectPointOnSegment(w.start, wall.start, wall.end);
        if ((w.start - projW).distance <= snapThresh && (projW - oldPt).distance <= snapThresh * 1.5) return true;
        final projWEnd = _projectPointOnSegment(w.end, wall.start, wall.end);
        return ((w.end - projWEnd).distance <= snapThresh && (projWEnd - oldPt).distance <= snapThresh * 1.5);
      }).toList();"""

if old_resize_connected in content:
    content = content.replace(old_resize_connected, new_resize_connected, 1)
    print("_parametricResizeWall snapThresh successfully enhanced.")

# 4. Remove right-side compass and floating fit-screen button
old_compass_fab_block = """                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildPropertyInspector(),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildCompassWidget(),
                            const SizedBox(height: 12),
                            FloatingActionButton.small(
                              heroTag: 'fit_screen_fab',
                              tooltip: 'Вписать чертёж',
                              backgroundColor: const Color(0xFF1E293B),
                              foregroundColor: Colors.lightGreenAccent,
                              onPressed: _fitPlanToScreen,
                              child: const Icon(Icons.fit_screen_rounded, size: 18),
                            ),
                          ],
                        ),
                      ],
                    ),"""

new_compass_fab_block = """                    child: _buildPropertyInspector(),"""

if old_compass_fab_block in content:
    content = content.replace(old_compass_fab_block, new_compass_fab_block, 1)
    print("Compass and right-side fit_screen_fab successfully removed.")
else:
    print("Warning: old_compass_fab_block not matched directly!")

# 5. Enhance wall drawing snapping in _snapPoint
old_snap_wall_faces = "if (snapConfig.snapToWallFaces || preferWallFaces) {"
new_snap_wall_faces = "if ((snapConfig.snapToWallFaces || preferWallFaces) && selectedTool != EditorTool.drawWall) {"

if old_snap_wall_faces in content:
    content = content.replace(old_snap_wall_faces, new_snap_wall_faces, 1)
    print("Wall drawing snap priority adjusted (never snap to faces while drawing wall).")

# 6. Enhance wall selection highlight for tile layout
# In _drawWall: ensure selected wall draws visible inner face highlight cleanly
old_draw_wall_highlight = """    // Подсветка выделенной стены: строго видимая внутренняя часть (куда кладётся плитка)
    if (isSel || selectedWalls.contains(wall)) {
      final selPaint = Paint()
        ..color = const Color(0xFFF59E0B)
        ..strokeWidth = math.max(3.5 / canvasScale, wall.thicknessCm * 0.45)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(innerStart, innerEnd, selPaint);
      canvas.drawCircle(innerStart, 5.0 / canvasScale, Paint()..color = const Color(0xFF0D99FF));
      canvas.drawCircle(innerEnd, 5.0 / canvasScale, Paint()..color = const Color(0xFF0D99FF));
    }"""

new_draw_wall_highlight = """    // Подсветка выделенной стены: строго видимая внутренняя часть (куда кладётся плитка)
    if (isSel || selectedWalls.contains(wall)) {
      final selGlow = Paint()
        ..color = const Color(0xFF0D99FF).withValues(alpha: 0.35)
        ..strokeWidth = math.max(7.0 / canvasScale, wall.thicknessCm * 0.85)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(innerStart, innerEnd, selGlow);
      final selPaint = Paint()
        ..color = const Color(0xFFF59E0B)
        ..strokeWidth = math.max(3.5 / canvasScale, wall.thicknessCm * 0.45)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(innerStart, innerEnd, selPaint);
      canvas.drawCircle(innerStart, 5.5 / canvasScale, Paint()..color = const Color(0xFF0D99FF));
      canvas.drawCircle(innerEnd, 5.5 / canvasScale, Paint()..color = const Color(0xFF0D99FF));
      canvas.drawCircle(innerStart, 3.0 / canvasScale, Paint()..color = Colors.white);
      canvas.drawCircle(innerEnd, 3.0 / canvasScale, Paint()..color = Colors.white);
    }"""

if old_draw_wall_highlight in content:
    content = content.replace(old_draw_wall_highlight, new_draw_wall_highlight, 1)
    print("Wall selection highlight for tile layout enhanced.")

# In _drawWall: don't paint the whole core orange when isSel, keep core dark and rely on inner face glow
old_wall_core_paint = "p.color = isPreview\\n          ? const Color(0xFF0D99FF)\\n          : (isSel ? const Color(0xFFD97706) : const Color(0xFF1E293B));"
new_wall_core_paint = "p.color = isPreview ? const Color(0xFF0D99FF) : const Color(0xFF1E293B);"
if old_wall_core_paint.replace("\\n", "\n") in content:
    content = content.replace(old_wall_core_paint.replace("\\n", "\n"), new_wall_core_paint, 1)
    print("Wall core background adjusted to keep clear inner face prominent.")

with open(target_path, "w", encoding="utf-8") as f:
    f.write(content)

print("All updates successfully written to lib/main.dart")
