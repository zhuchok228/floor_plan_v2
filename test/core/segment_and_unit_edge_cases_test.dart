import 'package:floor_plan/core/errors/cad_exceptions.dart';
import 'package:floor_plan/core/geometry/polygon_ops.dart';
import 'package:floor_plan/core/geometry/segment_ops.dart';
import 'package:floor_plan/core/geometry/vec2.dart';
import 'package:floor_plan/core/units/unit_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SegmentOps & Vec2 edge cases', () {
    test('Vec2 normalized on zero vector returns zero without NaN', () {
      final n = Vec2.zero.normalized;
      expect(n, equals(Vec2.zero));
      expect(n.x.isNaN, isFalse);
      expect(n.y.isNaN, isFalse);
    });

    test('Vec2 lerp interpolates endpoints and beyond', () {
      expect(Vec2.lerp(const Vec2(0, 0), const Vec2(100, 200), 0.25), equals(const Vec2(25, 50)));
      expect(Vec2.lerp(const Vec2(0, 0), const Vec2(100, 200), 0.0), equals(Vec2.zero));
      expect(Vec2.lerp(const Vec2(0, 0), const Vec2(100, 200), 1.0), equals(const Vec2(100, 200)));
    });

    test('projectUnclampedT allows projections outside [0, 1]', () {
      final tNeg = SegmentOps.projectUnclampedT(const Vec2(-50, 0), const Vec2(0, 0), const Vec2(100, 0));
      final tOver = SegmentOps.projectUnclampedT(const Vec2(150, 10), const Vec2(0, 0), const Vec2(100, 0));
      expect(tNeg, closeTo(-0.5, 1e-6));
      expect(tOver, closeTo(1.5, 1e-6));
    });

    test('projectTOnSegment handles zero-length degenerate segment safely', () {
      final t = SegmentOps.projectTOnSegment(const Vec2(10, 20), const Vec2(5, 5), const Vec2(5, 5));
      expect(t, 0.0);
    });

    test('distanceToSegment computes exact perpendicular and endpoint distances', () {
      expect(SegmentOps.distanceToSegment(const Vec2(50, 30), Vec2.zero, const Vec2(100, 0)), closeTo(30.0, 1e-6));
      expect(SegmentOps.distanceToSegment(const Vec2(130, 40), Vec2.zero, const Vec2(100, 0)), closeTo(50.0, 1e-6));
    });

    test('segmentIntersection returns exact t and u parameters at crossing and endpoint touch', () {
      final hit = SegmentOps.segmentIntersection(
        Vec2.zero,
        const Vec2(100, 0),
        const Vec2(100, 0),
        const Vec2(100, 100),
      );
      expect(hit, isNotNull);
      expect(hit!.t, closeTo(1.0, 1e-6));
      expect(hit.u, closeTo(0.0, 1e-6));
      expect(hit.point, equals(const Vec2(100, 0)));
    });

    test('segmentIntersectsRect detects diagonal crossing, contained segment, and exterior miss', () {
      const rect = Rect2(10, 10, 50, 50);
      expect(SegmentOps.segmentIntersectsRect(Vec2.zero, const Vec2(60, 60), rect), isTrue);
      expect(SegmentOps.segmentIntersectsRect(const Vec2(20, 20), const Vec2(30, 30), rect), isTrue);
      expect(SegmentOps.segmentIntersectsRect(Vec2.zero, const Vec2(5, 60), rect), isFalse);
    });

    test('Rect2.fromPoints orders inverted corners cleanly', () {
      final r = Rect2.fromPoints(const Vec2(100, 80), const Vec2(20, 10));
      expect(r.left, 20);
      expect(r.top, 10);
      expect(r.right, 100);
      expect(r.bottom, 80);
      expect(r.width, 80);
      expect(r.height, 70);
    });
  });

  group('PolygonOps & UnitFormatter edge cases', () {
    test('PolygonOps perimeterM returns 0 for < 2 vertices and exact perimeter for triangle', () {
      expect(PolygonOps.perimeterM(const [Vec2(0, 0)]), 0.0);
      // 3-4-5 m right triangle -> perimeter = 12.0 m
      expect(
        PolygonOps.perimeterM(const [Vec2(0, 0), Vec2(300, 0), Vec2(0, 400)]),
        closeTo(12.0, 1e-6),
      );
    });

    test('PolygonOps signedArea2 flips sign between CCW and CW polygons', () {
      const cw = [Vec2(0, 0), Vec2(100, 0), Vec2(100, 100), Vec2(0, 100)];
      final ccw = cw.reversed.toList();
      expect(PolygonOps.signedArea2(cw), greaterThan(0));
      expect(PolygonOps.signedArea2(ccw), lessThan(0));
    });

    test('PolygonOps visualCentroid stays inside L-shaped concave polygon', () {
      const lPoly = [
        Vec2(0, 0),
        Vec2(200, 0),
        Vec2(200, 100),
        Vec2(100, 100),
        Vec2(100, 200),
        Vec2(0, 200),
      ];
      final c = PolygonOps.visualCentroid(lPoly);
      expect(PolygonOps.pointInRing(c, lPoly), isTrue);
    });

    test('UnitFormatter converts cm/m/mm and parses user comma/dot input', () {
      expect(UnitFormatter.formatLength(2.5, UnitFormat.meters), '2.50 м');
      expect(UnitFormatter.formatLength(2.5, UnitFormat.millimeters), '2500 мм');
      expect(UnitFormatter.formatCm(250.0, UnitFormat.meters), '2.50 м');
      expect(UnitFormatter.formatCm(250.0, UnitFormat.millimeters), '2500 мм');
      expect(UnitFormatter.parseInputToMeters('2,75 м', UnitFormat.meters), closeTo(2.75, 1e-6));
      expect(UnitFormatter.parseInputToMeters('2750 мм', UnitFormat.millimeters), closeTo(2.75, 1e-6));
      expect(UnitFormatter.parseInputToMeters('not-a-num', UnitFormat.meters), 0.0);
    });

    test('UnitFormatter formatMm formats mm in both meters and millimeters modes', () {
      expect(UnitFormatter.formatMm(15.0, UnitFormat.millimeters), '15 мм');
      expect(UnitFormatter.formatMm(1500.0, UnitFormat.meters), '1.50 м');
      expect(UnitFormatter.formatMm(1500.0, UnitFormat.meters, includeUnit: false), '1.50');
    });

    test('CadException hierarchy exposes readable toString messages', () {
      const invalid = InvalidGeometryException('Degenerate polygon');
      const unsupported = UnsupportedSchemaVersionException(9, 6);
      const corrupt = ProjectSerializationException('Malformed JSON');
      expect(invalid.toString(), contains('InvalidGeometryException'));
      expect(unsupported.foundVersion, 9);
      expect(unsupported.maxSupportedVersion, 6);
      expect(unsupported.toString(), contains('version: 9'));
      expect(corrupt.toString(), contains('Malformed JSON'));
    });
  });
}
