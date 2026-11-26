# -*- coding: utf-8 -*-
with open('C:/Users/Artem/.gemini/antigravity/scratch/floor_plan_lab/lib/main.dart', 'r', encoding='utf-8') as f:
    text = f.read()

# 1. onScaleStart clear selections
old_scale_clear = '''                        if (!HardwareKeyboard.instance.isShiftPressed) {
                          selectedObjects.clear();
                          selectedWalls.clear();
                          selectedObject = null;
                          selectedWall = null;
                        }'''

new_scale_clear = '''                        if (!HardwareKeyboard.instance.isShiftPressed) {
                          selectedObjects.clear();
                          selectedWalls.clear();
                          selectedOpenings.clear();
                          selectedDimensions.clear();
                          selectedObject = null;
                          selectedWall = null;
                          selectedOpening = null;
                          selectedDimension = null;
                        }'''

assert old_scale_clear in text, 'old_scale_clear not found'
text = text.replace(old_scale_clear, new_scale_clear, 1)
print('1. Updated onScaleStart clear selections')

# 2. onScaleEnd marquee hit test
old_marquee_hit = '''                        for (final obj in objects) {
                          final objRect = Rect.fromCenter(
                            center: obj.position,
                            width: obj.widthMeters * 100,
                            height: obj.depthMeters * 100,
                          );
                          if (selectionMarquee!.overlaps(objRect)) {
                            selectedObjects.add(obj);
                          }
                        }
                        // Слева направо: выделяется всё (стены, мебель И двери/окна).
                        // Справа налево: выделяются ТОЛЬКО объекты интерьера (стены и двери игнорируются).
                        if (isMarqueeLeftToRight) {
                          for (final w in walls) {
                            if (selectionMarquee!.contains(w.start) || selectionMarquee!.contains(w.end)) {
                              selectedWalls.add(w);
                            }
                          }
                          for (final op in openings) {
                            final opRect = Rect.fromCenter(
                              center: op.position,
                              width: op.widthMeters * 100.0,
                              height: op.depthCm + 14.0,
                            );
                            if (selectionMarquee!.overlaps(opRect)) {
                              selectedOpenings.add(op);
                            }
                          }
                        }
                        if (selectedObjects.length == 1 && selectedWalls.isEmpty) {
                          selectedObject = selectedObjects.first;
                        }'''

new_marquee_hit = '''                        for (final obj in objects) {
                          final objRect = Rect.fromCenter(
                            center: obj.position,
                            width: obj.widthMeters * 100,
                            height: obj.depthMeters * 100,
                          );
                          if (selectionMarquee!.overlaps(objRect)) {
                            selectedObjects.add(obj);
                          }
                        }
                        // Размерные линии попадают под рамку выделения
                        for (final dim in customDimensions) {
                          if (_segmentIntersectsRect(dim.start, dim.end, selectionMarquee!)) {
                            selectedDimensions.add(dim);
                          }
                        }
                        // Слева направо: выделяется всё (стены, мебель, двери/окна, размеры).
                        // Справа налево: выделяются мебель и размеры.
                        if (isMarqueeLeftToRight) {
                          for (final w in walls) {
                            if (selectionMarquee!.contains(w.start) ||
                                selectionMarquee!.contains(w.end) ||
                                _segmentIntersectsRect(w.start, w.end, selectionMarquee!)) {
                              selectedWalls.add(w);
                            }
                          }
                          for (final op in openings) {
                            final opRect = Rect.fromCenter(
                              center: op.position,
                              width: op.widthMeters * 100.0,
                              height: op.depthCm + 14.0,
                            );
                            if (selectionMarquee!.overlaps(opRect)) {
                              selectedOpenings.add(op);
                            }
                          }
                        }
                        if (selectedObjects.length == 1 && selectedWalls.isEmpty && selectedDimensions.isEmpty) {
                          selectedObject = selectedObjects.first;
                        } else if (selectedDimensions.length == 1 && selectedObjects.isEmpty && selectedWalls.isEmpty) {
                          selectedDimension = selectedDimensions.first;
                        }'''

assert old_marquee_hit in text, 'old_marquee_hit not found'
text = text.replace(old_marquee_hit, new_marquee_hit, 1)
print('2. Updated marquee hit test')

# 3. GridAndWallsPainter call in CustomPaint
old_painter_call = '''                              selectedObjects: selectedObjects,
                              selectedWalls: selectedWalls,
                              selectedOpenings: selectedOpenings,
                              selectionMarquee: selectionMarquee,'''

new_painter_call = '''                              selectedObjects: selectedObjects,
                              selectedWalls: selectedWalls,
                              selectedOpenings: selectedOpenings,
                              selectedDimensions: selectedDimensions,
                              selectedDimension: selectedDimension,
                              selectionMarquee: selectionMarquee,'''

assert old_painter_call in text, 'old_painter_call not found'
text = text.replace(old_painter_call, new_painter_call, 1)
print('3. Passed selectedDimensions to GridAndWallsPainter')

# 4. Floating Action Bar
old_floating_bar = '''              if (selectedObjects.length + selectedWalls.length > 1)
                Align(
                  alignment: Alignment.topCenter,
                  child: SafeArea(
                    child: Container(
                      margin: const EdgeInsets.only(top: 75),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D99FF),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 12, offset: Offset(0, 4))],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.check_box_outlined, color: Colors.white, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            'Выделено: ${selectedObjects.length + selectedWalls.length} объектов',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          const SizedBox(width: 14),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: Colors.redAccent,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            ),
                            onPressed: () {
                              _recordSnapshotForUndo();
                              setState(() {
                                objects.removeWhere((o) => selectedObjects.contains(o));
                                walls.removeWhere((w) => selectedWalls.contains(w));
                                selectedObjects.clear();
                                selectedWalls.clear();
                                selectedObject = null;
                                selectedWall = null;
                                _rebuildAutoZonesFromWalls();
                                _autoSaveCurrentProject();
                              });
                            },
                            icon: const Icon(Icons.delete_outline, size: 16),
                            label: const Text('Удалить все (Del)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            icon: const Icon(Icons.close, color: Colors.white, size: 18),
                            onPressed: () => setState(() {
                              selectedObjects.clear();
                              selectedWalls.clear();
                            }),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),'''

new_floating_bar = '''              () {
                final totalMultiSelected = selectedObjects.length +
                    selectedWalls.length +
                    selectedOpenings.length +
                    selectedDimensions.length;
                if (totalMultiSelected > 1 || (totalMultiSelected >= 1 && selectedDimensions.isNotEmpty && selectedObject == null && selectedWall == null)) {
                  return Align(
                    alignment: Alignment.topCenter,
                    child: SafeArea(
                      child: Container(
                        margin: const EdgeInsets.only(top: 75),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D99FF),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 12, offset: Offset(0, 4))],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.check_box_outlined, color: Colors.white, size: 18),
                            const SizedBox(width: 8),
                            Text(
                              'Выделено: $totalMultiSelected ${totalMultiSelected == 1 ? "элемент" : "элементов"}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            const SizedBox(width: 14),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: Colors.redAccent,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              ),
                              onPressed: () {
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
                              },
                              icon: const Icon(Icons.delete_outline, size: 16),
                              label: const Text('Удалить (Del)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              icon: const Icon(Icons.close, color: Colors.white, size: 18),
                              onPressed: () => setState(() {
                                selectedObjects.clear();
                                selectedWalls.clear();
                                selectedOpenings.clear();
                                selectedDimensions.clear();
                                selectedDimension = null;
                              }),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              }(),'''

assert old_floating_bar in text, 'old_floating_bar not found'
text = text.replace(old_floating_bar, new_floating_bar, 1)
print('4. Updated Floating Action Bar')

# 5. GridAndWallsPainter fields
old_painter_fields = '''  final Set<InteriorObject> selectedObjects;
  final Set<Wall> selectedWalls;
  final Set<WallOpening> selectedOpenings;
  final Rect? selectionMarquee;'''

new_painter_fields = '''  final Set<InteriorObject> selectedObjects;
  final Set<Wall> selectedWalls;
  final Set<WallOpening> selectedOpenings;
  final Set<CustomDimensionLine> selectedDimensions;
  final CustomDimensionLine? selectedDimension;
  final Rect? selectionMarquee;'''

assert old_painter_fields in text, 'old_painter_fields not found'
text = text.replace(old_painter_fields, new_painter_fields, 1)
print('5. Added fields to GridAndWallsPainter')

# 6. GridAndWallsPainter constructor
old_painter_ctor = '''    this.selectedObjects = const {},
    this.selectedWalls = const {},
    this.selectedOpenings = const {},
    this.selectionMarquee,'''

new_painter_ctor = '''    this.selectedObjects = const {},
    this.selectedWalls = const {},
    this.selectedOpenings = const {},
    this.selectedDimensions = const {},
    this.selectedDimension,
    this.selectionMarquee,'''

assert old_painter_ctor in text, 'old_painter_ctor not found'
text = text.replace(old_painter_ctor, new_painter_ctor, 1)
print('6. Added constructor parameters to GridAndWallsPainter')

# 7. Paint loop for custom dimensions
old_paint_dims = '''    for (final dim in customDimensions) {
      _drawCustomDimension(canvas, dim.start, dim.end);
    }'''

new_paint_dims = '''    for (final dim in customDimensions) {
      final isSel = selectedDimensions.contains(dim) || (dim == selectedDimension);
      _drawCustomDimension(canvas, dim.start, dim.end, isSelected: isSel);
    }'''

assert old_paint_dims in text, 'old_paint_dims not found'
text = text.replace(old_paint_dims, new_paint_dims, 1)
print('7. Updated paint loop for dimensions')

# 8. _drawCustomDimension with isSelected
old_draw_dim = '''  void _drawCustomDimension(Canvas canvas, Offset p1, Offset p2, {bool isPreview = false}) {
    final vec = p2 - p1;
    final len = vec.distance;
    if (len < 2.0) return;

    final dir = vec / len;
    final normal = Offset(-dir.dy, dir.dx);
    final tick = normal * (6.0 / canvasScale);

    final color = isPreview ? const Color(0xFF0D99FF) : const Color(0xFFD97706);
    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 1.8 / canvasScale;

    canvas.drawLine(p1, p2, linePaint);
    canvas.drawLine(p1 - tick, p1 + tick, linePaint);
    canvas.drawLine(p2 - tick, p2 + tick, linePaint);

    _drawDimText(canvas, p1, p2, len / 100.0, badgeColor: const Color(0xFFFEF3C7));
  }'''

new_draw_dim = '''  void _drawCustomDimension(
    Canvas canvas,
    Offset p1,
    Offset p2, {
    bool isPreview = false,
    bool isSelected = false,
  }) {
    final vec = p2 - p1;
    final len = vec.distance;
    if (len < 2.0) return;

    final dir = vec / len;
    final normal = Offset(-dir.dy, dir.dx);
    final tick = normal * ((isSelected ? 8.0 : 6.0) / canvasScale);

    final color = isPreview
        ? const Color(0xFF0D99FF)
        : (isSelected ? const Color(0xFFEF4444) : const Color(0xFFD97706));
    final linePaint = Paint()
      ..color = color
      ..strokeWidth = (isSelected ? 3.0 : 1.8) / canvasScale;

    if (isSelected) {
      final haloPaint = Paint()
        ..color = const Color(0xFFEF4444).withValues(alpha: 0.28)
        ..strokeWidth = 10.0 / canvasScale
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(p1, p2, haloPaint);
      canvas.drawCircle(p1, 5.0 / canvasScale, Paint()..color = const Color(0xFFEF4444));
      canvas.drawCircle(p2, 5.0 / canvasScale, Paint()..color = const Color(0xFFEF4444));
    }

    canvas.drawLine(p1, p2, linePaint);
    canvas.drawLine(p1 - tick, p1 + tick, linePaint);
    canvas.drawLine(p2 - tick, p2 + tick, linePaint);

    _drawDimText(
      canvas,
      p1,
      p2,
      len / 100.0,
      badgeColor: isSelected ? const Color(0xFFFEE2E2) : const Color(0xFFFEF3C7),
    );
  }'''

assert old_draw_dim in text, 'old_draw_dim not found'
text = text.replace(old_draw_dim, new_draw_dim, 1)
print('8. Updated _drawCustomDimension with selection')

with open('C:/Users/Artem/.gemini/antigravity/scratch/floor_plan_lab/lib/main.dart', 'w', encoding='utf-8') as f:
    f.write(text)

print('All 8 edits applied successfully!')
