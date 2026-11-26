import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import '../../core/geometry/vec2.dart';
import '../../domain/models/project_document.dart';
import 'mesh_3d.dart';

enum ViewCubePreset { top, front, right, back, left, iso }

enum CameraMode3D { orbit, walkthrough }

class Camera3D {
  final CameraMode3D mode;
  final double yaw;
  final double pitch;
  final double zoom;
  final Offset pan;
  final Offset pivot;
  final Offset screenCenter;
  final Size viewportSize;
  final Vec3? eyePosCm;
  final double fovDeg;
  final double focalLengthPx;
  final double cosY;
  final double sinY;
  final double cosP;
  final double sinP;
  final Vec3 viewDir;
  final Vec3 forward;
  final Vec3 right;
  final Vec3 up;

  Camera3D._({
    required this.mode,
    required this.yaw,
    required this.pitch,
    required this.zoom,
    required this.pan,
    required this.pivot,
    required this.screenCenter,
    required this.viewportSize,
    required this.eyePosCm,
    required this.fovDeg,
    required this.focalLengthPx,
    required this.cosY,
    required this.sinY,
    required this.cosP,
    required this.sinP,
    required this.viewDir,
    required this.forward,
    required this.right,
    required this.up,
  });

  factory Camera3D.fromViewport({
    required Size size,
    required double yaw,
    required double pitch,
    required double zoom,
    required Offset pan,
    required Offset pivot,
    CameraMode3D mode = CameraMode3D.orbit,
    Vec3? eyePosCm,
    double fovDeg = 60.0,
  }) {
    if (mode == CameraMode3D.walkthrough && eyePosCm != null) {
      return Camera3D.walkthrough(
        size: size,
        eyePosCm: eyePosCm,
        yaw: yaw,
        pitch: pitch,
        fovDeg: fovDeg,
      );
    }
    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosP = math.cos(pitch);
    final sinP = math.sin(pitch);
    final screenCenter =
        Offset(size.width / 2.0, size.height / 2.0 + 40.0) + pan;
    // Unit vector pointing from scene origin toward the viewer (matches depth = pt · viewDir)
    final viewDir = Vec3(sinY * cosP, cosY * cosP, sinP);
    return Camera3D._(
      mode: CameraMode3D.orbit,
      yaw: yaw,
      pitch: pitch,
      zoom: zoom,
      pan: pan,
      pivot: pivot,
      screenCenter: screenCenter,
      viewportSize: size,
      eyePosCm: null,
      fovDeg: fovDeg,
      focalLengthPx: 1.0,
      cosY: cosY,
      sinY: sinY,
      cosP: cosP,
      sinP: sinP,
      viewDir: viewDir,
      forward: viewDir * -1.0,
      right: Vec3(cosY, -sinY, 0.0),
      up: const Vec3(0.0, 0.0, 1.0),
    );
  }

  factory Camera3D.walkthrough({
    required Size size,
    required Vec3 eyePosCm,
    required double yaw,
    required double pitch,
    double fovDeg = 60.0,
  }) {
    final safeW = math.max(1.0, size.width);
    final safeH = math.max(1.0, size.height);
    final clampedPitch = pitch.clamp(-1.15, 1.15);
    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosP = math.cos(clampedPitch);
    final sinP = math.sin(clampedPitch);

    final forward = Vec3(cosY * cosP, sinY * cosP, sinP).normalized;
    final right = Vec3(-sinY, cosY, 0.0).normalized;
    final up = right.cross(forward).normalized;
    final halfFovRad = (fovDeg.clamp(35.0, 100.0) * 0.5) * math.pi / 180.0;
    final focal = (safeH * 0.5) / math.tan(halfFovRad);

    return Camera3D._(
      mode: CameraMode3D.walkthrough,
      yaw: yaw,
      pitch: clampedPitch,
      zoom: 1.0,
      pan: Offset.zero,
      pivot: Offset(eyePosCm.x, eyePosCm.y),
      screenCenter: Offset(safeW * 0.5, safeH * 0.5),
      viewportSize: size,
      eyePosCm: eyePosCm,
      fovDeg: fovDeg,
      focalLengthPx: focal,
      cosY: cosY,
      sinY: sinY,
      cosP: cosP,
      sinP: sinP,
      viewDir: forward * -1.0,
      forward: forward,
      right: right,
      up: up,
    );
  }

  static const double nearPlaneCm = 10.0;

  (Offset screen, double depth) project(Vec3 pt) {
    if (mode == CameraMode3D.walkthrough && eyePosCm != null) {
      final rel = pt - eyePosCm!;
      final cz = rel.dot(forward);
      final cx = rel.dot(right);
      final cy = rel.dot(up);
      final czSafe = cz < nearPlaneCm ? nearPlaneCm : cz;
      final sx = screenCenter.dx + (cx / czSafe) * focalLengthPx;
      final sy = screenCenter.dy - (cy / czSafe) * focalLengthPx;
      return (Offset(sx, sy), -cz);
    }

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

  /// Projects a 3D polygon, performing Sutherland-Hodgman clipping against the
  /// near plane (`cz >= 10 cm`) in walkthrough mode so faces behind the camera
  /// never distort or produce NaN/Inf.
  List<(Offset screen, double depth)>? projectClippedPolygon(
    List<Vec3> worldPoly,
  ) {
    if (worldPoly.length < 3) return null;
    if (mode != CameraMode3D.walkthrough || eyePosCm == null) {
      return [for (final p in worldPoly) project(p)];
    }

    final camPts = <Vec3>[
      for (final p in worldPoly)
        Vec3(
          (p - eyePosCm!).dot(right),
          (p - eyePosCm!).dot(up),
          (p - eyePosCm!).dot(forward),
        ),
    ];

    final clipped = <Vec3>[];
    for (int i = 0; i < camPts.length; i++) {
      final a = camPts[i];
      final b = camPts[(i + 1) % camPts.length];
      final aIn = a.z >= nearPlaneCm;
      final bIn = b.z >= nearPlaneCm;
      if (aIn && bIn) {
        clipped.add(b);
      } else if (aIn && !bIn) {
        final t = (nearPlaneCm - a.z) / (b.z - a.z);
        clipped.add(a + (b - a) * t);
      } else if (!aIn && bIn) {
        final t = (nearPlaneCm - a.z) / (b.z - a.z);
        clipped.add(a + (b - a) * t);
        clipped.add(b);
      }
    }

    if (clipped.length < 3) return null;

    return [
      for (final c in clipped)
        (
          Offset(
            screenCenter.dx + (c.x / c.z) * focalLengthPx,
            screenCenter.dy - (c.y / c.z) * focalLengthPx,
          ),
          -c.z,
        ),
    ];
  }

  Vec2 rotatedXY(Vec2 worldPt) {
    final dx = worldPt.x - pivot.dx;
    final dy = worldPt.y - pivot.dy;
    return Vec2(
      dx * cosY - dy * sinY,
      dx * sinY + dy * cosY,
    );
  }

  bool isOutwardNormalFrontFacing(
    Vec3 outwardUnitNormal, {
    Vec3? faceCenter,
  }) {
    if (mode == CameraMode3D.walkthrough && eyePosCm != null) {
      if (faceCenter == null) return true;
      return (eyePosCm! - faceCenter).dot(outwardUnitNormal) > -1e-4;
    }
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
