import 'package:flutter_test/flutter_test.dart';
import 'package:floor_plan/core/geometry/polygon_ops.dart';
import 'package:floor_plan/core/geometry/vec2.dart';

void main() {
  group('PolygonOps', () {
    final rect4x3 = const [
      Vec2(0, 0),
      Vec2(400, 0),
      Vec2(400, 300),
      Vec2(0, 300),
    ];

    test('areaSqM, perimeterM, signedArea2, and visualCentroid on rectangle', () {
      expect(PolygonOps.signedArea2(rect4x3), closeTo(240000.0, 1e-6));
      expect(PolygonOps.areaSqM(rect4x3), closeTo(12.0, 1e-6));
      expect(PolygonOps.perimeterM(rect4x3), closeTo(14.0, 1e-6));
      expect(PolygonOps.visualCentroid(rect4x3).equals(const Vec2(200, 150), 1e-6), isTrue);
    });

    test('areaSqMWithHoles subtracts inner columns/holes accurately', () {
      final hole = const [
        Vec2(150, 100),
        Vec2(250, 100),
        Vec2(250, 200),
        Vec2(150, 200),
      ];
      expect(PolygonOps.areaSqMWithHoles(rect4x3, [hole]), closeTo(11.0, 1e-6));
    });

    test('pointInRing and pointInPolygon handle concave L-shape, boundary, and holes', () {
      final lShape = const [
        Vec2(0, 0),
        Vec2(400, 0),
        Vec2(400, 200),
        Vec2(200, 200),
        Vec2(200, 400),
        Vec2(0, 400),
      ];
      expect(PolygonOps.pointInRing(const Vec2(100, 300), lShape), isTrue);
      expect(PolygonOps.pointInRing(const Vec2(300, 300), lShape), isFalse);
      expect(PolygonOps.pointInRing(const Vec2(200, 200), lShape, includeBoundary: true), isTrue);
      expect(PolygonOps.pointInRing(const Vec2(200, 200), lShape, includeBoundary: false), isFalse);

      final hole = const [
        Vec2(50, 50),
        Vec2(150, 50),
        Vec2(150, 150),
        Vec2(50, 150),
      ];
      expect(PolygonOps.pointInPolygon(const Vec2(100, 100), lShape, holes: [hole]), isFalse);
      expect(PolygonOps.pointInPolygon(const Vec2(300, 100), lShape, holes: [hole]), isTrue);
    });

    test('Sutherland-Hodgman clipPolygon clips rotated polygon against convex box', () {
      final subject = const [
        Vec2(-50, 150),
        Vec2(150, -50),
        Vec2(450, 150),
        Vec2(150, 350),
      ];
      final clipped = PolygonOps.clipPolygon(subject, rect4x3);
      expect(clipped.length, greaterThanOrEqualTo(4));
      final clippedArea = PolygonOps.areaSqM(clipped);
      expect(clippedArea, greaterThan(5.0));
      expect(clippedArea, lessThan(12.0));
      for (final p in clipped) {
        expect(p.x, greaterThanOrEqualTo(-1e-6));
        expect(p.x, lessThanOrEqualTo(400.0 + 1e-6));
        expect(p.y, greaterThanOrEqualTo(-1e-6));
        expect(p.y, lessThanOrEqualTo(300.0 + 1e-6));
      }
    });

    test('offsetPolygon insets rectangle by edge offsets regardless of winding', () {
      final insetCw = PolygonOps.offsetPolygon(rect4x3, [10, 10, 10, 10]);
      expect(PolygonOps.areaSqM(insetCw), closeTo(3.8 * 2.8, 1e-5));

      final ccw = rect4x3.reversed.toList();
      final insetCcw = PolygonOps.offsetPolygon(ccw, [10, 10, 10, 10]);
      expect(PolygonOps.areaSqM(insetCcw), closeTo(3.8 * 2.8, 1e-5));
    });

    test('offsetPolygon bevel-clamps acute miter spikes and falls back on collapse', () {
      final sharpTriangle = const [
        Vec2(0, 0),
        Vec2(400, 0),
        Vec2(20, 40),
      ];
      final inset = PolygonOps.offsetPolygon(sharpTriangle, [5, 5, 5]);
      expect(inset.length, greaterThanOrEqualTo(3));

      final tiny = const [Vec2(0, 0), Vec2(20, 0), Vec2(20, 20), Vec2(0, 20)];
      final collapsed = PolygonOps.offsetPolygon(tiny, [15, 15, 15, 15]);
      expect(collapsed, equals(tiny));
    });
  });
}
