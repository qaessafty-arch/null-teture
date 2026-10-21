import 'dart:math' as math;
import 'geometry.dart';
import 'entities.dart';

class RoomDetectionGraph {
  static List<DetectedRoom> detectRooms(List<Wall> walls, {double minArea = 0.01}) {
    final Map<String, _Node> nodes = {};

    String keyOf(Point2D p) => '${roundTo(p.x, 1e-4).toStringAsFixed(4)},${roundTo(p.y, 1e-4).toStringAsFixed(4)}';

    _Node getNode(Point2D p) {
      final k = keyOf(p);
      return nodes.putIfAbsent(k, () => _Node(key: k, point: p));
    }

    for (final w in walls) {
      if (w.length < kEps) continue;
      final a = getNode(w.start);
      final b = getNode(w.end);
      if (a == b) continue;

      a.outEdges.add(_Edge(
        toKey: b.key,
        angle: math.atan2(b.point.y - a.point.y, b.point.x - a.point.x),
        wallId: w.id,
      ));
      b.outEdges.add(_Edge(
        toKey: a.key,
        angle: math.atan2(a.point.y - b.point.y, a.point.x - b.point.x),
        wallId: w.id,
      ));
    }

    for (final n in nodes.values) {
      n.outEdges.sort((p, q) => p.angle.compareTo(q.angle));
    }

    final Set<String> visited = {};
    final List<DetectedRoom> rooms = [];

    for (final start in nodes.values) {
      for (final firstEdge in start.outEdges) {
        final firstId = '${start.key}>${firstEdge.toKey}>${firstEdge.wallId}';
        if (visited.contains(firstId)) continue;

        final List<Point2D> points = [];
        final List<String> wallIds = [];
        final List<String> keys = [];

        _Node current = start;
        _Edge edge = firstEdge;
        int guard = 0;

        while (guard++ < 10000) {
          final id = '${current.key}>${edge.toKey}>${edge.wallId}';
          if (visited.contains(id)) break;
          visited.add(id);

          points.add(current.point);
          keys.add(current.key);
          wallIds.add(edge.wallId);

          final toNode = nodes[edge.toKey]!;
          final back = toNode.outEdges.indexWhere(
            (e) => e.toKey == current.key && e.wallId == edge.wallId,
          );
          if (back == -1) break;

          final nextIndex = (back - 1 + toNode.outEdges.length) % toNode.outEdges.length;
          final nextEdge = toNode.outEdges[nextIndex];

          current = toNode;
          edge = nextEdge;
        }

        final area = signedArea(points);
        if (area > minArea) {
          final uniqueKeys = keys.toSet().toList()..sort();
          final uniqueWallIds = wallIds.toSet().toList();
          rooms.add(DetectedRoom(
            key: uniqueKeys.join('|'),
            points: points,
            area: area,
            perimeter: polygonPerimeter(points),
            wallIds: uniqueWallIds,
          ));
        }
      }
    }
    return rooms;
  }
}

class _Node {
  final String key;
  final Point2D point;
  final List<_Edge> outEdges = [];
  _Node({required this.key, required this.point});
}

class _Edge {
  final String toKey;
  final double angle;
  final String wallId;
  _Edge({required this.toKey, required this.angle, required this.wallId});
}

class WallAlgorithms {
  static String? validateOpening(Wall wall, Opening opening, List<Opening> others) {
    final len = wall.length;
    final a = opening.offset - opening.width / 2;
    final b = opening.offset + opening.width / 2;

    if (opening.width < 0.30 - kEps) return 'Opening width must be at least 0.30 m.';
    if (opening.height < 0.30 - kEps) return 'Opening height must be at least 0.30 m.';
    if (opening.sill < 0) return 'Sill height cannot be negative.';
    if (opening.sill + opening.height > wall.height + kEps) {
      return 'Opening top (${(opening.sill + opening.height).toStringAsFixed(2)} m) exceeds wall height (${wall.height.toStringAsFixed(2)} m).';
    }
    if (a < kOpeningMargin - kEps || b > len - kOpeningMargin + kEps) {
      return 'Opening does not fit on wall at this position.';
    }

    for (final other in others) {
      if (other.id == opening.id) continue;
      final oa = other.offset - other.width / 2;
      final ob = other.offset + other.width / 2;
      if (a < ob + kOpeningMargin - kEps && oa < b + kOpeningMargin - kEps) {
        return 'Opening overlaps another opening on this wall.';
      }
    }
    return null;
  }

  static List<({Point2D start, Point2D end})> uncoveredParts(
    Point2D a,
    Point2D b,
    List<Wall> walls, {
    double minLength = kMinWallLength,
  }) {
    final len = a.distanceTo(b);
    if (len < kEps) return [];

    final List<List<double>> covered = [];
    for (final w in walls) {
      if (segmentRelation(a, b, w.start, w.end).type != SegmentRelationType.overlap) continue;
      final t0 = projectOnSegment(w.start, a, b).t;
      final t1 = projectOnSegment(w.end, a, b).t;
      covered.add([math.min(t0, t1), math.max(t0, t1)]);
    }

    covered.sort((p, q) => p[0].compareTo(q[0]));
    final List<List<double>> parts = [];
    double cursor = 0.0;

    for (final span in covered) {
      if ((span[0] - cursor) * len >= minLength) {
        parts.add([cursor, span[0]]);
      }
      cursor = math.max(cursor, span[1]);
    }
    if ((1.0 - cursor) * len >= minLength) {
      parts.add([cursor, 1.0]);
    }

    Point2D at(double t) => Point2D(
      roundTo(a.x + (b.x - a.x) * t, 1e-4),
      roundTo(a.y + (b.y - a.y) * t, 1e-4),
    );

    return parts.map((span) => (start: at(span[0]), end: at(span[1]))).toList();
  }
}
