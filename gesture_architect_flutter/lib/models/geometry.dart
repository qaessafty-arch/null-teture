import 'dart:math' as math;

const double kEps = 1e-6;
const double kJoinTol = 1e-4; // endpoints closer than this are the same corner
const double kMinWallLength = 0.05; // 5 cm
const double kOpeningMargin = 0.05; // 5 cm from wall end or another opening

double roundTo(double v, [double step = 1e-6]) {
  if (step <= 0) return v;
  final decimals = math.max(0, (-math.log(step) / math.ln10 - 1e-9).ceil());
  final rounded = (v / step).roundToDouble() * step;
  return double.parse(rounded.toStringAsFixed(decimals));
}

double hypot(double a, double b) => math.sqrt(a * a + b * b);

class Point2D {
  final double x;
  final double y;

  const Point2D(this.x, this.y);

  Point2D copyWith({double? x, double? y}) => Point2D(x ?? this.x, y ?? this.y);

  double distanceTo(Point2D other) => hypot(other.x - x, other.y - y);

  bool isCloseTo(Point2D other, [double tol = kJoinTol]) => distanceTo(other) <= tol;

  Point2D rounded([double step = 1e-6]) => Point2D(roundTo(x, step), roundTo(y, step));

  Map<String, dynamic> toJson() => {'x': roundTo(x, 1e-4), 'y': roundTo(y, 1e-4)};

  factory Point2D.fromJson(Map<String, dynamic> json) {
    return Point2D(
      (json['x'] as num).toDouble(),
      (json['y'] as num).toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Point2D &&
          runtimeType == other.runtimeType &&
          (x - other.x).abs() <= kJoinTol &&
          (y - other.y).abs() <= kJoinTol;

  @override
  int get hashCode => Object.hash((x * 1000).round(), (y * 1000).round());

  @override
  String toString() => 'Point2D(${x.toStringAsFixed(2)}, ${y.toStringAsFixed(2)})';
}

Point2D lerpPoint(Point2D a, Point2D b, double t) =>
    Point2D(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t);

Point2D snapToGrid(Point2D p, double grid) {
  if (grid <= 0) return p;
  return Point2D(
    roundTo((p.x / grid).roundToDouble() * grid, 1e-4),
    roundTo((p.y / grid).roundToDouble() * grid, 1e-4),
  );
}

Point2D snapAngle(Point2D anchor, Point2D p, {double stepDeg = 90.0, double lengthStep = 0.0}) {
  double len = anchor.distanceTo(p);
  if (len < kEps) return anchor;
  if (lengthStep > 0) {
    len = math.max(lengthStep, (len / lengthStep).roundToDouble() * lengthStep);
  }
  final step = (stepDeg * math.pi) / 180.0;
  final angle = ((math.atan2(p.y - anchor.y, p.x - anchor.x) / step).roundToDouble()) * step;
  return Point2D(
    roundTo(anchor.x + math.cos(angle) * len, 1e-4),
    roundTo(anchor.y + math.sin(angle) * len, 1e-4),
  );
}

Point2D pointAtDistance(Point2D anchor, Point2D toward, double length) {
  final d = anchor.distanceTo(toward);
  final dir = d < kEps ? const Point2D(1, 0) : Point2D((toward.x - anchor.x) / d, (toward.y - anchor.y) / d);
  return Point2D(
    roundTo(anchor.x + dir.x * length, 1e-4),
    roundTo(anchor.y + dir.y * length, 1e-4),
  );
}

class SegmentProjection {
  final double t;
  final Point2D point;
  final double dist;
  const SegmentProjection(this.t, this.point, this.dist);
}

SegmentProjection projectOnSegment(Point2D p, Point2D a, Point2D b) {
  final dx = b.x - a.x;
  final dy = b.y - a.y;
  final len2 = dx * dx + dy * dy;
  final t = len2 < kEps ? 0.0 : ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2;
  final clampedT = t.clamp(0.0, 1.0);
  final pt = Point2D(a.x + dx * clampedT, a.y + dy * clampedT);
  return SegmentProjection(clampedT, pt, p.distanceTo(pt));
}

double crossProduct(double ax, double ay, double bx, double by) => ax * by - ay * bx;

enum SegmentRelationType { none, joint, touch, cross, overlap }

class SegmentRelation {
  final SegmentRelationType type;
  final Point2D? point;
  const SegmentRelation(this.type, [this.point]);
}

SegmentRelation segmentRelation(Point2D a, Point2D b, Point2D c, Point2D d, [double tol = kJoinTol]) {
  final rx = b.x - a.x;
  final ry = b.y - a.y;
  final sx = d.x - c.x;
  final sy = d.y - c.y;
  final denom = crossProduct(rx, ry, sx, sy);
  final qpx = c.x - a.x;
  final qpy = c.y - a.y;
  final lenR = hypot(rx, ry);
  final lenS = hypot(sx, sy);

  if (lenR < kEps || lenS < kEps) return const SegmentRelation(SegmentRelationType.none);

  if ((denom.abs() / (lenR * lenS)) < 1e-9) {
    // Parallel
    if ((crossProduct(qpx, qpy, rx, ry).abs() / lenR) > tol) {
      return const SegmentRelation(SegmentRelationType.none);
    }
    final t0 = (qpx * rx + qpy * ry) / (lenR * lenR);
    final t1 = t0 + (sx * rx + sy * ry) / (lenR * lenR);
    final lo = math.max(0.0, math.min(t0, t1));
    final hi = math.min(1.0, math.max(t0, t1));
    if ((hi - lo) * lenR > tol) {
      return const SegmentRelation(SegmentRelationType.overlap);
    }
    if ((hi - lo) >= -tol / lenR) {
      return SegmentRelation(SegmentRelationType.joint, lerpPoint(a, b, (lo + hi) / 2));
    }
    return const SegmentRelation(SegmentRelationType.none);
  }

  final t = crossProduct(qpx, qpy, sx, sy) / denom;
  final u = crossProduct(qpx, qpy, rx, ry) / denom;
  final tTol = tol / lenR;
  final uTol = tol / lenS;

  if (t < -tTol || t > 1 + tTol || u < -uTol || u > 1 + uTol) {
    return const SegmentRelation(SegmentRelationType.none);
  }

  final pt = lerpPoint(a, b, t.clamp(0.0, 1.0));
  final tEnd = t <= tTol || t >= 1 - tTol;
  final uEnd = u <= uTol || u >= 1 - uTol;

  if (tEnd && uEnd) return SegmentRelation(SegmentRelationType.joint, pt);
  if (tEnd || uEnd) return SegmentRelation(SegmentRelationType.touch, pt);
  return SegmentRelation(SegmentRelationType.cross, pt);
}

double signedArea(List<Point2D> points) {
  if (points.length < 3) return 0.0;
  double sum = 0.0;
  for (int i = 0; i < points.length; i++) {
    final p = points[i];
    final q = points[(i + 1) % points.length];
    sum += p.x * q.y - q.x * p.y;
  }
  return sum / 2.0;
}

double polygonPerimeter(List<Point2D> points) {
  double sum = 0.0;
  for (int i = 0; i < points.length; i++) {
    sum += points[i].distanceTo(points[(i + 1) % points.length]);
  }
  return sum;
}

Point2D polygonCentroid(List<Point2D> points) {
  final a = signedArea(points);
  if (a.abs() < kEps) {
    if (points.isEmpty) return const Point2D(0, 0);
    double sx = 0, sy = 0;
    for (final p in points) {
      sx += p.x;
      sy += p.y;
    }
    return Point2D(sx / points.length, sy / points.length);
  }
  double cx = 0, cy = 0;
  for (int i = 0; i < points.length; i++) {
    final p = points[i];
    final q = points[(i + 1) % points.length];
    final f = p.x * q.y - q.x * p.y;
    cx += (p.x + q.x) * f;
    cy += (p.y + q.y) * f;
  }
  return Point2D(cx / (6 * a), cy / (6 * a));
}

bool pointInPolygon(Point2D p, List<Point2D> points) {
  bool inside = false;
  for (int i = 0, j = points.length - 1; i < points.length; j = i++) {
    final a = points[i];
    final b = points[j];
    if ((a.y > p.y) != (b.y > p.y) &&
        p.x < ((b.x - a.x) * (p.y - a.y)) / (b.y - a.y) + a.x) {
      inside = !inside;
    }
  }
  return inside;
}

List<Point2D> rectCorners(double x, double y, double w, double d, double deg) {
  final rad = (deg * math.pi) / 180.0;
  final c = math.cos(rad);
  final s = math.sin(rad);
  final offsets = [
    [-w / 2, -d / 2],
    [w / 2, -d / 2],
    [w / 2, d / 2],
    [-w / 2, d / 2],
  ];
  return offsets.map((o) => Point2D(x + o[0] * c - o[1] * s, y + o[0] * s + o[1] * c)).toList();
}

bool pointInRotatedRect(Point2D p, double x, double y, double w, double d, double deg) {
  final rad = (-deg * math.pi) / 180.0;
  final c = math.cos(rad);
  final s = math.sin(rad);
  final u = (p.x - x) * c - (p.y - y) * s;
  final v = (p.x - x) * s + (p.y - y) * c;
  return u.abs() <= w / 2 && v.abs() <= d / 2;
}

class DetectedRoom {
  final String key;
  final List<Point2D> points;
  final double area;
  final double perimeter;
  final List<String> wallIds;

  const DetectedRoom({
    required this.key,
    required this.points,
    required this.area,
    required this.perimeter,
    required this.wallIds,
  });
}
