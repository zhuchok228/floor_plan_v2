import 'dart:math' as math;

/// Pure-Dart 2D vector in world coordinates (1 unit = 1 cm).
class Vec2 {
  final double x;
  final double y;

  const Vec2(this.x, this.y);

  static const Vec2 zero = Vec2(0.0, 0.0);

  double get dx => x;
  double get dy => y;

  Vec2 operator +(Vec2 other) => Vec2(x + other.x, y + other.y);
  Vec2 operator -(Vec2 other) => Vec2(x - other.x, y - other.y);
  Vec2 operator *(double s) => Vec2(x * s, y * s);
  Vec2 operator /(double s) => Vec2(x / s, y / s);
  Vec2 operator -() => Vec2(-x, -y);

  double get lengthSquared => x * x + y * y;
  double get distanceSquared => lengthSquared;

  double get length => math.sqrt(x * x + y * y);
  double get distance => length;

  /// Unit vector, or [Vec2.zero] if degenerate.
  Vec2 get normalized {
    final len = length;
    if (len < 1e-12) return Vec2.zero;
    return Vec2(x / len, y / len);
  }

  /// Left-hand perpendicular in +y-down screen/world coordinates: (-y, x).
  Vec2 get perp => Vec2(-y, x);

  double dot(Vec2 other) => x * other.x + y * other.y;
  double cross(Vec2 other) => x * other.y - y * other.x;
  double distanceTo(Vec2 other) => (this - other).length;
  double distanceSquaredTo(Vec2 other) => (this - other).lengthSquared;

  Vec2 rotate(double radians) {
    final c = math.cos(radians);
    final s = math.sin(radians);
    return Vec2(x * c - y * s, x * s + y * c);
  }

  double get angle => math.atan2(y, x);

  static Vec2 lerp(Vec2 a, Vec2 b, double t) =>
      Vec2(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t);

  bool equals(Vec2 other, [double eps = 1e-6]) =>
      (x - other.x).abs() <= eps && (y - other.y).abs() <= eps;

  List<double> toJson() => [x, y];

  factory Vec2.fromJson(List<dynamic> json) => Vec2(
        (json[0] as num).toDouble(),
        (json[1] as num).toDouble(),
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Vec2 &&
          runtimeType == other.runtimeType &&
          x == other.x &&
          y == other.y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'Vec2($x, $y)';
}

/// Pure-Dart axis-aligned rectangle in world coordinates (1 unit = 1 cm).
class Rect2 {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const Rect2(this.left, this.top, this.right, this.bottom);

  factory Rect2.fromPoints(Vec2 a, Vec2 b) => Rect2(
        math.min(a.x, b.x),
        math.min(a.y, b.y),
        math.max(a.x, b.x),
        math.max(a.y, b.y),
      );

  factory Rect2.fromCenter({
    required Vec2 center,
    required double width,
    required double height,
  }) =>
      Rect2(
        center.x - width / 2.0,
        center.y - height / 2.0,
        center.x + width / 2.0,
        center.y + height / 2.0,
      );

  factory Rect2.fromLTWH(double left, double top, double width, double height) =>
      Rect2(left, top, left + width, top + height);

  double get width => right - left;
  double get height => bottom - top;
  Vec2 get center => Vec2((left + right) / 2.0, (top + bottom) / 2.0);

  bool contains(Vec2 p) =>
      p.x >= left && p.x <= right && p.y >= top && p.y <= bottom;

  bool overlaps(Rect2 other) =>
      left < other.right &&
      right > other.left &&
      top < other.bottom &&
      bottom > other.top;

  Rect2 inflate(double delta) =>
      Rect2(left - delta, top - delta, right + delta, bottom + delta);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Rect2 &&
          runtimeType == other.runtimeType &&
          left == other.left &&
          top == other.top &&
          right == other.right &&
          bottom == other.bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() => 'Rect2($left, $top, $right, $bottom)';
}
