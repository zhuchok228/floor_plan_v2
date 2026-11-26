import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/geometry/segment_ops.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/core/units/unit_formatter.dart';

void main() {
  group('Vec2 & Rect2', () {
    test('vector arithmetic, dot, cross, perp, normalize, and rotate', () {
      const a = Vec2(3, 4);
      const b = Vec2(1, -2);
      expect(a + b, const Vec2(4, 2));
      expect(a - b, const Vec2(2, 6));
      expect(a * 2, const Vec2(6, 8));
      expect(a / 2, const Vec2(1.5, 2));
      expect(-a, const Vec2(-3, -4));
      expect(a.length, closeTo(5.0, 1e-9));
      expect(a.lengthSquared, closeTo(25.0, 1e-9));
      expect(a.normalized.length, closeTo(1.0, 1e-9));
      expect(Vec2.zero.normalized, Vec2.zero);
      expect(const Vec2(1, 0).perp, const Vec2(0, 1));
      expect(a.dot(b), closeTo(-5.0, 1e-9));
      expect(const Vec2(1, 0).cross(const Vec2(0, 1)), closeTo(1.0, 1e-9));
      expect(const Vec2(1, 0).rotate(math.pi / 2).equals(const Vec2(0, 1), 1e-9), isTrue);
      expect(Vec2.lerp(const Vec2(0, 0), const Vec2(10, 20), 0.25), const Vec2(2.5, 5.0));
    });

    test('Rect2 bounds, contains, overlaps, and inflate', () {
      final r1 = Rect2.fromPoints(const Vec2(100, 200), const Vec2(10, 20));
      expect(r1.left, 10);
      expect(r1.top, 20);
      expect(r1.right, 100);
      expect(r1.bottom, 200);
      expect(r1.width, 90);
      expect(r1.height, 180);
      expect(r1.center, const Vec2(55, 110));
      expect(r1.contains(const Vec2(55, 110)), isTrue);
      expect(r1.contains(const Vec2(5, 110)), isFalse);

      final r2 = Rect2.fromCenter(center: const Vec2(95, 100), width: 20, height: 20);
      expect(r1.overlaps(r2), isTrue);
      expect(r1.overlaps(const Rect2(200, 200, 250, 250)), isFalse);
      expect(r1.inflate(5), const Rect2(5, 15, 105, 205));
    });
  });

  group('SegmentOps', () {
    test('intersectInfiniteLines handles perpendicular and parallel lines', () {
      final inter = SegmentOps.intersectInfiniteLines(
        const Vec2(0, 0),
        const Vec2(1, 0),
        const Vec2(50, -20),
        const Vec2(0, 1),
      );
      expect(inter, isNotNull);
      expect(inter!.equals(const Vec2(50, 0), 1e-6), isTrue);

      final parallel = SegmentOps.intersectInfiniteLines(
        const Vec2(0, 0),
        const Vec2(1, 1),
        const Vec2(0, 10),
        const Vec2(2, 2),
      );
      expect(parallel, isNull);
    });

    test('projectPointOnSegment and projectTOnSegment clamp endpoints', () {
      const a = Vec2(0, 0);
      const b = Vec2(100, 0);
      expect(SegmentOps.projectPointOnSegment(const Vec2(40, 30), a, b), const Vec2(40, 0));
      expect(SegmentOps.projectPointOnSegment(const Vec2(-50, 10), a, b), a);
      expect(SegmentOps.projectPointOnSegment(const Vec2(150, 10), a, b), b);
      expect(SegmentOps.projectTOnSegment(const Vec2(25, 99), a, b), closeTo(0.25, 1e-9));
      expect(SegmentOps.projectUnclampedT(const Vec2(150, 0), a, b), closeTo(1.5, 1e-9));
      expect(SegmentOps.distanceToSegment(const Vec2(50, 12), a, b), closeTo(12.0, 1e-9));
    });

    test('segmentIntersection detects X-crossing and rejects disjoint segments', () {
      final hit = SegmentOps.segmentIntersection(
        const Vec2(0, 0),
        const Vec2(200, 200),
        const Vec2(0, 200),
        const Vec2(200, 0),
      );
      expect(hit, isNotNull);
      expect(hit!.point.equals(const Vec2(100, 100), 1e-6), isTrue);
      expect(hit.t, closeTo(0.5, 1e-6));
      expect(hit.u, closeTo(0.5, 1e-6));

      final miss = SegmentOps.segmentIntersection(
        const Vec2(0, 0),
        const Vec2(100, 0),
        const Vec2(200, -50),
        const Vec2(200, 50),
      );
      expect(miss, isNull);
    });

    test('segmentsIntersect handles collinear overlap and rect intersection', () {
      expect(
        SegmentOps.segmentsIntersect(
          const Vec2(0, 0),
          const Vec2(100, 0),
          const Vec2(50, 0),
          const Vec2(150, 0),
        ),
        isTrue,
      );
      expect(
        SegmentOps.segmentsIntersect(
          const Vec2(0, 0),
          const Vec2(100, 0),
          const Vec2(120, 0),
          const Vec2(200, 0),
        ),
        isFalse,
      );
      const rect = Rect2(100, 100, 200, 200);
      expect(SegmentOps.segmentIntersectsRect(const Vec2(50, 150), const Vec2(250, 150), rect), isTrue);
      expect(SegmentOps.segmentIntersectsRect(const Vec2(50, 50), const Vec2(250, 50), rect), isFalse);
    });
  });

  group('UnitFormatter', () {
    test('formats and parses meters and millimeters consistently', () {
      expect(UnitFormatter.formatLength(2.7, UnitFormat.millimeters), '2700 мм');
      expect(UnitFormatter.formatLength(2.7, UnitFormat.meters), '2.70 м');
      expect(UnitFormatter.formatCm(15.0, UnitFormat.millimeters), '150 мм');
      expect(UnitFormatter.formatCm(15.0, UnitFormat.meters), '0.15 м');
      expect(UnitFormatter.formatMm(300, UnitFormat.meters), '0.30 м');
      expect(UnitFormatter.parseInputToMeters('3500 мм', UnitFormat.millimeters), closeTo(3.5, 1e-9));
      expect(UnitFormatter.parseInputToMeters('3,50 м', UnitFormat.meters), closeTo(3.5, 1e-9));
    });
  });
}
