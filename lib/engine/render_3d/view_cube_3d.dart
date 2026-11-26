import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/viewport_store.dart';
import '../../core/geometry/polygon_ops.dart';
import '../../core/geometry/vec2.dart';
import 'camera_3d.dart';
import 'mesh_3d.dart';

class _CubeFaceProjection {
  final ViewCubePreset preset;
  final String label;
  final List<Offset> screenPts;
  final double depth;
  final Color color;

  const _CubeFaceProjection({
    required this.preset,
    required this.label,
    required this.screenPts,
    required this.depth,
    required this.color,
  });
}

class CadViewCubeButton extends StatefulWidget {
  final bool is3DMode;
  final bool isDarkTheme;
  final ViewportStore viewportStore;
  final VoidCallback onToggle3D;

  const CadViewCubeButton({
    super.key,
    required this.is3DMode,
    required this.isDarkTheme,
    required this.viewportStore,
    required this.onToggle3D,
  });

  @override
  State<CadViewCubeButton> createState() => _CadViewCubeButtonState();
}

class _CadViewCubeButtonState extends State<CadViewCubeButton>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  late final AnimationController _snapController;
  double _fromYaw = -0.65;
  double _fromPitch = 0.72;
  double _toYaw = -0.65;
  double _toPitch = 0.72;

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..addListener(_onSnapTick);
  }

  void _onSnapTick() {
    final t = Curves.easeOutCubic.transform(_snapController.value);
    final yaw = _lerpShortestYaw(_fromYaw, _toYaw, t);
    final pitch = _fromPitch + (_toPitch - _fromPitch) * t;
    widget.viewportStore.set3DCamera(yaw: yaw, pitch: pitch);
  }

  static double _lerpShortestYaw(double a, double b, double t) {
    double diff = (b - a) % (2.0 * math.pi);
    if (diff > math.pi) diff -= 2.0 * math.pi;
    if (diff < -math.pi) diff += 2.0 * math.pi;
    return a + diff * t;
  }

  void snapToPreset(ViewCubePreset preset) {
    final target = Camera3D.presetAngles(preset);
    _fromYaw = widget.viewportStore.cameraYaw;
    _fromPitch = widget.viewportStore.cameraPitch;
    _toYaw = target.yaw;
    _toPitch = target.pitch;
    _snapController.forward(from: 0.0);
  }

  @override
  void dispose() {
    _snapController.removeListener(_onSnapTick);
    _snapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bgBase = widget.isDarkTheme ? const Color(0xFF1E1E22) : Colors.white;
    final borderBase =
        widget.isDarkTheme ? const Color(0xFF3E3E44) : const Color(0xFFCBD5E1);

    if (!widget.is3DMode) {
      return MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        cursor: SystemMouseCursors.click,
        child: Tooltip(
          message: 'Переключиться в 3D вид',
          child: GestureDetector(
            onTap: widget.onToggle3D,
            child: AnimatedScale(
              scale: _isHovered ? 1.08 : 1.0,
              duration: const Duration(milliseconds: 150),
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: bgBase.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _isHovered ? const Color(0xFF38BDF8) : borderBase,
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _isHovered
                          ? const Color(0xFF0D99FF).withValues(alpha: 0.35)
                          : (widget.isDarkTheme
                              ? Colors.black45
                              : Colors.black12),
                      blurRadius: _isHovered ? 14 : 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ListenableBuilder(
                  listenable: widget.viewportStore,
                  builder: (_, _) => CustomPaint(
                    painter: _CadViewCubePainter(
                      is3DMode: false,
                      isHovered: _isHovered,
                      yaw: widget.viewportStore.cameraYaw,
                      pitch: widget.viewportStore.cameraPitch,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // 3D mode: interactive rotating cube + face hotzones + '2D' return button
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Quick camera face preset strip above the cube
        Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: bgBase.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderBase),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _presetBtn('Сверху', ViewCubePreset.top),
              const SizedBox(width: 4),
              _presetBtn('Спереди', ViewCubePreset.front),
              const SizedBox(width: 4),
              _presetBtn('Справа', ViewCubePreset.right),
              const SizedBox(width: 4),
              _presetBtn('Изо', ViewCubePreset.iso),
            ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Rotating 3D cube with clickable face hotzones
            ListenableBuilder(
              listenable: widget.viewportStore,
              builder: (_, _) {
                final yaw = widget.viewportStore.cameraYaw;
                final pitch = widget.viewportStore.cameraPitch;
                const cubeSize = Size(64, 64);
                final visibleFaces = _projectCubeFaces(cubeSize, yaw, pitch);
                return GestureDetector(
                  onTapUp: (details) {
                    for (int i = visibleFaces.length - 1; i >= 0; i--) {
                      final f = visibleFaces[i];
                      if (PolygonOps.pointInRing(
                        Vec2(details.localPosition.dx, details.localPosition.dy),
                        [for (final p in f.screenPts) Vec2(p.dx, p.dy)],
                      )) {
                        snapToPreset(f.preset);
                        return;
                      }
                    }
                    snapToPreset(ViewCubePreset.iso);
                  },
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: bgBase.withValues(alpha: 0.96),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFF59E0B),
                        width: 1.5,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black38,
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: CustomPaint(
                      painter: _CadViewCubePainter(
                        is3DMode: true,
                        isHovered: _isHovered,
                        yaw: yaw,
                        pitch: pitch,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 6),
            // Dedicated 2D return button preserving required tooltip
            Tooltip(
              message: 'Вернуться в 2D чертёж',
              child: InkWell(
                onTap: widget.onToggle3D,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D99FF),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black38,
                        blurRadius: 8,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Text(
                    '2D',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _presetBtn(String label, ViewCubePreset preset) {
    final textCol =
        widget.isDarkTheme ? Colors.white : const Color(0xFF0F172A);
    return InkWell(
      onTap: () => snapToPreset(preset),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: widget.isDarkTheme
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: textCol,
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

List<_CubeFaceProjection> _projectCubeFaces(
  Size size,
  double yaw,
  double pitch,
) {
  final cx = size.width * 0.5;
  final cy = size.height * 0.5;
  final double r = math.min(size.width, size.height) * 0.25;

  final cosY = math.cos(yaw);
  final sinY = math.sin(yaw);
  final cosP = math.cos(pitch);
  final sinP = math.sin(pitch);
  final viewDir = Vec3(sinY * cosP, cosY * cosP, sinP);

  (Offset, double) projectLocal(Vec3 pt) {
    final rx = pt.x * cosY - pt.y * sinY;
    final ry = pt.x * sinY + pt.y * cosY;
    final sx = cx + rx;
    final sy = cy + ry * sinP - pt.z * cosP;
    final depth = ry * cosP + pt.z * sinP;
    return (Offset(sx, sy), depth);
  }

  final specs = <({
    ViewCubePreset preset,
    String label,
    Vec3 normal,
    List<Vec3> verts,
    Color color,
  })>[
    (
      preset: ViewCubePreset.top,
      label: 'В',
      normal: const Vec3(0, 0, 1),
      verts: [
        Vec3(-r, -r, r),
        Vec3(r, -r, r),
        Vec3(r, r, r),
        Vec3(-r, r, r),
      ],
      color: const Color(0xFF38BDF8),
    ),
    (
      preset: ViewCubePreset.front,
      label: 'П',
      normal: const Vec3(0, 1, 0),
      verts: [
        Vec3(-r, r, -r),
        Vec3(r, r, -r),
        Vec3(r, r, r),
        Vec3(-r, r, r),
      ],
      color: const Color(0xFF0284C7),
    ),
    (
      preset: ViewCubePreset.back,
      label: 'З',
      normal: const Vec3(0, -1, 0),
      verts: [
        Vec3(r, -r, -r),
        Vec3(-r, -r, -r),
        Vec3(-r, -r, r),
        Vec3(r, -r, r),
      ],
      color: const Color(0xFF0369A1),
    ),
    (
      preset: ViewCubePreset.right,
      label: 'ПР',
      normal: const Vec3(-1, 0, 0),
      verts: [
        Vec3(-r, -r, -r),
        Vec3(-r, r, -r),
        Vec3(-r, r, r),
        Vec3(-r, -r, r),
      ],
      color: const Color(0xFF0EA5E9),
    ),
    (
      preset: ViewCubePreset.left,
      label: 'Л',
      normal: const Vec3(1, 0, 0),
      verts: [
        Vec3(r, r, -r),
        Vec3(r, -r, -r),
        Vec3(r, -r, r),
        Vec3(r, r, r),
      ],
      color: const Color(0xFF0369A1),
    ),
  ];

  final out = <_CubeFaceProjection>[];
  for (final s in specs) {
    if (s.normal.dot(viewDir) <= 0.02) continue;
    final projected = s.verts.map(projectLocal).toList();
    final avgDepth = projected.fold<double>(0.0, (acc, p) => acc + p.$2) / 4.0;
    out.add(
      _CubeFaceProjection(
        preset: s.preset,
        label: s.label,
        screenPts: [for (final p in projected) p.$1],
        depth: avgDepth,
        color: s.color,
      ),
    );
  }
  out.sort((a, b) => a.depth.compareTo(b.depth));
  return out;
}

class _CadViewCubePainter extends CustomPainter {
  final bool is3DMode;
  final bool isHovered;
  final double yaw;
  final double pitch;

  _CadViewCubePainter({
    required this.is3DMode,
    required this.isHovered,
    required this.yaw,
    required this.pitch,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    if (!is3DMode) {
      const double s = 18.0;
      final pTop = Offset(cx, cy - s * 0.95);
      final pRightTop = Offset(cx + s * 0.9, cy - s * 0.45);
      final pLeftTop = Offset(cx - s * 0.9, cy - s * 0.45);
      final pCenter = Offset(cx, cy + s * 0.05);
      final pRightBottom = Offset(cx + s * 0.9, cy + s * 0.65);
      final pLeftBottom = Offset(cx - s * 0.9, cy + s * 0.65);
      final pBottom = Offset(cx, cy + s * 1.15);

      final topPath = Path()
        ..moveTo(pTop.dx, pTop.dy)
        ..lineTo(pRightTop.dx, pRightTop.dy)
        ..lineTo(pCenter.dx, pCenter.dy)
        ..lineTo(pLeftTop.dx, pLeftTop.dy)
        ..close();
      final leftPath = Path()
        ..moveTo(pLeftTop.dx, pLeftTop.dy)
        ..lineTo(pCenter.dx, pCenter.dy)
        ..lineTo(pBottom.dx, pBottom.dy)
        ..lineTo(pLeftBottom.dx, pLeftBottom.dy)
        ..close();
      final rightPath = Path()
        ..moveTo(pCenter.dx, pCenter.dy)
        ..lineTo(pRightTop.dx, pRightTop.dy)
        ..lineTo(pRightBottom.dx, pRightBottom.dy)
        ..lineTo(pBottom.dx, pBottom.dy)
        ..close();

      canvas.drawPath(topPath, Paint()..color = const Color(0xFF38BDF8));
      canvas.drawPath(leftPath, Paint()..color = const Color(0xFF0284C7));
      canvas.drawPath(rightPath, Paint()..color = const Color(0xFF0369A1));

      final strokePaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.65)
        ..strokeWidth = 1.0
        ..style = PaintingStyle.stroke;
      canvas.drawPath(topPath, strokePaint);
      canvas.drawPath(leftPath, strokePaint);
      canvas.drawPath(rightPath, strokePaint);

      final tp = TextPainter(
        text: TextSpan(
          text: '3D',
          style: TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.8,
            shadows: [
              Shadow(
                color: Colors.black.withValues(alpha: 0.8),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2 - 1));
      return;
    }

    final faces = _projectCubeFaces(size, yaw, pitch);
    final strokePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    for (final f in faces) {
      final path = Path()
        ..moveTo(f.screenPts[0].dx, f.screenPts[0].dy)
        ..lineTo(f.screenPts[1].dx, f.screenPts[1].dy)
        ..lineTo(f.screenPts[2].dx, f.screenPts[2].dy)
        ..lineTo(f.screenPts[3].dx, f.screenPts[3].dy)
        ..close();
      final col = f.preset == ViewCubePreset.top
          ? const Color(0xFFF59E0B)
          : (f.preset == ViewCubePreset.front
              ? const Color(0xFFD97706)
              : const Color(0xFFB45309));
      canvas.drawPath(path, Paint()..color = col);
      canvas.drawPath(path, strokePaint);

      final faceCenter = Offset(
        (f.screenPts[0].dx + f.screenPts[2].dx) * 0.5,
        (f.screenPts[0].dy + f.screenPts[2].dy) * 0.5,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: f.label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 8.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(faceCenter.dx - tp.width / 2, faceCenter.dy - tp.height / 2),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CadViewCubePainter oldDelegate) =>
      oldDelegate.is3DMode != is3DMode ||
      oldDelegate.isHovered != isHovered ||
      oldDelegate.yaw != yaw ||
      oldDelegate.pitch != pitch;
}
