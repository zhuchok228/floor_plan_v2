# -*- coding: utf-8 -*-
with open('C:/Users/Artem/.gemini/antigravity/scratch/floor_plan_lab/lib/main.dart', 'r', encoding='utf-8') as f:
    text = f.read()

# 1. Add top-level _intersectInfiniteLines right after _projectPointOnSegment
old_proj_func = '''Offset _projectPointOnSegment(Offset p, Offset v, Offset w) {
  final l2 = (w - v).distanceSquared;
  if (l2 == 0) return v;
  double t = ((p.dx - v.dx) * (w.dx - v.dx) + (p.dy - v.dy) * (w.dy - v.dy)) / l2;
  t = t.clamp(0.0, 1.0);
  return Offset(v.dx + t * (w.dx - v.dx), v.dy + t * (w.dy - v.dy));
}'''

new_proj_func = '''Offset _projectPointOnSegment(Offset p, Offset v, Offset w) {
  final l2 = (w - v).distanceSquared;
  if (l2 == 0) return v;
  double t = ((p.dx - v.dx) * (w.dx - v.dx) + (p.dy - v.dy) * (w.dy - v.dy)) / l2;
  t = t.clamp(0.0, 1.0);
  return Offset(v.dx + t * (w.dx - v.dx), v.dy + t * (w.dy - v.dy));
}

Offset? _intersectInfiniteLines(Offset p1, Offset d1, Offset p2, Offset d2) {
  final denom = d1.dx * d2.dy - d1.dy * d2.dx;
  if (denom.abs() < 1e-4) return null;
  final dx = p2.dx - p1.dx;
  final dy = p2.dy - p1.dy;
  final t = (dx * d2.dy - dy * d2.dx) / denom;
  return Offset(p1.dx + d1.dx * t, p1.dy + d1.dy * t);
}'''

assert old_proj_func in text, 'old_proj_func not found'
text = text.replace(old_proj_func, new_proj_func, 1)
print('1. Added top-level _intersectInfiniteLines')

# 2. Fix the broken label in _drawOpening
target_broken = '''      // 7. Подпись параметров окна по ГОСТ
      final sashTag = isThreeSashes ? '3-ств.' : (isTwoSashes ? '2-ств.' : '1-ств.');
      final tp = TextPainter(
        text: TextSpan(
          text: '$sashTag ${formatLength(op.widthMeters)}×${formatLength(op.heightMeters)}
h_под=${formatLength(op.sillHeightMeters)}',
          style: TextStyle(
            color: const Color(0xFF0369A1),
            fontSize: 8.5 / canvasScale.clamp(0.6, 1.8),
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();'''

repl_label = '''      // 7. Подпись параметров окна по ГОСТ
      final sashTag = isThreeSashes ? '3-ств.' : (isTwoSashes ? '2-ств.' : '1-ств.');
      final String wStr = (unitFormat == UnitFormat.millimeters)
          ? '${(op.widthMeters * 1000.0).round()} мм'
          : '${op.widthMeters.toStringAsFixed(2)} м';
      final String hStr = (unitFormat == UnitFormat.millimeters)
          ? '${(op.heightMeters * 1000.0).round()} мм'
          : '${op.heightMeters.toStringAsFixed(2)} м';
      final String sillStr = (unitFormat == UnitFormat.millimeters)
          ? '${(op.sillHeightMeters * 1000.0).round()} мм'
          : '${op.sillHeightMeters.toStringAsFixed(2)} м';
      final tp = TextPainter(
        text: TextSpan(
          text: '$sashTag $wStr × $hStr\\nh_под = $sillStr',
          style: TextStyle(
            color: const Color(0xFF0369A1),
            fontSize: 8.5 / canvasScale.clamp(0.6, 1.8),
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();'''

assert target_broken in text, 'target_broken not found'
text = text.replace(target_broken, repl_label, 1)
print('2. Fixed label in _drawOpening')

with open('C:/Users/Artem/.gemini/antigravity/scratch/floor_plan_lab/lib/main.dart', 'w', encoding='utf-8') as f:
    f.write(text)

print('fix_syntax.py completed successfully!')
