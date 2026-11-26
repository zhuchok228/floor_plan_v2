import re

with open(r'C:\Users\Artem\.gemini\antigravity\scratch\floor_plan_lab\lib\main.dart', 'r', encoding='utf-8') as f:
    content = f.read()

# 1. Update calcWallInternalLength and add calcWallDeductions
deductions_code = '''(double, double) calcWallDeductions(Wall wall, List<Wall> allWalls) {
  final double axialLenPx = (wall.end - wall.start).distance;
  if (axialLenPx < 1.0) return (0.0, 0.0);
  final dir = (wall.end - wall.start) / axialLenPx;

  double startDeduction = 0.0;
  double endDeduction = 0.0;

  for (final other in allWalls) {
    if (identical(other, wall)) continue;
    final otherLen = (other.end - other.start).distance;
    if (otherLen < 1.0) continue;
    final otherDir = (other.end - other.start) / otherLen;
    final dot = (dir.dx * otherDir.dx + dir.dy * otherDir.dy).abs();
    if (dot >= 0.88) continue;

    final double otherHalfT = other.totalEffectiveThicknessCm / 2.0;

    final projStart = _projectPointOnSegment(wall.start, other.start, other.end);
    if ((wall.start - projStart).distance <= math.max(25.0, otherHalfT + 8.0)) {
      startDeduction = math.max(startDeduction, otherHalfT.clamp(0.0, axialLenPx / 2.0));
    }

    final projEnd = _projectPointOnSegment(wall.end, other.start, other.end);
    if ((wall.end - projEnd).distance <= math.max(25.0, otherHalfT + 8.0)) {
      endDeduction = math.max(endDeduction, otherHalfT.clamp(0.0, axialLenPx / 2.0));
    }
  }

  return (startDeduction, endDeduction);
}

double calcWallInternalLength(Wall wall, List<Wall> allWalls) {
  final double axialLenPx = (wall.end - wall.start).distance;
  if (axialLenPx < 1.0) return 0.0;
  final (startDeduction, endDeduction) = calcWallDeductions(wall, allWalls);
  final double internalLenPx = (axialLenPx - startDeduction - endDeduction).clamp(0.0, double.infinity);
  return internalLenPx / 100.0;
}'''

calc_pattern = re.compile(r'double calcWallInternalLength\(Wall wall, List<Wall> allWalls\) \{[\s\S]*?return internalLenPx / 100\.0;\s*\}', re.MULTILINE)
if not calc_pattern.search(content):
    print("ERROR: calcWallInternalLength pattern not found")
else:
    content = calc_pattern.sub(deductions_code, content)
    print("Replaced calcWallInternalLength with calcWallDeductions")

# 2. Add _parametricResizeWall and _showQuickWallDimensionDialog
parametric_methods = '''  void _parametricResizeWall(Wall wall, double deltaLenPx, int mode) {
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

      final List<Wall> connected = walls.where((w) => !identical(w, wall) &&
        ((w.start - oldPt).distance < 3.0 || (w.end - oldPt).distance < 3.0)).toList();

      for (final adj in connected) {
        final adjVec = adj.end - adj.start;
        final adjLen = adjVec.distance;
        if (adjLen < 1.0) continue;
        final adjDir = adjVec / adjLen;
        final double dot = (dir.dx * adjDir.dx + dir.dy * adjDir.dy).abs();

        final bool adjStartMatches = (adj.start - oldPt).distance < 3.0;
        final Offset otherAdjEnd = adjStartMatches ? adj.end : adj.start;

        if (dot < 0.35) {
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
            if ((nextWall.start - otherAdjEnd).distance < 3.0) {
              final nextVec = nextWall.end - nextWall.start;
              final nextLen = nextVec.distance;
              if (nextLen > 1.0) {
                final nextDot = (dir.dx * (nextVec.dx / nextLen) + dir.dy * (nextVec.dy / nextLen)).abs();
                if (nextDot > 0.65) {
                  nextWall.start += shiftVec;
                }
              }
            } else if ((nextWall.end - otherAdjEnd).distance < 3.0) {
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

  void _showQuickWallDimensionDialog(int wallIndex) {
    final wall = walls[wallIndex];
    final double curInternalM = calcWallInternalLength(wall, walls);
    final curMm = (curInternalM * 1000.0).round();
    final ctrl = TextEditingController(text: curMm.toString());
    int selectedDirMode = 1;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDlgState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF0F172A),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFF334155), width: 1.2),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD97706).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.straighten_rounded, color: Color(0xFFF59E0B), size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Размер стены в свету',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Текущий размер: $curMm мм',
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Новая длина (мм):',
                    style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: ctrl,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: const Color(0xFF1E293B),
                      suffixText: 'мм',
                      suffixStyle: const TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFF475569)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFF0D99FF), width: 1.8),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Направление расширения / сдвига:',
                    style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: selectedDirMode == -1 ? const Color(0xFF0284C7).withValues(alpha: 0.25) : Colors.transparent,
                            side: BorderSide(
                              color: selectedDirMode == -1 ? const Color(0xFF38BDF8) : const Color(0xFF334155),
                              width: selectedDirMode == -1 ? 1.8 : 1.0,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () => setDlgState(() => selectedDirMode = -1),
                          icon: const Icon(Icons.arrow_back_rounded, size: 16, color: Colors.white),
                          label: const Text('Влево', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: selectedDirMode == 0 ? const Color(0xFF0284C7).withValues(alpha: 0.25) : Colors.transparent,
                            side: BorderSide(
                              color: selectedDirMode == 0 ? const Color(0xFF38BDF8) : const Color(0xFF334155),
                              width: selectedDirMode == 0 ? 1.8 : 1.0,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () => setDlgState(() => selectedDirMode = 0),
                          icon: const Icon(Icons.compare_arrows_rounded, size: 16, color: Colors.white),
                          label: const Text('Симметр.', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: selectedDirMode == 1 ? const Color(0xFF0284C7).withValues(alpha: 0.25) : Colors.transparent,
                            side: BorderSide(
                              color: selectedDirMode == 1 ? const Color(0xFF38BDF8) : const Color(0xFF334155),
                              width: selectedDirMode == 1 ? 1.8 : 1.0,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () => setDlgState(() => selectedDirMode = 1),
                          icon: const Icon(Icons.arrow_forward_rounded, size: 16, color: Colors.white),
                          label: const Text('Вправо', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () {
                      Navigator.pop(context);
                      _showEditWallDialog(wallIndex);
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Icon(Icons.tune_rounded, size: 15, color: Color(0xFF94A3B8)),
                          SizedBox(width: 6),
                          Text('Настроить слои стены (пирог, материалы)...', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5, decoration: TextDecoration.underline)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Отмена', style: TextStyle(color: Colors.white60)),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0D99FF),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () {
                  final newMm = double.tryParse(ctrl.text.replaceAll(',', '.'));
                  if (newMm != null && newMm > 50.0) {
                    final double targetM = newMm / 1000.0;
                    final double deltaM = targetM - curInternalM;
                    final double deltaPx = deltaM * 100.0;
                    setState(() {
                      _parametricResizeWall(wall, deltaPx, selectedDirMode);
                    });
                  }
                  Navigator.pop(context);
                },
                child: const Text('Применить', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }
'''

# Insert parametric_methods right before _showEditWallDialog
show_edit_wall_pos = content.find('void _showEditWallDialog(')
if show_edit_wall_pos != -1:
    content = content[:show_edit_wall_pos] + parametric_methods + '\n  ' + content[show_edit_wall_pos:]
    print("Inserted _parametricResizeWall and _showQuickWallDimensionDialog")
else:
    print("ERROR: could not find _showEditWallDialog")

# 3. Update _onTapCanvas to separate wall dimension badge tap from wall body selection tap
old_wall_tap_pattern = re.compile(r'for\s*\(int\s+i\s*=\s*0;\s*i\s*<\s*walls\.length;\s*i\+\+\)\s*\{\s*final\s+proj\s*=\s*_projectPointOnSegment\(worldPos,\s*walls\[i\]\.start,\s*walls\[i\]\.end\);\s*if\s*\(\(worldPos\s*-\s*proj\)\.distance\s*<\s*18\.0\s*/\s*canvasScale\)\s*\{\s*setState\(\(\)\s*\{\s*selectedWall\s*=\s*walls\[i\];\s*selectedWallSide\s*=\s*1;\s*selectedObject\s*=\s*null;\s*selectedOpening\s*=\s*null;\s*\}\);\s*_showEditWallDialog\(i,\s*targetSideSign:\s*1\);\s*return;\s*\}\s*\}')

new_wall_tap_code = '''    // 1. Клик по размерному бейджу стены (быстрое редактирование длины со сдвигом)
    for (int i = 0; i < walls.length; i++) {
      final w = walls[i];
      final double axialLenPx = (w.end - w.start).distance;
      if (axialLenPx >= 1.0) {
        final dir = (w.end - w.start) / axialLenPx;
        final (startDed, endDed) = calcWallDeductions(w, walls);
        final innerStart = w.start + dir * startDed;
        final innerEnd = w.end - dir * endDed;
        final badgeMid = Offset((innerStart.dx + innerEnd.dx) / 2, (innerStart.dy + innerEnd.dy) / 2);

        if ((worldPos - badgeMid).distance < 28.0 / canvasScale) {
          setState(() {
            selectedWall = w;
            selectedWallSide = 1;
            selectedObject = null;
            selectedOpening = null;
          });
          _showQuickWallDimensionDialog(i);
          return;
        }
      }
    }

    // 2. Клик по телу стены (выделение плоскости стены без всплывающего окна)
    for (int i = 0; i < walls.length; i++) {
      final proj = _projectPointOnSegment(worldPos, walls[i].start, walls[i].end);
      if ((worldPos - proj).distance < 18.0 / canvasScale) {
        setState(() {
          selectedWall = walls[i];
          selectedWallSide = 1;
          selectedObject = null;
          selectedOpening = null;
        });
        return;
      }
    }'''

if old_wall_tap_pattern.search(content):
    content = old_wall_tap_pattern.sub(new_wall_tap_code, content)
    print("Replaced 2D wall tap logic in _onTapCanvas")
else:
    print("ERROR: old_wall_tap_pattern not matched")

# 4. In _showEditWallDialog, replace old length move with _parametricResizeWall
old_dialog_len_pattern = re.compile(r'if\s*\(nw\s*>\s*0\)\s*\{\s*final\s+targetAxialM\s*=\s*nw\s*\+\s*cornerDeductionM;\s*final\s+d\s*=\s*\(wall\.end\s*-\s*wall\.start\)\.distance;\s*if\s*\(d\s*>\s*0\)\s*_moveConnectedCorner\(wall\.end,\s*wall\.start\s*\+\s*\(\(wall\.end\s*-\s*wall\.start\)\s*/\s*d\)\s*\*\s*\(targetAxialM\s*\*\s*100\.0\)\);\s*\}')
new_dialog_len_code = '''if (nw > 0) {
                      final double deltaInternalM = nw - curInternalLen;
                      final double deltaPx = deltaInternalM * 100.0;
                      if (deltaPx.abs() > 0.1) {
                        _parametricResizeWall(wall, deltaPx, 1);
                      }
                    }'''
if old_dialog_len_pattern.search(content):
    content = old_dialog_len_pattern.sub(new_dialog_len_code, content)
    print("Updated _showEditWallDialog to use _parametricResizeWall")
else:
    print("ERROR: old_dialog_len_pattern not matched")

with open(r'C:\Users\Artem\.gemini\antigravity\scratch\floor_plan_lab\lib\main.dart', 'w', encoding='utf-8') as f:
    f.write(content)

print("Step 1 finished successfully!")
