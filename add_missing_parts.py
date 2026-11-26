# -*- coding: utf-8 -*-
with open('C:/Users/Artem/.gemini/antigravity/scratch/floor_plan_lab/lib/main.dart', 'r', encoding='utf-8') as f:
    text = f.read()

# 1. State fields
old_fields = '''  final Set<InteriorObject> selectedObjects = {};
  final Set<Wall> selectedWalls = {};
  final Set<WallOpening> selectedOpenings = {};'''

new_fields = '''  final Set<InteriorObject> selectedObjects = {};
  final Set<Wall> selectedWalls = {};
  final Set<WallOpening> selectedOpenings = {};
  final Set<CustomDimensionLine> selectedDimensions = {};
  CustomDimensionLine? selectedDimension;'''

assert old_fields in text, 'old_fields not found'
text = text.replace(old_fields, new_fields, 1)
print('1. Added state fields')

# 2. Add _segmentIntersectsRect and _segmentsIntersect
helper_methods = '''  bool _segmentIntersectsRect(Offset p1, Offset p2, Rect rect) {
    if (rect.contains(p1) || rect.contains(p2)) return true;
    final rL = rect.left;
    final rR = rect.right;
    final rT = rect.top;
    final rB = rect.bottom;

    final minX = math.min(p1.dx, p2.dx);
    final maxX = math.max(p1.dx, p2.dx);
    final minY = math.min(p1.dy, p2.dy);
    final maxY = math.max(p1.dy, p2.dy);
    if (maxX < rL || minX > rR || maxY < rT || minY > rB) return false;

    final tl = Offset(rL, rT);
    final tr = Offset(rR, rT);
    final bl = Offset(rL, rB);
    final br = Offset(rR, rB);

    return _segmentsIntersect(p1, p2, tl, tr) ||
        _segmentsIntersect(p1, p2, tr, br) ||
        _segmentsIntersect(p1, p2, br, bl) ||
        _segmentsIntersect(p1, p2, bl, tl);
  }

  bool _segmentsIntersect(Offset a, Offset b, Offset c, Offset d) {
    double cross(Offset p, Offset q) => p.dx * q.dy - p.dy * q.dx;
    final r = b - a;
    final s = d - c;
    final rxs = cross(r, s);
    final q_p = c - a;
    final qpxr = cross(q_p, r);

    if (rxs.abs() < 1e-6) {
      if (qpxr.abs() < 1e-6) {
        final rSq = r.dx * r.dx + r.dy * r.dy;
        if (rSq == 0) return false;
        final t0 = ((c.dx - a.dx) * r.dx + (c.dy - a.dy) * r.dy) / rSq;
        final t1 = t0 + ((s.dx * r.dx + s.dy * r.dy) / rSq);
        return math.min(t0, t1) <= 1.0 && math.max(t0, t1) >= 0.0;
      }
      return false;
    }

    final t = cross(q_p, s) / rxs;
    final u = qpxr / rxs;
    return t >= 0.0 && t <= 1.0 && u >= 0.0 && u <= 1.0;
  }
'''

target_snap_opening = '''  void _snapOpeningToNearestWall(WallOpening opening, Offset rawWorldPos) {'''
assert target_snap_opening in text, 'target_snap_opening not found'
text = text.replace(target_snap_opening, helper_methods + '\n' + target_snap_opening, 1)
print('2. Added helper methods')

# 3. Update Delete key handling
old_del_handling = '''    if (key == LogicalKeyboardKey.delete || key == LogicalKeyboardKey.backspace) {
      if (selectedObjects.isNotEmpty || selectedWalls.isNotEmpty || selectedOpenings.isNotEmpty) {
        _recordSnapshotForUndo();
        setState(() {
          objects.removeWhere((o) => selectedObjects.contains(o));
          walls.removeWhere((w) => selectedWalls.contains(w));
          openings.removeWhere((o) => selectedOpenings.contains(o));
          selectedObjects.clear();
          selectedWalls.clear();
          selectedOpenings.clear();
          selectedObject = null;
          selectedWall = null;
          selectedOpening = null;
          _rebuildAutoZonesFromWalls();
          _autoSaveCurrentProject();
        });
        return true;
      }
      if (selectedObject != null) {
        _recordSnapshotForUndo();
        setState(() {
          objects.remove(selectedObject);
          selectedObject = null;
          _autoSaveCurrentProject();
        });
        return true;
      } else if (selectedOpening != null) {
        _recordSnapshotForUndo();
        setState(() {
          openings.remove(selectedOpening);
          selectedOpening = null;
          _autoSaveCurrentProject();
        });
        return true;
      } else if (selectedWall != null) {
        _recordSnapshotForUndo();
        setState(() {
          walls.remove(selectedWall);
          selectedWall = null;
          _rebuildAutoZonesFromWalls();
        });
        return true;
      } else if (selectedElectricalItem != null) {'''

new_del_handling = '''    if (key == LogicalKeyboardKey.delete || key == LogicalKeyboardKey.backspace) {
      if (selectedObjects.isNotEmpty ||
          selectedWalls.isNotEmpty ||
          selectedOpenings.isNotEmpty ||
          selectedDimensions.isNotEmpty) {
        _recordSnapshotForUndo();
        setState(() {
          objects.removeWhere((o) => selectedObjects.contains(o));
          walls.removeWhere((w) => selectedWalls.contains(w));
          openings.removeWhere((o) => selectedOpenings.contains(o));
          customDimensions.removeWhere((d) => selectedDimensions.contains(d));
          selectedObjects.clear();
          selectedWalls.clear();
          selectedOpenings.clear();
          selectedDimensions.clear();
          selectedObject = null;
          selectedWall = null;
          selectedOpening = null;
          selectedDimension = null;
          _rebuildAutoZonesFromWalls();
          _autoSaveCurrentProject();
        });
        return true;
      }
      if (selectedDimension != null) {
        _recordSnapshotForUndo();
        setState(() {
          customDimensions.remove(selectedDimension);
          selectedDimensions.remove(selectedDimension);
          selectedDimension = null;
          _autoSaveCurrentProject();
        });
        return true;
      } else if (selectedObject != null) {
        _recordSnapshotForUndo();
        setState(() {
          objects.remove(selectedObject);
          selectedObject = null;
          _autoSaveCurrentProject();
        });
        return true;
      } else if (selectedOpening != null) {
        _recordSnapshotForUndo();
        setState(() {
          openings.remove(selectedOpening);
          selectedOpening = null;
          _autoSaveCurrentProject();
        });
        return true;
      } else if (selectedWall != null) {
        _recordSnapshotForUndo();
        setState(() {
          walls.remove(selectedWall);
          selectedWall = null;
          _rebuildAutoZonesFromWalls();
        });
        return true;
      } else if (selectedElectricalItem != null) {'''

assert old_del_handling in text, 'old_del_handling not found'
text = text.replace(old_del_handling, new_del_handling, 1)
print('3. Updated Delete key handling')

# 4. Update _onTapCanvas: select custom dimension on tap
old_tap_dim = '''    for (int i = customDimensions.length - 1; i >= 0; i--) {
      final dim = customDimensions[i];
      final proj = _projectPointOnSegment(worldPos, dim.start, dim.end);
      if ((worldPos - proj).distance < 22.0 / canvasScale) {
        _showEditDimensionDialog(i);
        return;
      }
    }'''

new_tap_dim = '''    for (int i = customDimensions.length - 1; i >= 0; i--) {
      final dim = customDimensions[i];
      final proj = _projectPointOnSegment(worldPos, dim.start, dim.end);
      if ((worldPos - proj).distance < 22.0 / canvasScale) {
        setState(() {
          selectedDimension = dim;
          selectedDimensions.clear();
          selectedDimensions.add(dim);
          selectedObject = null;
          selectedWall = null;
          selectedOpening = null;
          selectedElectricalItem = null;
        });
        return;
      }
    }'''

assert old_tap_dim in text, 'old_tap_dim not found'
text = text.replace(old_tap_dim, new_tap_dim, 1)
print('4. Updated _onTapCanvas for dimensions')

# 5. Clear dimension selection at end of _onTapCanvas
old_end_tap = '''    for (int i = zones.length - 1; i >= 0; i--) {
      if (zones[i].containsPoint(worldPos) || (zones[i].visualCenter - worldPos).distance < 45 / canvasScale) {
        _showEditRoomZoneDialog(i);
        return;
      }
    }
  }'''

new_end_tap = '''    for (int i = zones.length - 1; i >= 0; i--) {
      if (zones[i].containsPoint(worldPos) || (zones[i].visualCenter - worldPos).distance < 45 / canvasScale) {
        _showEditRoomZoneDialog(i);
        return;
      }
    }

    setState(() {
      selectedObject = null;
      selectedWall = null;
      selectedOpening = null;
      selectedElectricalItem = null;
      selectedDimension = null;
      selectedDimensions.clear();
      selectedObjects.clear();
      selectedWalls.clear();
      selectedOpenings.clear();
      editingBoundaryZone = null;
    });
  }'''

assert old_end_tap in text, 'old_end_tap not found'
text = text.replace(old_end_tap, new_end_tap, 1)
print('5. Updated empty canvas tap clearing at end of _onTapCanvas')

# 6. Update property inspector to show selected dimension info and delete button
old_inspector_check = '''  Widget _buildPropertyInspector() {
    if (selectedObject == null && selectedWall == null && selectedOpening == null && editingBoundaryZone == null) {
      return const SizedBox.shrink();
    }'''

new_inspector_check = '''  Widget _buildPropertyInspector() {
    if (selectedObject == null && selectedWall == null && selectedOpening == null && editingBoundaryZone == null && selectedDimension == null) {
      return const SizedBox.shrink();
    }

    if (selectedDimension != null) {
      return Container(
        width: 280,
        margin: const EdgeInsets.only(top: 10, right: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A).withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white24),
          boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.straighten_rounded, color: Color(0xFF38BDF8), size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Размерная линия',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white70, size: 18),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => setState(() {
                    selectedDimension = null;
                    selectedDimensions.clear();
                  }),
                ),
              ],
            ),
            const Divider(color: Colors.white24, height: 16),
            Text(
              'Длина: ${formatLength(selectedDimension!.lengthInMeters)}',
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.redAccent.withValues(alpha: 0.25),
                  foregroundColor: Colors.redAccent,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                ),
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Удалить размер (Del)'),
                onPressed: () {
                  _recordSnapshotForUndo();
                  setState(() {
                    customDimensions.remove(selectedDimension);
                    selectedDimensions.remove(selectedDimension);
                    selectedDimension = null;
                    _autoSaveCurrentProject();
                  });
                },
              ),
            ),
          ],
        ),
      );
    }'''

assert old_inspector_check in text, 'old_inspector_check not found'
text = text.replace(old_inspector_check, new_inspector_check, 1)
print('6. Updated property inspector for dimension line')

with open('C:/Users/Artem/.gemini/antigravity/scratch/floor_plan_lab/lib/main.dart', 'w', encoding='utf-8') as f:
    f.write(text)

print('All missing parts applied successfully!')
