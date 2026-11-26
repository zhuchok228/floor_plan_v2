import 'dart:math' as math;
import 'segment_ops.dart';
import 'vec2.dart';

abstract final class PolygonOps {
  /// Twice the signed area (`sum(x_i * y_{i+1} - x_{i+1} * y_i)`).
  /// In +y-down coordinates, positive means clockwise visually.
  static double signedArea2(List<Vec2> poly) {
    if (poly.length < 3) return 0.0;
    double area2 = 0.0;
    for (int i = 0; i < poly.length; i++) {
      final p1 = poly[i];
      final p2 = poly[(i + 1) % poly.length];
      area2 += p1.x * p2.y - p2.x * p1.y;
    }
    return area2;
  }

  static double polygonAreaCm2(List<Vec2> poly) => signedArea2(poly).abs() / 2.0;

  static double areaSqM(List<Vec2> poly) => polygonAreaCm2(poly) / 10000.0;

  static double areaSqMWithHoles(
    List<Vec2> outer,
    List<List<Vec2>> holes,
  ) {
    final outerArea = areaSqM(outer);
    final holeArea = holes.fold<double>(0.0, (s, h) => s + areaSqM(h));
    return math.max(0.0, outerArea - holeArea);
  }

  static double perimeterM(List<Vec2> poly) {
    if (poly.length < 2) return 0.0;
    double p = 0.0;
    for (int i = 0; i < poly.length; i++) {
      p += (poly[(i + 1) % poly.length] - poly[i]).length;
    }
    return p / 100.0;
  }

  static Vec2 visualCentroid(List<Vec2> poly) {
    if (poly.isEmpty) return Vec2.zero;
    double cx = 0.0;
    double cy = 0.0;
    double area2 = 0.0;
    for (int i = 0; i < poly.length; i++) {
      final p0 = poly[i];
      final p1 = poly[(i + 1) % poly.length];
      final a = p0.x * p1.y - p1.x * p0.y;
      area2 += a;
      cx += (p0.x + p1.x) * a;
      cy += (p0.y + p1.y) * a;
    }
    if (area2.abs() < 1e-5) {
      double sx = 0.0;
      double sy = 0.0;
      for (final p in poly) {
        sx += p.x;
        sy += p.y;
      }
      return Vec2(sx / poly.length, sy / poly.length);
    }
    final signedArea = area2 * 0.5;
    return Vec2(cx / (6.0 * signedArea), cy / (6.0 * signedArea));
  }

  static bool pointOnSegment(
    Vec2 p,
    Vec2 a,
    Vec2 b, {
    double eps = 1e-4,
  }) {
    final ab = b - a;
    final ap = p - a;
    if (ab.cross(ap).abs() > eps * math.max(1.0, ab.length)) return false;
    final dot = ap.dot(ab);
    return dot >= -eps && dot <= ab.lengthSquared + eps;
  }

  static bool pointInRing(
    Vec2 pt,
    List<Vec2> ring, {
    bool includeBoundary = true,
    double eps = 1e-4,
  }) {
    if (ring.length < 3) return false;
    for (int i = 0; i < ring.length; i++) {
      if (pointOnSegment(pt, ring[i], ring[(i + 1) % ring.length], eps: eps)) {
        return includeBoundary;
      }
    }
    bool inside = false;
    for (int i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final xi = ring[i].x, yi = ring[i].y;
      final xj = ring[j].x, yj = ring[j].y;
      if ((yi > pt.y) != (yj > pt.y)) {
        final xAtY = (xj - xi) * (pt.y - yi) / (yj - yi) + xi;
        if (pt.x < xAtY) inside = !inside;
      }
    }
    return inside;
  }

  static bool pointInPolygon(
    Vec2 pt,
    List<Vec2> outer, {
    List<List<Vec2>> holes = const [],
    bool includeBoundary = true,
    double eps = 1e-4,
  }) {
    if (!pointInRing(pt, outer, includeBoundary: includeBoundary, eps: eps)) {
      return false;
    }
    for (final hole in holes) {
      if (pointInRing(pt, hole, includeBoundary: !includeBoundary, eps: eps)) {
        return false;
      }
    }
    return true;
  }

  /// Clips [subject] polygon against the inside half-plane to the left/right of
  /// directed edge `a -> b` matching [insideSign] (`>= 0` for left-of-edge when
  /// `(p - a) x (b - a)` or `(b - a) x (p - a)` is used).
  static List<Vec2> clipPolygonHalfPlane(
    List<Vec2> subject,
    Vec2 a,
    Vec2 b, {
    double insideSign = 1.0,
  }) {
    if (subject.isEmpty) return const [];
    final edge = b - a;
    bool isInside(Vec2 p) => edge.cross(p - a) * insideSign >= -1e-9;

    final out = <Vec2>[];
    for (int i = 0; i < subject.length; i++) {
      final curr = subject[i];
      final prev = subject[(i - 1 + subject.length) % subject.length];
      final currIn = isInside(curr);
      final prevIn = isInside(prev);
      if (currIn) {
        if (!prevIn) {
          final inter = SegmentOps.intersectInfiniteLines(
            prev,
            curr - prev,
            a,
            edge,
            eps: 1e-9,
          );
          if (inter != null) out.add(inter);
        }
        out.add(curr);
      } else if (prevIn) {
        final inter = SegmentOps.intersectInfiniteLines(
          prev,
          curr - prev,
          a,
          edge,
          eps: 1e-9,
        );
        if (inter != null) out.add(inter);
      }
    }
    return out;
  }

  /// Sutherland-Hodgman clipping of [subject] against convex polygon [clipConvex].
  static List<Vec2> clipPolygon(List<Vec2> subject, List<Vec2> clipConvex) {
    if (subject.length < 3 || clipConvex.length < 3) return const [];
    final clipArea = signedArea2(clipConvex);
    if (clipArea.abs() < 1e-9) return const [];
    final insideSign = clipArea > 0 ? 1.0 : -1.0;

    List<Vec2> output = List<Vec2>.from(subject);
    for (int i = 0; i < clipConvex.length; i++) {
      if (output.isEmpty) break;
      final a = clipConvex[i];
      final b = clipConvex[(i + 1) % clipConvex.length];
      output = clipPolygonHalfPlane(output, a, b, insideSign: insideSign);
    }
    return output;
  }

  /// Offsets each edge `i -> (i + 1)` inward by [edgeInwardOffsetsCm]`[i]`.
  /// Negative offset values push the edge outward.
  /// Handles miter spikes and falls back to [poly] if offset collapses polygon.
  static List<Vec2> offsetPolygon(
    List<Vec2> poly,
    List<double> edgeInwardOffsetsCm, {
    double miterLimitFactor = 3.0,
    bool fallbackOnCollapse = true,
  }) {
    final n = poly.length;
    if (n < 3 || edgeInwardOffsetsCm.length != n) return List<Vec2>.from(poly);

    final area2 = signedArea2(poly);
    if (area2.abs() < 1e-4) return List<Vec2>.from(poly);
    final orientSign = area2 >= 0 ? 1.0 : -1.0;

    final offsetLines = <({Vec2 pt, Vec2 dir, Vec2 inwardNormal, double off})>[];
    for (int i = 0; i < n; i++) {
      final p0 = poly[i];
      final p1 = poly[(i + 1) % n];
      final edge = p1 - p0;
      final len = edge.length;
      if (len < 1e-6) {
        return List<Vec2>.from(poly);
      }
      final dir = edge / len;
      final inwardNormal = Vec2(-dir.y * orientSign, dir.x * orientSign);
      final off = edgeInwardOffsetsCm[i];
      offsetLines.add((
        pt: p0 + inwardNormal * off,
        dir: dir,
        inwardNormal: inwardNormal,
        off: off,
      ));
    }

    final result = <Vec2>[];
    for (int i = 0; i < n; i++) {
      final prevLine = offsetLines[(i - 1 + n) % n];
      final currLine = offsetLines[i];
      final vertex = poly[i];

      final inter = SegmentOps.intersectInfiniteLines(
        prevLine.pt,
        prevLine.dir,
        currLine.pt,
        currLine.dir,
        eps: 1e-6,
      );

      if (inter == null) {
        // Collinear or 180-degree edges: average shifted vertex.
        final pA = vertex + prevLine.inwardNormal * prevLine.off;
        final pB = vertex + currLine.inwardNormal * currLine.off;
        result.add(Vec2((pA.x + pB.x) / 2.0, (pA.y + pB.y) / 2.0));
        continue;
      }

      final maxOff = math.max(prevLine.off.abs(), currLine.off.abs());
      final miterDist = (inter - vertex).length;
      if (maxOff > 1e-6 && miterDist > maxOff * miterLimitFactor) {
        // Bevel clamp extreme acute spikes.
        final pA = vertex + prevLine.inwardNormal * prevLine.off;
        final pB = vertex + currLine.inwardNormal * currLine.off;
        result.add(pA);
        result.add(pB);
      } else {
        result.add(inter);
      }
    }

    if (fallbackOnCollapse && polygonAreaCm2(result) <= 250.0) {
      return List<Vec2>.from(poly);
    }
    return result;
  }
}
