import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/app_controller.dart';
import '../../../core/geometry/vec2.dart';
import '../../../core/units/unit_formatter.dart';
import '../../../domain/commands/cad_command.dart';
import '../../../domain/commands/wall_commands.dart';
import '../../../domain/models/wall.dart';
import '../utils/cad_ui_helpers.dart';

class _TapeSegment {
  final double lengthCm;
  final double angleDeg;

  const _TapeSegment({
    required this.lengthCm,
    required this.angleDeg,
  });
}

Future<void> showLaserTapeWizardDialog(
  BuildContext context,
  AppController controller,
) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _LaserTapeWizardDialog(controller: controller),
  );
}

class _LaserTapeWizardDialog extends StatefulWidget {
  final AppController controller;

  const _LaserTapeWizardDialog({required this.controller});

  @override
  State<_LaserTapeWizardDialog> createState() => _LaserTapeWizardDialogState();
}

class _LaserTapeWizardDialogState extends State<_LaserTapeWizardDialog> {
  final TextEditingController _lenCtrl = TextEditingController();
  final TextEditingController _angleCtrl = TextEditingController(text: '0');
  final TextEditingController _diagCtrl = TextEditingController();
  final FocusNode _lenFocus = FocusNode();

  final List<_TapeSegment> _segments = [];
  double _selectedAngleDeg = 0.0;
  double _thicknessCm = 15.0;

  @override
  void dispose() {
    _lenCtrl.dispose();
    _angleCtrl.dispose();
    _diagCtrl.dispose();
    _lenFocus.dispose();
    super.dispose();
  }

  List<Vec2> _computeVertices() {
    final pts = <Vec2>[Vec2.zero];
    for (final seg in _segments) {
      final rad = seg.angleDeg * math.pi / 180.0;
      pts.add(
        pts.last + Vec2(math.cos(rad), math.sin(rad)) * seg.lengthCm,
      );
    }
    return pts;
  }

  void _addSegment() {
    final unit = widget.controller.docStore.document.unitFormat;
    final lenM = UnitFormatter.parseInputToMeters(_lenCtrl.text, unit);
    if (lenM <= 0.05) return;
    final angle = double.tryParse(_angleCtrl.text.replaceAll(',', '.')) ??
        _selectedAngleDeg;
    setState(() {
      _segments.add(_TapeSegment(lengthCm: lenM * 100.0, angleDeg: angle));
      _lenCtrl.clear();
      // Auto-advance clockwise by +90° for convenience on rectangular rooms.
      _selectedAngleDeg = ((angle + 90.0) % 360.0);
      if (_selectedAngleDeg > 180.0) _selectedAngleDeg -= 360.0;
      _angleCtrl.text = _selectedAngleDeg.toStringAsFixed(0);
    });
    _lenFocus.requestFocus();
  }

  void _applyDiagonalTriangulation() {
    if (_segments.length < 2) return;
    final unit = widget.controller.docStore.document.unitFormat;
    final diagM = UnitFormatter.parseInputToMeters(_diagCtrl.text, unit);
    if (diagM <= 0.1) return;
    final d = diagM * 100.0;
    final l1 = _segments[0].lengthCm;
    final l2 = _segments[1].lengthCm;
    // Triangle inequality check
    if (d >= l1 + l2 - 1.0 || d <= (l1 - l2).abs() + 1.0) return;

    // Law of cosines for interior angle B between AB and BC:
    final cosB = ((l1 * l1 + l2 * l2 - d * d) / (2.0 * l1 * l2)).clamp(-1.0, 1.0);
    final interiorRad = math.acos(cosB);
    final turnRad = math.pi - interiorRad;
    final a1Rad = _segments[0].angleDeg * math.pi / 180.0;
    final a2Deg = (a1Rad + turnRad) * 180.0 / math.pi;

    setState(() {
      _segments[1] = _TapeSegment(lengthCm: l2, angleDeg: a2Deg);
    });
  }

  void _commitContour({required bool closeLoop}) {
    if (_segments.isEmpty) return;
    final pts = _computeVertices();
    // Center around (350, 300) in world cm
    final minX = pts.map((p) => p.x).reduce(math.min);
    final maxX = pts.map((p) => p.x).reduce(math.max);
    final minY = pts.map((p) => p.y).reduce(math.min);
    final maxY = pts.map((p) => p.y).reduce(math.max);
    final offset = Vec2(400.0 - (minX + maxX) / 2.0, 320.0 - (minY + maxY) / 2.0);
    final shifted = pts.map((p) => p + offset).toList();

    final cmds = <CadCommand>[];
    for (int i = 0; i < shifted.length - 1; i++) {
      cmds.add(
        AddWallCommand(
          Wall(shifted[i], shifted[i + 1], thicknessCm: _thicknessCm),
        ),
      );
    }
    if (closeLoop &&
        shifted.length >= 3 &&
        (shifted.last - shifted.first).length > 5.0) {
      cmds.add(
        AddWallCommand(
          Wall(shifted.last, shifted.first, thicknessCm: _thicknessCm),
        ),
      );
    }
    widget.controller.docStore.execute(
      CompositeCommand(cmds, description: 'Лазерный обмер по часовой'),
    );
    widget.controller.fitPlanToScreen();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.controller.uiStore.isDarkTheme;
    final unit = widget.controller.docStore.document.unitFormat;
    final unitSuffix = unit == UnitFormat.millimeters ? 'мм' : 'м';
    final pts = _computeVertices();
    final closureGapCm =
        pts.length >= 2 ? (pts.last - pts.first).length : 0.0;
    final closureGapMm = (closureGapCm * 10.0).round();

    const dirs = <({String label, double deg})>[
      (label: '→ 0°', deg: 0.0),
      (label: '↘ 45°', deg: 45.0),
      (label: '↓ 90°', deg: 90.0),
      (label: '↙ 135°', deg: 135.0),
      (label: '← 180°', deg: 180.0),
      (label: '↖ -135°', deg: -135.0),
      (label: '↑ -90°', deg: -90.0),
      (label: '↗ -45°', deg: -45.0),
    ];

    return AlertDialog(
      insetPadding: adaptiveDialogInsetPadding(context),
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      title: const Row(
        children: [
          Icon(Icons.architecture_rounded, color: Color(0xFF0D99FF)),
          SizedBox(width: 8),
          Expanded(child: Text('Лазерный обмер (по часовой стрелке)')),
        ],
      ),
      content: SizedBox(
        width: adaptiveDialogWidth(context, 660),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: dirs
                    .map(
                      (d) => ChoiceChip(
                        label: Text(d.label, style: const TextStyle(fontSize: 11)),
                        selected: (_selectedAngleDeg - d.deg).abs() < 0.5,
                        onSelected: (_) => setState(() {
                          _selectedAngleDeg = d.deg;
                          _angleCtrl.text = d.deg.toStringAsFixed(0);
                        }),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      key: const ValueKey('laser_length_input'),
                      controller: _lenCtrl,
                      focusNode: _lenFocus,
                      autofocus: true,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Длина стены ($unitSuffix)',
                        hintText:
                            unit == UnitFormat.millimeters ? '3450' : '3.45',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (_) => _addSegment(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 86,
                    child: TextField(
                      controller: _angleCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Угол °',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (v) {
                        final parsed = double.tryParse(v.replaceAll(',', '.'));
                        if (parsed != null) _selectedAngleDeg = parsed;
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<double>(
                    value: _thicknessCm,
                    items: const [
                      DropdownMenuItem(value: 10.0, child: Text('10 см')),
                      DropdownMenuItem(value: 15.0, child: Text('15 см')),
                      DropdownMenuItem(value: 20.0, child: Text('20 см')),
                      DropdownMenuItem(value: 25.0, child: Text('25 см')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _thicknessCm = v);
                    },
                  ),
                  const SizedBox(width: 6),
                  FilledButton.icon(
                    key: const ValueKey('laser_add_segment_btn'),
                    onPressed: _addSegment,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Enter'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: Container(
                      height: 220,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark ? Colors.white12 : Colors.black12,
                        ),
                      ),
                      child: CustomPaint(
                        painter: _ContourPreviewPainter(
                          vertices: pts,
                          isDark: isDark,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Стены (${_segments.length}):',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 120,
                          child: _segments.isEmpty
                              ? const Text(
                                  'Введите первую длину и нажмите Enter.',
                                  style: TextStyle(fontSize: 11),
                                )
                              : ListView.builder(
                                  itemCount: _segments.length,
                                  itemBuilder: (_, i) {
                                    final s = _segments[i];
                                    return Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '${i + 1}. ${UnitFormatter.formatLength(s.lengthCm / 100.0, unit)} (${s.angleDeg.round()}°)',
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        InkWell(
                                          onTap: () => setState(
                                            () => _segments.removeAt(i),
                                          ),
                                          child: const Icon(
                                            Icons.close,
                                            size: 14,
                                            color: Colors.redAccent,
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                        ),
                        const Divider(),
                        Text(
                          'Невязка замыкания: $closureGapMm мм',
                          key: const ValueKey('laser_closure_gap'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: closureGapMm <= 30
                                ? const Color(0xFF10B981)
                                : const Color(0xFFF59E0B),
                          ),
                        ),
                        if (_segments.length >= 2) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _diagCtrl,
                                  decoration: InputDecoration(
                                    labelText: 'Диагональ A↔C ($unitSuffix)',
                                    isDense: true,
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              OutlinedButton(
                                onPressed: _applyDiagonalTriangulation,
                                child: const Text('∠', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        if (_segments.length >= 2)
          OutlinedButton(
            onPressed: () => _commitContour(closeLoop: false),
            child: const Text('Вставить как есть'),
          ),
        FilledButton.icon(
          key: const ValueKey('laser_close_contour_btn'),
          onPressed:
              _segments.length >= 2 ? () => _commitContour(closeLoop: true) : null,
          icon: const Icon(Icons.check_circle_outline, size: 17),
          label: const Text('Замкнуть контур'),
        ),
      ],
    );
  }
}

class _ContourPreviewPainter extends CustomPainter {
  final List<Vec2> vertices;
  final bool isDark;

  _ContourPreviewPainter({required this.vertices, required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    if (vertices.length < 2) return;
    double minX = vertices.first.x, maxX = vertices.first.x;
    double minY = vertices.first.y, maxY = vertices.first.y;
    for (final v in vertices) {
      minX = math.min(minX, v.x);
      maxX = math.max(maxX, v.x);
      minY = math.min(minY, v.y);
      maxY = math.max(maxY, v.y);
    }
    final w = math.max(50.0, maxX - minX);
    final h = math.max(50.0, maxY - minY);
    final scale = math.min((size.width - 40) / w, (size.height - 40) / h);
    final cx = (minX + maxX) / 2.0;
    final cy = (minY + maxY) / 2.0;
    Offset mapPt(Vec2 v) => Offset(
          size.width / 2.0 + (v.x - cx) * scale,
          size.height / 2.0 + (v.y - cy) * scale,
        );

    final wallPaint = Paint()
      ..color = const Color(0xFF0D99FF)
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < vertices.length - 1; i++) {
      canvas.drawLine(mapPt(vertices[i]), mapPt(vertices[i + 1]), wallPaint);
    }

    if (vertices.length >= 3) {
      canvas.drawLine(
        mapPt(vertices.last),
        mapPt(vertices.first),
        Paint()
          ..color = const Color(0xFF10B981).withValues(alpha: 0.7)
          ..strokeWidth = 1.8,
      );
      canvas.drawLine(
        mapPt(vertices[0]),
        mapPt(vertices[2]),
        Paint()
          ..color = const Color(0xFFF59E0B).withValues(alpha: 0.5)
          ..strokeWidth = 1.2,
      );
    }

    for (int i = 0; i < vertices.length; i++) {
      final p = mapPt(vertices[i]);
      canvas.drawCircle(p, 4.5, Paint()..color = const Color(0xFF0D99FF));
      final letter = String.fromCharCode(65 + (i % 26));
      final tp = TextPainter(
        text: TextSpan(
          text: letter,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, p + const Offset(6, -12));
    }
  }

  @override
  bool shouldRepaint(covariant _ContourPreviewPainter old) => true;
}
