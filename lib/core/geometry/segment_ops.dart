import 'dart:math' as math;
import 'vec2.dart';

abstract final class SegmentOps {
  /// Intersects two infinite lines `(p1 + t * d1)` and `(p2 + u * d2)`.
  /// Returns `null` if parallel (`|d1 x d2| < eps`).
  static Vec2? intersectInfiniteLines(
    Vec2 p1,
    Vec2 d1,
    Vec2 p2,
    Vec2 d2, {
    double eps = 1e-6,
  }) {
    final denom = d1.cross(d2);
    if (denom.abs() < eps) return null;
    final diff = p2 - p1;
    final t = diff.cross(d2) / denom;
    return p1 + d1 * t;
  }

  /// Unclamped parameter `t` of `p` projected onto segment `a -> b`.
  static double projectUnclampedT(Vec2 p, Vec2 a, Vec2 b) {
    final ab = b - a;
    final l2 = ab.lengthSquared;
    if (l2 < 1e-12) return 0.0;
    return (p - a).dot(ab) / l2;
  }

  /// Clamped parameter `t in [0.0, 1.0]` of `p` projected onto segment `a -> b`.
  static double projectTOnSegment(Vec2 p, Vec2 a, Vec2 b) =>
      projectUnclampedT(p, a, b).clamp(0.0, 1.0);

  /// Closest point on segment `[a, b]` to `p`.
  static Vec2 projectPointOnSegment(Vec2 p, Vec2 a, Vec2 b) {
    final ab = b - a;
    final l2 = ab.lengthSquared;
    if (l2 < 1e-12) return a;
    final t = ((p - a).dot(ab) / l2).clamp(0.0, 1.0);
    return a + ab * t;
  }

  static double distanceToSegment(Vec2 p, Vec2 a, Vec2 b) =>
      (p - projectPointOnSegment(p, a, b)).length;

  /// Returns whether closed segments `[a, b]` and `[c, d]` intersect
  /// (including collinear overlap).
  static bool segmentsIntersect(
    Vec2 a,
    Vec2 b,
    Vec2 c,
    Vec2 d, {
    double eps = 1e-6,
  }) {
    final r = b - a;
    final s = d - c;
    final rxs = r.cross(s);
    final qp = c - a;
    final qpxr = qp.cross(r);

    if (rxs.abs() < eps) {
      if (qpxr.abs() < eps) {
        final rSq = r.lengthSquared;
        if (rSq < 1e-12) {
          return distanceToSegment(a, c, d) <= eps;
        }
        final t0 = qp.dot(r) / rSq;
        final t1 = t0 + s.dot(r) / rSq;
        return math.min(t0, t1) <= 1.0 + eps && math.max(t0, t1) >= -eps;
      }
      return false;
    }

    final t = qp.cross(s) / rxs;
    final u = qpxr / rxs;
    return t >= -eps && t <= 1.0 + eps && u >= -eps && u <= 1.0 + eps;
  }

  /// Proper / endpoint intersection of non-collinear segments `[a, b]` and `[c, d]`.
  /// Returns `(point, t, u)` with `t, u in [0, 1]`, or `null` if disjoint/collinear.
  static ({Vec2 point, double t, double u})? segmentIntersection(
    Vec2 a,
    Vec2 b,
    Vec2 c,
    Vec2 d, {
    double eps = 1e-6,
  }) {
    final r = b - a;
    final s = d - c;
    final rxs = r.cross(s);
    if (rxs.abs() < eps) return null;

    final qp = c - a;
    final t = qp.cross(s) / rxs;
    final u = qp.cross(r) / rxs;
    if (t < -eps || t > 1.0 + eps || u < -eps || u > 1.0 + eps) {
      return null;
    }
    final tc = t.clamp(0.0, 1.0);
    final uc = u.clamp(0.0, 1.0);
    return (point: a + r * tc, t: tc, u: uc);
  }

  static bool segmentIntersectsRect(Vec2 p1, Vec2 p2, Rect2 rect) {
    if (rect.contains(p1) || rect.contains(p2)) return true;

    final minX = math.min(p1.x, p2.x);
    final maxX = math.max(p1.x, p2.x);
    final minY = math.min(p1.y, p2.y);
    final maxY = math.max(p1.y, p2.y);
    if (maxX < rect.left ||
        minX > rect.right ||
        maxY < rect.top ||
        minY > rect.bottom) {
      return false;
    }

    final tl = Vec2(rect.left, rect.top);
    final tr = Vec2(rect.right, rect.top);
    final bl = Vec2(rect.left, rect.bottom);
    final br = Vec2(rect.right, rect.bottom);

    return segmentsIntersect(p1, p2, tl, tr) ||
        segmentsIntersect(p1, p2, tr, br) ||
        segmentsIntersect(p1, p2, br, bl) ||
        segmentsIntersect(p1, p2, bl, tl);
  }
}
