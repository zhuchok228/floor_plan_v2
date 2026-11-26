with open(r'C:\Users\Artem\.gemini\antigravity\scratch\floor_plan_lab\lib\main.dart', 'r', encoding='utf-8') as f:
    content = f.read()

# 1. Replace calcWallInternalLength
target_calc = """double calcWallInternalLength(Wall wall, List<Wall> allWalls) {
  final double axialLenPx = (wall.end - wall.start).distance;
  if (axialLenPx < 1.0) return 0.0;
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
  return math.max(0.0, (axialLenPx - startDeduction - endDeduction) / 100.0);
}"""

replacement_calc = """(double, double) calcWallDeductions(Wall wall, List<Wall> allWalls) {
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
  return math.max(0.0, (axialLenPx - startDeduction - endDeduction) / 100.0);
}"""

assert target_calc in content, "target_calc not found"
content = content.replace(target_calc, replacement_calc, 1)
print("1. calcWallDeductions added.")

# 2. Add _parametricResizeWall and _showQuickWallDimensionDialog before _showEditWallDialog
target_before_show_edit = "  void _showEditWallDialog(int wallIndex, {int targetSideSign = 1}) {"
assert target_before_show_edit in content, "target_before_show_edit not found"

parametric_methods = """  void _parametricResizeWall(Wall wall, double deltaLenPx, int mode) {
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

"""
content = content.replace(target_before_show_edit, parametric_methods + target_before_show_edit, 1)
print("2. Parametric methods added.")

# 3. Update 2D wall tap in _onTapCanvas
target_wall_tap = """    for (int i = 0; i < walls.length; i++) {
      final proj = _projectPointOnSegment(worldPos, walls[i].start, walls[i].end);
      if ((worldPos - proj).distance < 18.0 / canvasScale) {
        setState(() {
          selectedWall = walls[i];
          selectedWallSide = 1;
          selectedObject = null;
          selectedOpening = null;
        });
        _showEditWallDialog(i, targetSideSign: 1);
        return;
      }
    }"""

replacement_wall_tap = """    // 1. Клик по размерному бейджу стены (быстрое редактирование длины со сдвигом)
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

    // 2. Клик по телу стены (выделение плоскости стены)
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
    }"""

assert target_wall_tap in content, "target_wall_tap not found"
content = content.replace(target_wall_tap, replacement_wall_tap, 1)
print("3. Wall tap logic updated.")

# 4. In _showEditWallDialog, use _parametricResizeWall
target_dialog_move = """                    if (nw > 0) {
                      final targetAxialM = nw + cornerDeductionM;
                      final d = (wall.end - wall.start).distance;
                      if (d > 0) _moveConnectedCorner(wall.end, wall.start + ((wall.end - wall.start) / d) * (targetAxialM * 100.0));
                    }"""

replacement_dialog_move = """                    if (nw > 0) {
                      final double deltaInternalM = nw - curInternalLen;
                      final double deltaPx = deltaInternalM * 100.0;
                      if (deltaPx.abs() > 0.1) {
                        _parametricResizeWall(wall, deltaPx, 1);
                      }
                    }"""

assert target_dialog_move in content, "target_dialog_move not found"
content = content.replace(target_dialog_move, replacement_dialog_move, 1)
print("4. _showEditWallDialog updated.")

# 5. Isometric3DPlanPainter: Wall selection highlight clipping & 3D corner junction patches
target_sel_faces = """      final bool isSelA = (wall == selectedWall && (selectedWallSide == null || selectedWallSide! >= 0));
      final bool isSelB = (wall == selectedWall && (selectedWallSide != null && selectedWallSide! < 0));

      {
        final prB1 = project(b1);
        final prB2 = project(b2);
        final prT2 = project(t2);
        final prT1 = project(t1);
        final avgDepth = (prB1.$2 + prB2.$2 + prT2.$2 + prT1.$2) / 4.0;

        ui.Shader? shaderA;
        if (imgSideA != null) {
          shaderA = _createPerspectiveWallTextureShader(
            image: imgSideA,
            pBottomLeft: prB1.$1,
            pBottomRight: prB2.$1,
            pTopLeft: prT1.$1,
            lengthMeters: segLenM,
            heightMeters: segHeightM,
          );
        }

        allFaces.add(_Face3D(
          screenPoints: [prB1.$1, prB2.$1, prT2.$1, prT1.$1],
          depth: avgDepth,
          color: isSelA ? const Color(0xFFFDE047) : const Color(0xFFE2E8F0),
          borderColor: isSelA ? const Color(0xFFD97706) : Colors.black26,
          textureShader: shaderA,
          sourceWall: wall,
          wallSideSign: 1,
        ));
      }

      {
        final prB3 = project(b3);
        final prB4 = project(b4);
        final prT4 = project(t4);
        final prT3 = project(t3);
        final avgDepth = (prB3.$2 + prB4.$2 + prT4.$2 + prT3.$2) / 4.0;

        ui.Shader? shaderB;
        if (imgSideB != null) {
          shaderB = _createPerspectiveWallTextureShader(
            image: imgSideB,
            pBottomLeft: prB3.$1,
            pBottomRight: prB4.$1,
            pTopLeft: prT3.$1,
            lengthMeters: segLenM,
            heightMeters: segHeightM,
          );
        }

        allFaces.add(_Face3D(
          screenPoints: [prB3.$1, prB4.$1, prT4.$1, prT3.$1],
          depth: avgDepth,
          color: isSelB ? const Color(0xFFFDE047) : const Color(0xFFCBD5E1),
          borderColor: isSelB ? const Color(0xFFD97706) : Colors.black26,
          textureShader: shaderB,
          sourceWall: wall,
          wallSideSign: -1,
        ));
      }"""

replacement_sel_faces = """      final bool isSelA = (wall == selectedWall && (selectedWallSide == null || selectedWallSide! >= 0));
      final bool isSelB = (wall == selectedWall && (selectedWallSide != null && selectedWallSide! < 0));

      final (startDed, endDed) = calcWallDeductions(wall, walls);
      final double totalWallLenPx = (wall.end - wall.start).distance;
      final double sClear = startDed;
      final double eClear = math.max(sClear, totalWallLenPx - endDed);

      final double segD1 = (p1 - wall.start).distance;
      final double segD2 = (p2 - wall.start).distance;
      final double sHigh = math.max(segD1, sClear);
      final double eHigh = math.min(segD2, eClear);
      final bool hasClearHighlight = (eHigh > sHigh + 0.5);

      {
        final prB1 = project(b1);
        final prB2 = project(b2);
        final prT2 = project(t2);
        final prT1 = project(t1);
        final avgDepth = (prB1.$2 + prB2.$2 + prT2.$2 + prT1.$2) / 4.0;

        ui.Shader? shaderA;
        if (imgSideA != null) {
          shaderA = _createPerspectiveWallTextureShader(
            image: imgSideA,
            pBottomLeft: prB1.$1,
            pBottomRight: prB2.$1,
            pTopLeft: prT1.$1,
            lengthMeters: segLenM,
            heightMeters: segHeightM,
          );
        }

        // Базовая плоскость стены (нейтральная отделка/текстура)
        allFaces.add(_Face3D(
          screenPoints: [prB1.$1, prB2.$1, prT2.$1, prT1.$1],
          depth: avgDepth,
          color: const Color(0xFFE2E8F0),
          borderColor: Colors.black26,
          textureShader: shaderA,
          sourceWall: !isSelA ? wall : null,
          wallSideSign: 1,
        ));

        // Выделение только в границах чистой видимой поверхности (без нахлеста на соседние стены)
        if (isSelA && hasClearHighlight) {
          final pA = wall.start + dir * sHigh;
          final pB = wall.start + dir * eHigh;
          final cA1 = pA + normal;
          final cA2 = pB + normal;
          final bA1 = _Vec3(cA1.dx, cA1.dy, zBottom);
          final bA2 = _Vec3(cA2.dx, cA2.dy, zBottom);
          final tA2 = _Vec3(cA2.dx, cA2.dy, zTop);
          final tA1 = _Vec3(cA1.dx, cA1.dy, zTop);
          final pB1 = project(bA1);
          final pB2 = project(bA2);
          final pT2 = project(tA2);
          final pT1 = project(tA1);
          allFaces.add(_Face3D(
            screenPoints: [pB1.$1, pB2.$1, pT2.$1, pT1.$1],
            depth: (pB1.$2 + pB2.$2 + pT2.$2 + pT1.$2) / 4.0 - 0.05,
            color: const Color(0xFFFDE047),
            borderColor: const Color(0xFFD97706),
            sourceWall: wall,
            wallSideSign: 1,
          ));
        }
      }

      {
        final prB3 = project(b3);
        final prB4 = project(b4);
        final prT4 = project(t4);
        final prT3 = project(t3);
        final avgDepth = (prB3.$2 + prB4.$2 + prT4.$2 + prT3.$2) / 4.0;

        ui.Shader? shaderB;
        if (imgSideB != null) {
          shaderB = _createPerspectiveWallTextureShader(
            image: imgSideB,
            pBottomLeft: prB3.$1,
            pBottomRight: prB4.$1,
            pTopLeft: prT3.$1,
            lengthMeters: segLenM,
            heightMeters: segHeightM,
          );
        }

        allFaces.add(_Face3D(
          screenPoints: [prB3.$1, prB4.$1, prT4.$1, prT3.$1],
          depth: avgDepth,
          color: const Color(0xFFCBD5E1),
          borderColor: Colors.black26,
          textureShader: shaderB,
          sourceWall: !isSelB ? wall : null,
          wallSideSign: -1,
        ));

        if (isSelB && hasClearHighlight) {
          final pA = wall.start + dir * sHigh;
          final pB = wall.start + dir * eHigh;
          final cB1 = pB - normal;
          final cB2 = pA - normal;
          final bB1 = _Vec3(cB1.dx, cB1.dy, zBottom);
          final bB2 = _Vec3(cB2.dx, cB2.dy, zBottom);
          final tB2 = _Vec3(cB2.dx, cB2.dy, zTop);
          final tB1 = _Vec3(cB1.dx, cB1.dy, zTop);
          final pB1 = project(bB1);
          final pB2 = project(bB2);
          final pT2 = project(tB2);
          final pT1 = project(tB1);
          allFaces.add(_Face3D(
            screenPoints: [pB1.$1, pB2.$1, pT2.$1, pT1.$1],
            depth: (pB1.$2 + pB2.$2 + pT2.$2 + pT1.$2) / 4.0 - 0.05,
            color: const Color(0xFFFDE047),
            borderColor: const Color(0xFFD97706),
            sourceWall: wall,
            wallSideSign: -1,
          ));
        }
      }"""

assert target_sel_faces in content, "target_sel_faces not found"
content = content.replace(target_sel_faces, replacement_sel_faces, 1)
print("5. 3D Wall highlight clipping updated.")

# 6. Add 3D corner junction patches in Isometric3DPlanPainter
target_wall_loop_end = """      if (cursor < wallLen - 1.0) {
        addWallSegment3D(
          wall: wall,
          p1: wall.start + dir * cursor,
          p2: wall.end,
          zBottom: 0.0,
          zTop: hPx,
        );
      }
    }"""

replacement_wall_loop_end = """      if (cursor < wallLen - 1.0) {
        addWallSegment3D(
          wall: wall,
          p1: wall.start + dir * cursor,
          p2: wall.end,
          zBottom: 0.0,
          zTop: hPx,
        );
      }
    }

    // 3D Монолитные сопряжения углов стен (устранение щелей, ступенек и сквозной прозрачности)
    void _drawWallJunctionPatches3D() {
      if (walls.length < 2) return;

      final List<Offset> nodes = [];
      for (final w in walls) {
        for (final pt in [w.start, w.end]) {
          if (!nodes.any((n) => (n - pt).distance < 2.5)) {
            nodes.add(pt);
          }
        }
      }

      for (final node in nodes) {
        final List<(Wall, Offset)> connected = [];
        for (final w in walls) {
          if ((w.start - node).distance < 4.0) {
            final len = (w.end - w.start).distance;
            if (len > 1.0) connected.add((w, (w.end - w.start) / len));
          } else if ((w.end - node).distance < 4.0) {
            final len = (w.start - w.end).distance;
            if (len > 1.0) connected.add((w, (w.start - w.end) / len));
          }
        }

        if (connected.length < 2) continue;

        connected.sort((a, b) => math.atan2(a.$2.dy, a.$2.dx).compareTo(math.atan2(b.$2.dy, b.$2.dx)));

        final int k = connected.length;
        for (int i = 0; i < k; i++) {
          final w1 = connected[i].$1;
          final dir1 = connected[i].$2;
          final w2 = connected[(i + 1) % k].$1;
          final dir2 = connected[(i + 1) % k].$2;

          final double det = dir1.dx * dir2.dy - dir1.dy * dir2.dx;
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

          final double relX = node.dx - pivot.dx;
          final double relY = node.dy - pivot.dy;
          final double camRy = relX * sinY + relY * cosY;
          double effH = wallHeightMeters;
          if (wallViewMode == WallViewMode3D.lowWalls) {
            effH = math.min(wallHeightMeters, 0.28);
          } else if (wallViewMode == WallViewMode3D.cutawaySims && camRy > 25.0) {
            effH = math.min(wallHeightMeters, 0.25);
          }
          final double hPx = effH * 100.0;

          final prB1 = project(_Vec3(e1.dx, e1.dy, 0.0));
          final prB2 = project(_Vec3(miterPt.dx, miterPt.dy, 0.0));
          final prT2 = project(_Vec3(miterPt.dx, miterPt.dy, hPx));
          final prT1 = project(_Vec3(e1.dx, e1.dy, hPx));
          allFaces.add(_Face3D(
            screenPoints: [prB1.$1, prB2.$1, prT2.$1, prT1.$1],
            depth: (prB1.$2 + prB2.$2 + prT2.$2 + prT1.$2) / 4.0,
            color: const Color(0xFFE2E8F0),
            borderColor: Colors.black26,
          ));

          final prB3 = project(_Vec3(e2.dx, e2.dy, 0.0));
          final prT3 = project(_Vec3(e2.dx, e2.dy, hPx));
          allFaces.add(_Face3D(
            screenPoints: [prB2.$1, prB3.$1, prT3.$1, prT2.$1],
            depth: (prB2.$2 + prB3.$2 + prT3.$2 + prT2.$2) / 4.0,
            color: const Color(0xFFCBD5E1),
            borderColor: Colors.black26,
          ));

          final prN = project(_Vec3(node.dx, node.dy, hPx));
          allFaces.add(_Face3D(
            screenPoints: [prN.$1, prT1.$1, prT2.$1, prT2.$1],
            depth: (prN.$2 + prT1.$2 + prT2.$2) / 3.0,
            color: const Color(0xFFF8FAFC),
            borderColor: Colors.black26,
          ));
          allFaces.add(_Face3D(
            screenPoints: [prN.$1, prT2.$1, prT3.$1, prT3.$1],
            depth: (prN.$2 + prT2.$2 + prT3.$2) / 3.0,
            color: const Color(0xFFF8FAFC),
            borderColor: Colors.black26,
          ));
        }
      }
    }
    _drawWallJunctionPatches3D();"""

assert target_wall_loop_end in content, "target_wall_loop_end not found"
content = content.replace(target_wall_loop_end, replacement_wall_loop_end, 1)
print("6. 3D Wall corner junction patches added.")

# 7. GridAndWallsPainter: 2D corner patches and remove crossing blue slashes
target_2d_junction = """  void _drawWallJunctionPatches(Canvas canvas) {
    if (walls.length < 2) return;

    final List<Offset> nodes = [];
    for (final w in walls) {
      for (final pt in [w.start, w.end]) {
        if (!nodes.any((n) => (n - pt).distance < 2.0)) {
          nodes.add(pt);
        }
      }
    }

    for (final node in nodes) {
      final List<(Wall, Offset)> connected = [];
      for (final w in walls) {
        if ((w.start - node).distance < 2.0) {
          final len = (w.end - w.start).distance;
          if (len > 1.0) connected.add((w, (w.end - w.start) / len));
        } else if ((w.end - node).distance < 2.0) {
          final len = (w.start - w.end).distance;
          if (len > 1.0) connected.add((w, (w.start - w.end) / len));
        }
      }

      if (connected.length < 2) continue;

      connected.sort((a, b) => math.atan2(a.$2.dy, a.$2.dx).compareTo(math.atan2(b.$2.dy, b.$2.dx)));

      final path = Path();
      final n = connected.length;
      final List<Offset> poly = [];

      for (int i = 0; i < n; i++) {
        final w1 = connected[i].$1;
        final d1 = connected[i].$2;
        final w2 = connected[(i + 1) % n].$1;
        final d2 = connected[(i + 1) % n].$2;

        final t1 = w1.totalEffectiveThicknessCm;
        final t2 = w2.totalEffectiveThicknessCm;
        final n1 = Offset(-d1.dy, d1.dx);
        final n2 = Offset(-d2.dy, d2.dx);

        final f1 = node - n1 * (t1 / 2.0);
        final f2 = node + n2 * (t2 / 2.0);

        final inter = _intersectInfiniteLines(f1, d1, f2, d2);
        if (inter != null && (inter - node).distance <= (t1 + t2) * 1.5) {
          poly.add(inter);
        } else {
          poly.add(f1);
          poly.add(f2);
        }
      }

      if (poly.isNotEmpty) {
        path.moveTo(poly[0].dx, poly[0].dy);
        for (int i = 1; i < poly.length; i++) {
          path.lineTo(poly[i].dx, poly[i].dy);
        }
        path.close();

        final patchPaint = Paint()
          ..color = isDarkTheme ? const Color(0xFF1E293B) : const Color(0xFF1E293B)
          ..style = PaintingStyle.fill;
        canvas.drawPath(path, patchPaint);
      }
    }
  }"""

replacement_2d_junction = """  void _drawWallJunctionPatches(Canvas canvas) {
    if (walls.length < 2) return;

    final List<Offset> nodes = [];
    for (final w in walls) {
      for (final pt in [w.start, w.end]) {
        if (!nodes.any((n) => (n - pt).distance < 2.5)) {
          nodes.add(pt);
        }
      }
    }

    for (final node in nodes) {
      final List<(Wall, Offset)> connected = [];
      for (final w in walls) {
        if ((w.start - node).distance < 3.5) {
          final len = (w.end - w.start).distance;
          if (len > 1.0) connected.add((w, (w.end - w.start) / len));
        } else if ((w.end - node).distance < 3.5) {
          final len = (w.start - w.end).distance;
          if (len > 1.0) connected.add((w, (w.start - w.end) / len));
        }
      }

      if (connected.length < 2) continue;

      connected.sort((a, b) => math.atan2(a.$2.dy, a.$2.dx).compareTo(math.atan2(b.$2.dy, b.$2.dx)));

      final int k = connected.length;
      for (int i = 0; i < k; i++) {
        final w1 = connected[i].$1;
        final dir1 = connected[i].$2;
        final w2 = connected[(i + 1) % k].$1;
        final dir2 = connected[(i + 1) % k].$2;

        final double det = dir1.dx * dir2.dy - dir1.dy * dir2.dx;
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

        final patchPath = Path()
          ..moveTo(node.dx, node.dy)
          ..lineTo(e1.dx, e1.dy)
          ..lineTo(miterPt.dx, miterPt.dy)
          ..lineTo(e2.dx, e2.dy)
          ..close();

        canvas.drawPath(
          patchPath,
          Paint()
            ..color = const Color(0xFF1E293B)
            ..style = PaintingStyle.fill,
        );
      }
    }
  }"""

assert target_2d_junction in content, "target_2d_junction not found"
content = content.replace(target_2d_junction, replacement_2d_junction, 1)
print("7. 2D Wall junction patches updated.")

# 8. Remove the crossing blue ticks in 2D
target_blue_ticks = """    // Архитектурные засечки на внутренних гранях стены
    if (startDeduction > 0 || endDeduction > 0) {
      final normal = Offset(-dir.dy, dir.dx);
      final tick = (normal + dir * 0.7) * (4.5 / canvasScale);
      final dimPaint = Paint()
        ..color = const Color(0xFF0D99FF).withValues(alpha: 0.75)
        ..strokeWidth = 1.2 / canvasScale;

      canvas.drawLine(innerStart - tick, innerStart + tick, dimPaint);
      canvas.drawLine(innerEnd - tick, innerEnd + tick, dimPaint);
    }"""

assert target_blue_ticks in content, "target_blue_ticks not found"
content = content.replace(target_blue_ticks, "// Засечки убраны для монолитности стыков углов", 1)
print("8. Blue crossing slashes removed.")

with open(r'C:\Users\Artem\.gemini\antigravity\scratch\floor_plan_lab\lib\main.dart', 'w', encoding='utf-8') as f:
    f.write(content)

print("ALL CHANGES APPLIED CLEANLY AND PERFECTLY!")
