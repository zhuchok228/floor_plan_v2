import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import '../../core/geometry/vec2.dart';
import '../../domain/models/project_document.dart';
import 'mesh_3d.dart';

enum ViewCubePreset { top, front, right, back, left, iso }

class Camera3D {
  final double yaw;
  final double pitch;
  final double zoom;
  final Offset pan;
  final Offset pivot;
  final Offset screenCenter;
  final double cosY;
  final double sinY;
  final double cosP;
  final double sinP;
  final Vec3 viewDir;

  Camera3D._({
    required this.yaw,
    required this.pitch,
    required this.zoom,
    required this.pan,
    required this.pivot,
    required this.screenCenter,
    required this.cosY,
    required this.sinY,
    required this.cosP,
    required this.sinP,
    required this.viewDir,
  });

  factory Camera3D.fromViewport({
    required Size size,
    required double yaw,
    required double pitch,
    required double zoom,
    required Offset pan,
    required Offset pivot,
  }) {
    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosP = math.cos(pitch);
    final sinP = math.sin(pitch);
    final screenCenter =
        Offset(size.width / 2.0, size.height / 2.0 + 40.0) + pan;
    // Unit vector pointing from scene origin toward the viewer (matches depth = pt · viewDir)
    final viewDir = Vec3(sinY * cosP, cosY * cosP, sinP);
    return Camera3D._(
      yaw: yaw,
      pitch: pitch,
      zoom: zoom,
      pan: pan,
      pivot: pivot,
      screenCenter: screenCenter,
      cosY: cosY,
      sinY: sinY,
      cosP: cosP,
      sinP: sinP,
      viewDir: viewDir,
    );
  }

  (Offset screen, double depth) project(Vec3 pt) {
    final dx = (pt.x - pivot.dx) * zoom;
    final dy = (pt.y - pivot.dy) * zoom;
    final dz = pt.z * zoom;

    final rx = dx * cosY - dy * sinY;
    final ry = dx * sinY + dy * cosY;

    final sx = screenCenter.dx + rx;
    final sy = screenCenter.dy + ry * sinP - dz * cosP;
    final depth = ry * cosP + dz * sinP;
    return (Offset(sx, sy), depth);
  }

  Vec2 rotatedXY(Vec2 worldPt) {
    final dx = worldPt.x - pivot.dx;
    final dy = worldPt.y - pivot.dy;
    return Vec2(
      dx * cosY - dy * sinY,
      dx * sinY + dy * cosY,
    );
  }

  bool isOutwardNormalFrontFacing(Vec3 outwardUnitNormal) {
    return outwardUnitNormal.dot(viewDir) > -1e-4;
  }

  static ({double yaw, double pitch}) presetAngles(ViewCubePreset preset) {
    return switch (preset) {
      ViewCubePreset.iso => (yaw: -0.65, pitch: 0.72),
      ViewCubePreset.top => (yaw: 0.0, pitch: 1.54),
      ViewCubePreset.front => (yaw: 0.0, pitch: 0.14),
      ViewCubePreset.right => (yaw: -math.pi / 2.0, pitch: 0.14),
      ViewCubePreset.back => (yaw: math.pi, pitch: 0.14),
      ViewCubePreset.left => (yaw: math.pi / 2.0, pitch: 0.14),
    };
  }

  static ({double minX, double minY, double maxX, double maxY})
      computeSceneBounds(ProjectDocument doc) {
    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = -double.infinity;
    double maxY = -double.infinity;

    void expand(double x, double y) {
      if (x < minX) minX = x;
      if (y < minY) minY = y;
      if (x > maxX) maxX = x;
      if (y > maxY) maxY = y;
    }

    for (final w in doc.walls) {
      expand(w.start.x, w.start.y);
      expand(w.end.x, w.end.y);
    }
    for (final z in doc.zones) {
      for (final p in z.polygon) {
        expand(p.x, p.y);
      }
    }
    for (final o in doc.objects) {
      final r = math.max(o.widthMeters, o.depthMeters) * 50.0;
      expand(o.position.x - r, o.position.y - r);
      expand(o.position.x + r, o.position.y + r);
    }
    for (final e in doc.electricalItems) {
      expand(e.position.x, e.position.y);
    }

    if (minX > maxX) {
      return (minX: 0.0, minY: 0.0, maxX: 600.0, maxY: 400.0);
    }
    return (minX: minX, minY: minY, maxX: maxX, maxY: maxY);
  }

  static Offset computeScenePivot(ProjectDocument doc) {
    final b = computeSceneBounds(doc);
    return Offset((b.minX + b.maxX) * 0.5, (b.minY + b.maxY) * 0.5);
  }
}
