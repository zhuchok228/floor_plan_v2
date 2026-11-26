# -*- coding: utf-8 -*-
with open('C:/Users/Artem/.gemini/antigravity/scratch/floor_plan_lab/lib/main.dart', 'r', encoding='utf-8') as f:
    text = f.read()

# 1. Update 3D window rendering in Isometric3DPlanPainter
old_3d_window = '''          } else {
            addPrismBox(
              opStartPt,
              opEndPt,
              4.0,
              sillPx,
              openingTopPx,
              const Color(0xFF38BDF8).withValues(alpha: 0.45),
              stroke: const Color(0xFF0284C7),
            );
          }'''

new_3d_window = '''          } else {
            // 3D OKHO: стекло ближе к наружной части стены, импост (1- или 2-створчатое) и подоконник
            final double wallThick = wall.totalEffectiveThicknessCm;
            final double halfThick = wallThick / 2.0;
            final Offset wallNormal = Offset(-dir.dy, dir.dx);

            // Определяем комнатную сторону (интерьер) по зонам
            final midProbe = (opStartPt + opEndPt) / 2.0 + wallNormal * (halfThick + 20.0);
            bool sideAIsInterior = false;
            for (final z in zones) {
              if (z.containsPoint(midProbe)) {
                sideAIsInterior = true;
                break;
              }
            }
            final Offset intNorm = sideAIsInterior ? wallNormal : -wallNormal;
            final Offset extNorm = -intNorm;

            // 1. Оконная рама и стекло сдвинуты ближе к наружной части стены
            final double frameOffset = (halfThick - 6.0).clamp(2.0, halfThick);
            final Offset frameShift = extNorm * frameOffset;
            final p1Frame = opStartPt + frameShift;
            final p2Frame = opEndPt + frameShift;

            // Рама ПВХ
            addPrismBox(
              p1Frame,
              p2Frame,
              6.5,
              sillPx,
              openingTopPx,
              const Color(0xFFF8FAFC),
              stroke: const Color(0xFFCBD5E1),
            );

            // 1- или 2-створчатое окно: центральный импост для окон шире 0.95м
            final bool isTwoSashes = op.widthMeters >= 0.95 || op.subtypeName.toLowerCase().contains('двух');
            if (isTwoSashes) {
              final midFrame = (p1Frame + p2Frame) / 2.0;
              final p1Impost = midFrame - dir * 2.8;
              final p2Impost = midFrame + dir * 2.8;
              addPrismBox(
                p1Impost,
                p2Impost,
                6.8,
                sillPx,
                openingTopPx,
                const Color(0xFFF1F5F9),
                stroke: const Color(0xFF94A3B8),
              );
            }

            // Стеклопакет (прозрачное стекло с окантовкой)
            addPrismBox(
              p1Frame,
              p2Frame,
              2.5,
              sillPx + 3.0,
              openingTopPx - 3.0,
              const Color(0xFF38BDF8).withValues(alpha: 0.42),
              stroke: const Color(0xFF0284C7),
            );

            // 2. Внутренний подоконник со стороны комнаты (с ушками и вылетом)
            final double sillDepth = halfThick + frameOffset + 4.0;
            final Offset sillShift = intNorm * ((halfThick + 4.0 - frameOffset) / 2.0);
            final p1Sill = opStartPt + sillShift - dir * 4.5;
            final p2Sill = opEndPt + sillShift + dir * 4.5;
            addPrismBox(
              p1Sill,
              p2Sill,
              sillDepth,
              sillPx,
              sillPx + 3.2,
              const Color(0xFFF8FAFC),
              stroke: const Color(0xFFE2E8F0),
            );

            // 3. Наружный металлический отлив (с уличной стороны)
            final double extSillDepth = (halfThick - frameOffset + 3.0).clamp(5.0, 30.0);
            final Offset extSillShift = extNorm * (halfThick + 1.0 - extSillDepth / 2.0);
            final p1ExtSill = opStartPt + extSillShift;
            final p2ExtSill = opEndPt + extSillShift;
            addPrismBox(
              p1ExtSill,
              p2ExtSill,
              extSillDepth,
              sillPx - 1.2,
              sillPx,
              const Color(0xFFE2E8F0),
              stroke: const Color(0xFFCBD5E1),
            );
          }'''

assert old_3d_window in text, 'old_3d_window not found'
text = text.replace(old_3d_window, new_3d_window, 1)
print('1. Updated 3D window rendering')

# 2. Update wall rendering in _drawWall: StrokeCap.butt and conditional vertex dots
old_wall_cap = '''    final p = Paint()
      ..strokeWidth = wall.thicknessCm
      ..strokeCap = StrokeCap.round;'''

new_wall_cap = '''    final p = Paint()
      ..strokeWidth = wall.thicknessCm
      ..strokeCap = StrokeCap.butt;'''

assert old_wall_cap in text, 'old_wall_cap not found'
text = text.replace(old_wall_cap, new_wall_cap, 1)
print('2. Changed wall strokeCap to butt')

old_wall_dots = '''    canvas.drawLine(wall.start, wall.end, p);
    canvas.drawCircle(wall.start, 4.5 / canvasScale, Paint()..color = Colors.white);
    canvas.drawCircle(wall.end, 4.5 / canvasScale, Paint()..color = Colors.white);'''

new_wall_dots = '''    canvas.drawLine(wall.start, wall.end, p);
    if (isSel || selectedWalls.contains(wall)) {
      canvas.drawCircle(wall.start, 4.0 / canvasScale, Paint()..color = const Color(0xFF0D99FF));
      canvas.drawCircle(wall.end, 4.0 / canvasScale, Paint()..color = const Color(0xFF0D99FF));
    }'''

assert old_wall_dots in text, 'old_wall_dots not found'
text = text.replace(old_wall_dots, new_wall_dots, 1)
print('3. Updated wall vertex dots')

# 3. Add _drawWallJunctionPatches method and call it in GridAndWallsPainter.paint
corner_patch_method = '''  void _drawWallJunctionPatches(Canvas canvas) {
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
  }
'''

# Place _drawWallJunctionPatches right before _drawWall
target_before_drawwall = '''  void _drawWall(Canvas canvas, Wall wall, {bool isPreview = false}) {'''
assert target_before_drawwall in text, 'target_before_drawwall not found'
text = text.replace(target_before_drawwall, corner_patch_method + '\n' + target_before_drawwall, 1)
print('4. Added _drawWallJunctionPatches method')

# Call _drawWallJunctionPatches in paint()
old_paint_walls = '''    for (final wall in walls) {
      _drawWall(canvas, wall);
    }'''

new_paint_walls = '''    for (final wall in walls) {
      _drawWall(canvas, wall);
    }
    _drawWallJunctionPatches(canvas);'''

assert old_paint_walls in text, 'old_paint_walls not found'
text = text.replace(old_paint_walls, new_paint_walls, 1)
print('5. Called _drawWallJunctionPatches in paint()')

# 4. Redesign _drawOpening to ГОСТ window standard
old_draw_opening = '''  void _drawOpening(Canvas canvas, WallOpening op) {
    canvas.save();
    canvas.translate(op.position.dx, op.position.dy);
    canvas.rotate(op.rotation);
    final rect = Rect.fromCenter(center: Offset.zero, width: op.widthMeters * 100, height: op.depthCm + 3);
    final p = Paint();
    final opImg = _resolveTextureImage(op.textureId, loadedImages);
    if (opImg != null) {
      p.shader = ui.ImageShader(
        opImg,
        ui.TileMode.repeated,
        ui.TileMode.repeated,
        (Matrix4.identity()..scaleByDouble(0.5, 0.5, 1.0, 1.0)).storage,
      );
    } else {
      p.color = Colors.white;
    }
    canvas.drawRect(rect, p);
    canvas.drawRect(
      rect,
      Paint()
        ..color = op.type == OpeningType.door ? Colors.brown : Colors.blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = (op == selectedOpening ? 3.5 : 2.0) / canvasScale,
    );

    if (op.type == OpeningType.window) {
      final tp = TextPainter(
        text: TextSpan(
          text: 'H=${op.heightMeters.toStringAsFixed(2)}м (от пола ${op.sillHeightMeters.toStringAsFixed(2)}м)',
          style: TextStyle(
            color: const Color(0xFF0369A1),
            fontSize: 8.5 / canvasScale.clamp(0.6, 1.8),
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(-tp.width / 2, -op.depthCm - 12 / canvasScale));
    } else if (op.type == OpeningType.door) {'''

new_draw_opening = '''  void _drawOpening(Canvas canvas, WallOpening op) {
    Wall? hostWall;
    for (final w in walls) {
      if ((_projectPointOnSegment(op.position, w.start, w.end) - op.position).distance <= w.totalEffectiveThicknessCm) {
        hostWall = w;
        break;
      }
    }
    final double wallThick = hostWall != null ? hostWall.totalEffectiveThicknessCm : op.depthCm;

    canvas.save();
    canvas.translate(op.position.dx, op.position.dy);
    canvas.rotate(op.rotation);

    if (op.type == OpeningType.window) {
      final double w = op.widthMeters * 100.0;
      final double halfW = w / 2.0;
      final double halfT = wallThick / 2.0;

      final dir = Offset(math.cos(op.rotation), math.sin(op.rotation));
      final norm = Offset(-dir.dy, dir.dx);
      final probeInt = op.position + norm * (halfT + 20.0);
      bool plusYIsInterior = false;
      for (final z in zones) {
        if (z.containsPoint(probeInt)) {
          plusYIsInterior = true;
          break;
        }
      }
      final double intSign = plusYIsInterior ? 1.0 : -1.0;

      final bool isTwoSashes = op.widthMeters >= 0.95 || op.subtypeName.toLowerCase().contains('двух');
      final bool isThreeSashes = op.widthMeters >= 1.9 || op.subtypeName.toLowerCase().contains('трех');

      // 1. Проем в теле стены (строго по толщине стены, не торчит за пределы)
      final openingBg = Rect.fromLTWH(-halfW, -halfT, w, wallThick);
      canvas.drawRect(
        openingBg,
        Paint()..color = isDarkTheme ? const Color(0xFF0F172A) : Colors.white,
      );

      final jambPaint = Paint()
        ..color = isDarkTheme ? const Color(0xFFCBD5E1) : const Color(0xFF1E293B)
        ..strokeWidth = 2.0 / canvasScale;
      // Линии откосов стены по краям проема
      canvas.drawLine(Offset(-halfW, -halfT), Offset(-halfW, halfT), jambPaint);
      canvas.drawLine(Offset(halfW, -halfT), Offset(halfW, halfT), jambPaint);

      // 2. Внутренний подоконник (комнатная сторона) с ушками по ГОСТ
      final double sillY = intSign * (halfT + 2.5);
      final sillPaint = Paint()
        ..color = isDarkTheme ? const Color(0xFF94A3B8) : const Color(0xFF64748B)
        ..strokeWidth = 1.6 / canvasScale;
      canvas.drawLine(Offset(-halfW - 4.0, sillY), Offset(halfW + 4.0, sillY), sillPaint);
      canvas.drawLine(Offset(-halfW - 4.0, sillY), Offset(-halfW - 4.0, intSign * halfT), sillPaint);
      canvas.drawLine(Offset(halfW + 4.0, sillY), Offset(halfW + 4.0, intSign * halfT), sillPaint);

      // 3. Наружный отлив (уличная сторона)
      final double extSillY = -intSign * (halfT + 1.8);
      canvas.drawLine(
        Offset(-halfW, extSillY),
        Offset(halfW, extSillY),
        Paint()
          ..color = const Color(0xFF94A3B8)
          ..strokeWidth = 1.0 / canvasScale,
      );

      // 4. Оконная рама ПВХ (сдвинута к наружной части стены)
      final double frameCenterY = -intSign * (halfT * 0.35);
      final double frameDepth = math.min(7.5, wallThick * 0.42);
      final frameRect = Rect.fromCenter(center: Offset(0, frameCenterY), width: w - 2.0, height: frameDepth);
      canvas.drawRRect(
        RRect.fromRectAndRadius(frameRect, const Radius.circular(1.5)),
        Paint()..color = isDarkTheme ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(frameRect, const Radius.circular(1.5)),
        Paint()
          ..color = const Color(0xFF64748B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1 / canvasScale,
      );

      // 5. Остекление и импост (ГОСТ обозначение 1- или 2-створчатого)
      final glassPaint = Paint()
        ..color = const Color(0xFF0284C7)
        ..strokeWidth = 1.3 / canvasScale;
      final sashBorderPaint = Paint()
        ..color = const Color(0xFF64748B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9 / canvasScale;

      if (!isTwoSashes && !isThreeSashes) {
        // ОДНОСТВОРЧАТОЕ ОКНО
        final sashRect = Rect.fromCenter(center: Offset(0, frameCenterY), width: w - 5.0, height: frameDepth - 2.2);
        canvas.drawRect(sashRect, sashBorderPaint);
        canvas.drawLine(Offset(-halfW + 3.5, frameCenterY - 1.1), Offset(halfW - 3.5, frameCenterY - 1.1), glassPaint);
        canvas.drawLine(Offset(-halfW + 3.5, frameCenterY + 1.1), Offset(halfW - 3.5, frameCenterY + 1.1), glassPaint);
      } else if (!isThreeSashes) {
        // ДВУХСТВОРЧАТОЕ ОКНО С ЦЕНТРАЛЬНЫМ ИМПОСТОМ
        final impost = Rect.fromCenter(center: Offset(0, frameCenterY), width: 5.5, height: frameDepth);
        canvas.drawRect(impost, Paint()..color = isDarkTheme ? const Color(0xFF334155) : const Color(0xFFE2E8F0));
        canvas.drawRect(impost, Paint()..color = const Color(0xFF64748B)..style = PaintingStyle.stroke..strokeWidth = 1.0 / canvasScale);

        final sashW = (w - 11.0) / 2.0;
        final leftMidX = -halfW + 2.5 + sashW / 2.0;
        final rightMidX = halfW - 2.5 - sashW / 2.0;

        // Левая створка
        canvas.drawRect(Rect.fromCenter(center: Offset(leftMidX, frameCenterY), width: sashW, height: frameDepth - 2.2), sashBorderPaint);
        canvas.drawLine(Offset(-halfW + 3.5, frameCenterY - 1.1), Offset(-3.5, frameCenterY - 1.1), glassPaint);
        canvas.drawLine(Offset(-halfW + 3.5, frameCenterY + 1.1), Offset(-3.5, frameCenterY + 1.1), glassPaint);

        // Правая створка
        canvas.drawRect(Rect.fromCenter(center: Offset(rightMidX, frameCenterY), width: sashW, height: frameDepth - 2.2), sashBorderPaint);
        canvas.drawLine(Offset(3.5, frameCenterY - 1.1), Offset(halfW - 3.5, frameCenterY - 1.1), glassPaint);
        canvas.drawLine(Offset(3.5, frameCenterY + 1.1), Offset(halfW - 3.5, frameCenterY + 1.1), glassPaint);
      } else {
        // ТРЁХСТВОРЧАТОЕ ОКНО
        final impostW = 4.5;
        final sashW = (w - 2 * impostW - 6.0) / 3.0;
        final i1X = -halfW + 3.0 + sashW + impostW / 2.0;
        final i2X = halfW - 3.0 - sashW - impostW / 2.0;

        canvas.drawRect(Rect.fromCenter(center: Offset(i1X, frameCenterY), width: impostW, height: frameDepth), Paint()..color = const Color(0xFF64748B));
        canvas.drawRect(Rect.fromCenter(center: Offset(i2X, frameCenterY), width: impostW, height: frameDepth), Paint()..color = const Color(0xFF64748B));

        for (final mX in [-halfW + 3.0 + sashW / 2.0, 0.0, halfW - 3.0 - sashW / 2.0]) {
          canvas.drawRect(Rect.fromCenter(center: Offset(mX, frameCenterY), width: sashW, height: frameDepth - 2.2), sashBorderPaint);
          canvas.drawLine(Offset(mX - sashW / 2.0 + 1.0, frameCenterY - 1.0), Offset(mX + sashW / 2.0 - 1.0, frameCenterY - 1.0), glassPaint);
          canvas.drawLine(Offset(mX - sashW / 2.0 + 1.0, frameCenterY + 1.0), Offset(mX + sashW / 2.0 - 1.0, frameCenterY + 1.0), glassPaint);
        }
      }

      // 6. Подсветка при выделении
      if (op == selectedOpening) {
        canvas.drawRect(
          Rect.fromLTWH(-halfW - 1, -halfT - 1, w + 2, wallThick + 2),
          Paint()
            ..color = const Color(0xFF0D99FF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2 / canvasScale,
        );
      }

      // 7. Подпись параметров окна по ГОСТ
      final sashTag = isThreeSashes ? '3-ств.' : (isTwoSashes ? '2-ств.' : '1-ств.');
      final tp = TextPainter(
        text: TextSpan(
          text: '$sashTag ${formatLength(op.widthMeters)}×${formatLength(op.heightMeters)}\nh_под=${formatLength(op.sillHeightMeters)}',
          style: TextStyle(
            color: const Color(0xFF0369A1),
            fontSize: 8.5 / canvasScale.clamp(0.6, 1.8),
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final labelY = (intSign > 0)
          ? halfT + 12.0 / canvasScale
          : -halfT - tp.height - 12.0 / canvasScale;

      final labelBg = Rect.fromCenter(
        center: Offset(0, labelY + tp.height / 2),
        width: tp.width + 6 / canvasScale,
        height: tp.height + 4 / canvasScale,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(labelBg, Radius.circular(3 / canvasScale)),
        Paint()..color = (isDarkTheme ? const Color(0xFF0F172A) : Colors.white).withValues(alpha: 0.90),
      );
      tp.paint(canvas, Offset(-tp.width / 2, labelY));

    } else if (op.type == OpeningType.door) {
      final rect = Rect.fromCenter(center: Offset.zero, width: op.widthMeters * 100, height: wallThick);
      final p = Paint();
      final opImg = _resolveTextureImage(op.textureId, loadedImages);
      if (opImg != null) {
        p.shader = ui.ImageShader(
          opImg,
          ui.TileMode.repeated,
          ui.TileMode.repeated,
          (Matrix4.identity()..scaleByDouble(0.5, 0.5, 1.0, 1.0)).storage,
        );
      } else {
        p.color = Colors.white;
      }
      canvas.drawRect(rect, p);
      canvas.drawRect(
        rect,
        Paint()
          ..color = Colors.brown
          ..style = PaintingStyle.stroke
          ..strokeWidth = (op == selectedOpening ? 3.5 : 2.0) / canvasScale,
      );'''

assert old_draw_opening in text, 'old_draw_opening not found'
text = text.replace(old_draw_opening, new_draw_opening, 1)
print('6. Redesigned _drawOpening according to ГОСТ window standard')

with open('C:/Users/Artem/.gemini/antigravity/scratch/floor_plan_lab/lib/main.dart', 'w', encoding='utf-8') as f:
    f.write(text)

print('All enhancements written successfully!')
