import 'dart:math' as math;

import 'package:flutter/material.dart';

class CompassWidget extends StatelessWidget {
  final double northAngleDeg;
  final ValueChanged<double> onAngleChanged;
  final bool isDarkTheme;

  const CompassWidget({
    super.key,
    required this.northAngleDeg,
    required this.onAngleChanged,
    this.isDarkTheme = true,
  });

  void _updateFromLocalOffset(Offset localPos, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final delta = localPos - center;
    if (delta.distance < 4.0) return;
    double deg = (math.atan2(delta.dx, -delta.dy) * 180.0 / math.pi);
    if (deg < 0) deg += 360.0;
    onAngleChanged((deg / 5.0).round() * 5.0);
  }

  @override
  Widget build(BuildContext context) {
    const double sz = 68.0;
    return Tooltip(
      message: 'Компас инсоляции (Север: ${northAngleDeg.round()}°) — потяните или нажмите',
      child: GestureDetector(
        key: const ValueKey('compass_widget'),
        onPanUpdate: (d) =>
            _updateFromLocalOffset(d.localPosition, const Size(sz, sz)),
        onTapDown: (d) =>
            _updateFromLocalOffset(d.localPosition, const Size(sz, sz)),
        child: Container(
          width: sz,
          height: sz,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: (isDarkTheme ? const Color(0xFF0F172A) : Colors.white)
                .withValues(alpha: 0.92),
            border: Border.all(
              color: isDarkTheme ? Colors.white24 : const Color(0xFFCBD5E1),
              width: 1.4,
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: CustomPaint(
            painter: _CompassDialPainter(
              northAngleDeg: northAngleDeg,
              isDarkTheme: isDarkTheme,
            ),
          ),
        ),
      ),
    );
  }
}

class _CompassDialPainter extends CustomPainter {
  final double northAngleDeg;
  final bool isDarkTheme;

  const _CompassDialPainter({
    required this.northAngleDeg,
    required this.isDarkTheme,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final r = size.width * 0.42;

    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = (isDarkTheme ? Colors.white12 : Colors.black12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    final rad = northAngleDeg * math.pi / 180.0;
    final northDir = Offset(math.sin(rad), -math.cos(rad));
    final perp = Offset(-northDir.dy, northDir.dx);

    // North red needle
    final nPath = Path()
      ..moveTo(center.dx + northDir.dx * (r - 2), center.dy + northDir.dy * (r - 2))
      ..lineTo(center.dx + perp.dx * 5.5, center.dy + perp.dy * 5.5)
      ..lineTo(center.dx - perp.dx * 5.5, center.dy - perp.dy * 5.5)
      ..close();
    canvas.drawPath(nPath, Paint()..color = const Color(0xFFEF4444));

    // South slate needle
    final sPath = Path()
      ..moveTo(center.dx - northDir.dx * (r - 4), center.dy - northDir.dy * (r - 4))
      ..lineTo(center.dx + perp.dx * 4.5, center.dy + perp.dy * 4.5)
      ..lineTo(center.dx - perp.dx * 4.5, center.dy - perp.dy * 4.5)
      ..close();
    canvas.drawPath(
      sPath,
      Paint()
        ..color = isDarkTheme ? Colors.white38 : const Color(0xFF94A3B8),
    );

    canvas.drawCircle(center, 3.0, Paint()..color = Colors.white);

    final tp = TextPainter(
      text: TextSpan(
        text: 'С',
        style: TextStyle(
          color: const Color(0xFFEF4444),
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final lblPos = center + northDir * (r * 0.56);
    tp.paint(canvas, Offset(lblPos.dx - tp.width / 2, lblPos.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _CompassDialPainter oldDelegate) =>
      oldDelegate.northAngleDeg != northAngleDeg ||
      oldDelegate.isDarkTheme != isDarkTheme;
}
