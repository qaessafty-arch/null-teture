import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'geometry.dart';
import 'entities.dart';
import 'algorithms.dart';

class ModelSettings {
  final double wallHeight;
  final double wallThickness;
  final String material;
  final double floorThickness;

  const ModelSettings({
    this.wallHeight = 3.0,
    this.wallThickness = 0.20,
    this.material = 'concrete',
    this.floorThickness = 0.15,
  });

  ModelSettings copyWith({
    double? wallHeight,
    double? wallThickness,
    String? material,
    double? floorThickness,
  }) {
    return ModelSettings(
      wallHeight: wallHeight ?? this.wallHeight,
      wallThickness: wallThickness ?? this.wallThickness,
      material: material ?? this.material,
      floorThickness: floorThickness ?? this.floorThickness,
    );
  }

  Map<String, dynamic> toJson() => {
    'wallHeight': wallHeight,
    'wallThickness': wallThickness,
    'material': material,
    'floorThickness': floorThickness,
  };

  factory ModelSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ModelSettings();
    return ModelSettings(
      wallHeight: (json['wallHeight'] as num?)?.toDouble() ?? 3.0,
      wallThickness: (json['wallThickness'] as num?)?.toDouble() ?? 0.20,
      material: (json['material'] as String?) ?? 'concrete',
      floorThickness: (json['floorThickness'] as num?)?.toDouble() ?? 0.15,
    );
  }
}

class ArchitecturalModel extends ChangeNotifier {
  final Map<String, Wall> _walls = {};
  final Map<String, Opening> _openings = {};
  final Map<String, Furniture> _furniture = {};
  final Map<String, Staircase> _staircases = {};
  final Map<String, String> _roomNames = {};
  List<RoomModel> _rooms = [];
  ModelSettings _settings = const ModelSettings();
  int _nextId = 1;

  ArchitecturalModel();

  // Getters
  Map<String, Wall> get walls => Map.unmodifiable(_walls);
  Map<String, Opening> get openings => Map.unmodifiable(_openings);
  Map<String, Furniture> get furniture => Map.unmodifiable(_furniture);
  Map<String, Staircase> get staircases => Map.unmodifiable(_staircases);
  Map<String, String> get roomNames => Map.unmodifiable(_roomNames);
  List<RoomModel> get rooms => List.unmodifiable(_rooms);
  ModelSettings get settings => _settings;

  List<Wall> get wallList => _walls.values.toList();
  List<Opening> get openingList => _openings.values.toList();
  List<Furniture> get furnitureList => _furniture.values.toList();
  List<Staircase> get staircaseList => _staircases.values.toList();

  Wall? getWall(String id) => _walls[id];
  Opening? getOpening(String id) => _openings[id];
  Furniture? getFurnitureItem(String id) => _furniture[id];
  Staircase? getStaircase(String id) => _staircases[id];
  RoomModel? getRoom(String id) => _rooms.where((r) => r.id == id).firstOrNull;

  final List<FloorLevel> _floors = [
    const FloorLevel(level: 0, name: 'Ground Floor', elevation: 0.0),
    const FloorLevel(level: 1, name: 'First Floor', elevation: 3.0),
  ];

  List<FloorLevel> get floors => List.unmodifiable(_floors);

  void addFloor() {
    final nextLevel = _floors.isEmpty ? 0 : (_floors.map((f) => f.level).reduce(math.max) + 1);
    final prevElev = _floors.isEmpty ? 0.0 : _floors.map((f) => f.elevation).reduce(math.max);
    final name = nextLevel == 0 ? 'Ground Floor' : (nextLevel == 1 ? 'First Floor' : 'Floor $nextLevel');
    _floors.add(FloorLevel(level: nextLevel, name: name, elevation: prevElev + 3.0));
    notifyListeners();
  }

  void removeFloor(int level) {
    if (level == 0 && _floors.length <= 1) return;
    _floors.removeWhere((f) => f.level == level);
    _walls.removeWhere((_, w) => w.floor == level);
    _openings.removeWhere((_, o) => o.floor == level);
    _furniture.removeWhere((_, f) => f.floor == level);
    _staircases.removeWhere((_, s) => s.startFloor == level || s.endFloor == level);
    _notify('remove-floor');
  }

  List<Opening> openingsOf(String wallId) =>
      _openings.values.where((o) => o.wallId == wallId).toList();

  String _newId(String prefix) => '$prefix-${_nextId++}';

  void _deriveRooms() {
    final List<RoomModel> allRooms = [];
    final floorLevels = _walls.values.map((w) => w.floor).toSet();
    if (floorLevels.isEmpty) floorLevels.add(0);

    int rId = 1;
    for (final fl in floorLevels) {
      final floorWalls = _walls.values.where((w) => w.floor == fl).toList();
      final detected = RoomDetectionGraph.detectRooms(floorWalls);
      for (final dr in detected) {
        final id = 'room-$rId';
        rId++;
        final name = _roomNames[dr.key] ?? 'Room $rId';
        allRooms.add(RoomModel(
          id: id,
          key: dr.key,
          name: name,
          points: dr.points,
          area: dr.area,
          perimeter: dr.perimeter,
          wallIds: dr.wallIds,
          floor: fl,
        ));
      }
    }
    _rooms = allRooms;
  }

  void _notify(String reason) {
    _deriveRooms();
    notifyListeners();
  }

  // Transaction support
  String snapshot() {
    return jsonEncode({
      'settings': _settings.toJson(),
      'nextId': _nextId,
      'walls': _walls.values.map((w) => w.toJson()).toList(),
      'openings': _openings.values.map((o) => o.toJson()).toList(),
      'furniture': _furniture.values.map((f) => f.toJson()).toList(),
      'staircases': _staircases.values.map((s) => s.toJson()).toList(),
      'roomNames': _roomNames,
    });
  }

  void restore(String snapshotText, {bool silent = false}) {
    final Map<String, dynamic> data = jsonDecode(snapshotText) as Map<String, dynamic>;
    _settings = ModelSettings.fromJson(data['settings'] as Map<String, dynamic>?);
    _nextId = (data['nextId'] as num?)?.toInt() ?? 1;

    _walls.clear();
    for (final item in (data['walls'] as List)) {
      final w = Wall.fromJson(item as Map<String, dynamic>);
      _walls[w.id] = w;
    }

    _openings.clear();
    for (final item in (data['openings'] as List? ?? [])) {
      final o = Opening.fromJson(item as Map<String, dynamic>);
      _openings[o.id] = o;
    }

    _furniture.clear();
    for (final item in (data['furniture'] as List? ?? [])) {
      final f = Furniture.fromJson(item as Map<String, dynamic>);
      _furniture[f.id] = f;
    }

    _staircases.clear();
    for (final item in (data['staircases'] as List? ?? [])) {
      final s = Staircase.fromJson(item as Map<String, dynamic>);
      _staircases[s.id] = s;
    }

    _roomNames.clear();
    if (data['roomNames'] != null) {
      final rn = data['roomNames'] as Map<String, dynamic>;
      for (final e in rn.entries) {
        _roomNames[e.key] = e.value.toString();
      }
    }

    if (!silent) {
      _notify('restore');
    } else {
      _deriveRooms();
    }
  }

  ({bool ok, String? error, String? id}) _transaction(
    String label,
    ({bool ok, String? error, String? id}) Function() fn,
  ) {
    final backup = snapshot();
    final res = fn();
    if (!res.ok) {
      restore(backup, silent: true);
      return res;
    }
    final geomErr = _validateGeometry();
    if (geomErr != null) {
      restore(backup, silent: true);
      return (ok: false, error: geomErr, id: null);
    }
    _notify(label);
    return res;
  }

  String? _validateGeometry() {
    final walls = wallList;
    for (int i = 0; i < walls.length; i++) {
      final a = walls[i];
      if (a.length < kMinWallLength) return 'Wall ${a.id} is too short (< 0.05 m).';
      for (int j = i + 1; j < walls.length; j++) {
        final b = walls[j];
        final rel = segmentRelation(a.start, a.end, b.start, b.end);
        if (rel.type == SegmentRelationType.cross) {
          return 'Walls cannot cross through each other without a junction.';
        }
        if (rel.type == SegmentRelationType.overlap) {
          return 'Walls cannot overlap along the same line.';
        }
      }
    }
    return null;
  }

  // --- WALL OPERATIONS ---

  ({bool ok, String? error, List<String> ids}) _splitWallInternal(String id, Point2D p) {
    final w = _walls[id];
    if (w == null) return (ok: false, error: 'Wall not found', ids: []);

    final len = w.length;
    final at = projectOnSegment(p, w.start, w.end).t * len;
    final opList = openingsOf(id);
    for (final o in opList) {
      if ((o.offset - at).abs() < o.width / 2 + 0.05) {
        return (ok: false, error: 'Cannot join here: an opening is in the way.', ids: []);
      }
    }

    final secondId = _newId('wall');
    final second = Wall(
      id: secondId,
      start: p.rounded(),
      end: w.end,
      thickness: w.thickness,
      height: w.height,
      material: w.material,
      locked: w.locked,
    );

    _walls[id] = w.copyWith(end: p.rounded());
    _walls[secondId] = second;

    for (final o in opList) {
      if (o.offset > at) {
        _openings[o.id] = o.copyWith(wallId: secondId, offset: roundTo(o.offset - at, 1e-4));
      }
    }

    return (ok: true, error: null, ids: [id, secondId]);
  }

  ({bool ok, String? error, String? id}) addWall({
    required Point2D start,
    required Point2D end,
    double? thickness,
    double? height,
    String? material,
    int floor = 0,
  }) {
    return _transaction('add-wall', () {
      if (start.isCloseTo(end, kMinWallLength)) {
        return (ok: false, error: 'Wall is too short (< 0.05 m).', id: null);
      }

      final wallId = _newId('wall');
      final wall = Wall(
        id: wallId,
        start: start.rounded(),
        end: end.rounded(),
        thickness: thickness ?? _settings.wallThickness,
        height: height ?? _settings.wallHeight,
        material: material ?? _settings.material,
        floor: floor,
      );

      // T-junctions: check if endpoints of new wall split existing walls
      for (final p in [wall.start, wall.end]) {
        for (final other in wallList) {
          if (p.isCloseTo(other.start) || p.isCloseTo(other.end)) continue;
          final pr = projectOnSegment(p, other.start, other.end);
          if (pr.dist <= kJoinTol && pr.t > 0.001 && pr.t < 0.999) {
            final splitRes = _splitWallInternal(other.id, p);
            if (!splitRes.ok) return (ok: false, error: splitRes.error, id: null);
          }
        }
      }

      _walls[wallId] = wall;

      // Existing corners lying on the new wall split the new wall
      final corners = <Point2D>[];
      for (final other in wallList) {
        if (other.id == wallId) continue;
        corners.add(other.start);
        corners.add(other.end);
      }

      for (final c in corners) {
        final currentWall = _walls[wallId];
        if (currentWall == null) break;
        if (c.isCloseTo(currentWall.start) || c.isCloseTo(currentWall.end)) continue;
        final pr = projectOnSegment(c, currentWall.start, currentWall.end);
        if (pr.dist <= kJoinTol && pr.t > 0.001 && pr.t < 0.999) {
          _splitWallInternal(wallId, c);
        }
      }

      return (ok: true, error: null, id: wallId);
    });
  }

  ({bool ok, String? error, String? id}) removeWall(String id) {
    return _transaction('remove-wall', () {
      final wall = _walls[id];
      if (wall == null) return (ok: false, error: 'Wall not found.', id: null);
      if (wall.locked) return (ok: false, error: 'Cannot remove locked wall.', id: null);

      _walls.remove(id);
      _openings.removeWhere((_, o) => o.wallId == id);
      return (ok: true, error: null, id: id);
    });
  }

  ({bool ok, String? error, String? id}) moveWall(String id, double dx, double dy) {
    return _transaction('move-wall', () {
      final wall = _walls[id];
      if (wall == null) return (ok: false, error: 'Wall not found.', id: null);
      if (wall.locked) return (ok: false, error: 'Wall is locked.', id: null);

      final oldStart = wall.start;
      final oldEnd = wall.end;
      final newStart = Point2D(wall.start.x + dx, wall.start.y + dy).rounded();
      final newEnd = Point2D(wall.end.x + dx, wall.end.y + dy).rounded();

      _walls[id] = wall.copyWith(start: newStart, end: newEnd);

      for (final other in _walls.values) {
        if (other.id == id || other.locked) continue;
        Point2D? s = other.start;
        Point2D? e = other.end;
        if (s.isCloseTo(oldStart)) s = newStart;
        if (s.isCloseTo(oldEnd)) s = newEnd;
        if (e.isCloseTo(oldStart)) e = newStart;
        if (e.isCloseTo(oldEnd)) e = newEnd;
        if (s != other.start || e != other.end) {
          _walls[other.id] = other.copyWith(start: s, end: e);
        }
      }
      return (ok: true, error: null, id: id);
    });
  }

  ({bool ok, String? error, String? id}) moveEndpoint(String id, String which, Point2D newPoint) {
    return _transaction('move-endpoint', () {
      final wall = _walls[id];
      if (wall == null) return (ok: false, error: 'Wall not found.', id: null);
      if (wall.locked) return (ok: false, error: 'Wall is locked.', id: null);

      final rounded = newPoint.rounded();
      final oldPt = which == 'start' ? wall.start : wall.end;

      _walls[id] = which == 'start' ? wall.copyWith(start: rounded) : wall.copyWith(end: rounded);

      for (final other in _walls.values) {
        if (other.id == id || other.locked) continue;
        if (other.start.isCloseTo(oldPt)) {
          _walls[other.id] = other.copyWith(start: rounded);
        }
        if (other.end.isCloseTo(oldPt)) {
          _walls[other.id] = other.copyWith(end: rounded);
        }
      }
      return (ok: true, error: null, id: id);
    });
  }

  ({bool ok, String? error, String? id}) rotateWall(String id, double deg) {
    return _transaction('rotate-wall', () {
      final wall = _walls[id];
      if (wall == null) return (ok: false, error: 'Wall not found.', id: null);
      if (wall.locked) return (ok: false, error: 'Wall is locked.', id: null);

      final mid = wall.midpoint;
      final rad = (deg * math.pi) / 180.0;
      final c = math.cos(rad);
      final s = math.sin(rad);

      Point2D rot(Point2D p) {
        final rx = p.x - mid.x;
        final ry = p.y - mid.y;
        return Point2D(mid.x + rx * c - ry * s, mid.y + rx * s + ry * c).rounded();
      }

      _walls[id] = wall.copyWith(start: rot(wall.start), end: rot(wall.end));
      return (ok: true, error: null, id: id);
    });
  }

  ({bool ok, String? error, String? id}) scaleWall(String id, double factor) {
    return _transaction('scale-wall', () {
      final wall = _walls[id];
      if (wall == null) return (ok: false, error: 'Wall not found.', id: null);
      if (wall.locked) return (ok: false, error: 'Wall is locked.', id: null);

      final mid = wall.midpoint;
      Point2D sc(Point2D p) {
        return Point2D(mid.x + (p.x - mid.x) * factor, mid.y + (p.y - mid.y) * factor).rounded();
      }

      final newStart = sc(wall.start);
      final newEnd = sc(wall.end);
      if (newStart.distanceTo(newEnd) < kMinWallLength) {
        return (ok: false, error: 'Wall would be too short.', id: null);
      }

      _walls[id] = wall.copyWith(start: newStart, end: newEnd);
      return (ok: true, error: null, id: id);
    });
  }

  ({bool ok, String? error, String? id}) splitWall(String id) {
    return _transaction('split-wall', () {
      final wall = _walls[id];
      if (wall == null) return (ok: false, error: 'Wall not found.', id: null);
      if (wall.locked) return (ok: false, error: 'Wall is locked.', id: null);

      final mid = wall.midpoint.rounded();
      final res = _splitWallInternal(id, mid);
      if (!res.ok) return (ok: false, error: res.error, id: null);
      return (ok: true, error: null, id: res.ids.first);
    });
  }

  // --- ROOM TOOL ---

  ({bool ok, String? error, String? id}) addRoom(Point2D a, Point2D b, {int floor = 0}) {
    return _transaction('add-room', () {
      final x0 = math.min(a.x, b.x);
      final x1 = math.max(a.x, b.x);
      final y0 = math.min(a.y, b.y);
      final y1 = math.max(a.y, b.y);

      if (x1 - x0 < 0.50 || y1 - y0 < 0.50) {
        return (ok: false, error: 'A room must be at least 0.50 × 0.50 m.', id: null);
      }

      final corners = [
        Point2D(x0, y0),
        Point2D(x1, y0),
        Point2D(x1, y1),
        Point2D(x0, y1),
      ];

      for (int i = 0; i < 4; i++) {
        final c1 = corners[i];
        final c2 = corners[(i + 1) % 4];
        final uncovered = WallAlgorithms.uncoveredParts(c1, c2, wallList);
        for (final seg in uncovered) {
          addWall(
            start: seg.start,
            end: seg.end,
            thickness: _settings.wallThickness,
            height: _settings.wallHeight,
            material: _settings.material,
            floor: floor,
          );
        }
      }
      return (ok: true, error: null, id: null);
    });
  }

  // --- OPENING OPERATIONS ---

  ({bool ok, String? error, String? id}) addOpening({
    required String type,
    required String wallId,
    required double offset,
    double? width,
    double? height,
    double? sill,
    String hinge = 'left',
    String swing = 'in',
  }) {
    return _transaction('add-opening', () {
      final def = kOpeningDefaults[type];
      if (def == null) return (ok: false, error: 'Unknown opening type.', id: null);
      final wall = _walls[wallId];
      if (wall == null) return (ok: false, error: 'Wall not found.', id: null);

      final id = _newId(type);
      final op = Opening(
        id: id,
        type: type,
        wallId: wallId,
        offset: roundTo(offset, 1e-4),
        width: width ?? def.width,
        height: height ?? def.height,
        sill: sill ?? def.sill,
        hinge: hinge,
        swing: swing,
        floor: wall.floor,
      );

      final err = WallAlgorithms.validateOpening(wall, op, openingsOf(wallId));
      if (err != null) return (ok: false, error: err, id: null);

      _openings[id] = op;
      return (ok: true, error: null, id: id);
    });
  }

  ({bool ok, String? error, String? id}) removeOpening(String id) {
    return _transaction('remove-opening', () {
      final op = _openings[id];
      if (op == null) return (ok: false, error: 'Opening not found.', id: null);
      if (op.locked) return (ok: false, error: 'Opening is locked.', id: null);
      _openings.remove(id);
      return (ok: true, error: null, id: id);
    });
  }

  ({bool ok, String? error, String? id}) updateOpening(
    String id, {
    double? offset,
    double? width,
    double? height,
    double? sill,
    String? hinge,
    String? swing,
  }) {
    return _transaction('update-opening', () {
      final op = _openings[id];
      if (op == null) return (ok: false, error: 'Opening not found.', id: null);
      if (op.locked) return (ok: false, error: 'Opening is locked.', id: null);
      final wall = _walls[op.wallId];
      if (wall == null) return (ok: false, error: 'Wall not found.', id: null);

      final updated = op.copyWith(
        offset: offset,
        width: width,
        height: height,
        sill: sill,
        hinge: hinge,
        swing: swing,
      );

      final err = WallAlgorithms.validateOpening(wall, updated, openingsOf(op.wallId));
      if (err != null) return (ok: false, error: err, id: null);

      _openings[id] = updated;
      return (ok: true, error: null, id: id);
    });
  }

  // --- FURNITURE OPERATIONS ---

  ({bool ok, String? error, String? id}) addFurniture({
    required String type,
    required double x,
    required double y,
    double rotation = 0.0,
    double? w,
    double? d,
    double? h,
    int floor = 0,
  }) {
    return _transaction('add-furniture', () {
      final def = kFurnitureDefs[type];
      if (def == null) return (ok: false, error: 'Unknown furniture type.', id: null);

      final id = _newId('furniture');
      final f = Furniture(
        id: id,
        type: type,
        x: roundTo(x, 1e-4),
        y: roundTo(y, 1e-4),
        w: w ?? def.width,
        d: d ?? def.depth,
        h: h ?? def.height,
        rotation: rotation,
        floor: floor,
      );
      _furniture[id] = f;
      return (ok: true, error: null, id: id);
    });
  }

  ({bool ok, String? error, String? id}) moveFurniture(String id, double dx, double dy) {
    return _transaction('move-furniture', () {
      final f = _furniture[id];
      if (f == null) return (ok: false, error: 'Furniture not found.', id: null);
      if (f.locked) return (ok: false, error: 'Furniture is locked.', id: null);

      _furniture[id] = f.copyWith(
        x: roundTo(f.x + dx, 1e-4),
        y: roundTo(f.y + dy, 1e-4),
      );
      return (ok: true, error: null, id: id);
    });
  }

  ({bool ok, String? error, String? id}) rotateFurniture(String id, double deg) {
    return _transaction('rotate-furniture', () {
      final f = _furniture[id];
      if (f == null) return (ok: false, error: 'Furniture not found.', id: null);
      if (f.locked) return (ok: false, error: 'Furniture is locked.', id: null);

      final newRot = (f.rotation + deg) % 360;
      _furniture[id] = f.copyWith(rotation: newRot < 0 ? newRot + 360 : newRot);
      return (ok: true, error: null, id: id);
    });
  }

  ({bool ok, String? error, String? id}) removeFurniture(String id) {
    return _transaction('remove-furniture', () {
      final f = _furniture[id];
      if (f == null) return (ok: false, error: 'Furniture not found.', id: null);
      if (f.locked) return (ok: false, error: 'Furniture is locked.', id: null);
      _furniture.remove(id);
      return (ok: true, error: null, id: id);
    });
  }

  // --- STAIRCASE OPERATIONS ---

  ({bool ok, String? error, String? id}) addStaircase({
    required double x,
    required double y,
    int startFloor = 0,
    int endFloor = 1,
    double width = 1.2,
    double length = 3.2,
    double rotation = 0.0,
    int stepCount = 14,
  }) {
    return _transaction('add-staircase', () {
      final id = _newId('stair');
      final s = Staircase(
        id: id,
        startFloor: startFloor,
        endFloor: endFloor,
        x: roundTo(x, 1e-4),
        y: roundTo(y, 1e-4),
        width: roundTo(width, 1e-4),
        length: roundTo(length, 1e-4),
        rotation: rotation,
        stepCount: stepCount,
      );
      _staircases[id] = s;
      return (ok: true, error: null, id: id);
    });
  }

  ({bool ok, String? error, String? id}) removeStaircase(String id) {
    return _transaction('remove-staircase', () {
      final s = _staircases[id];
      if (s == null) return (ok: false, error: 'Staircase not found.', id: null);
      if (s.locked) return (ok: false, error: 'Staircase is locked.', id: null);
      _staircases.remove(id);
      return (ok: true, error: null, id: id);
    });
  }

  // --- LOCK / UNLOCK ---

  void toggleLock(String kind, String id) {
    if (kind == 'wall') {
      final w = _walls[id];
      if (w != null) _walls[id] = w.copyWith(locked: !w.locked);
    } else if (kind == 'opening') {
      final o = _openings[id];
      if (o != null) _openings[id] = o.copyWith(locked: !o.locked);
    } else if (kind == 'furniture') {
      final f = _furniture[id];
      if (f != null) _furniture[id] = f.copyWith(locked: !f.locked);
    } else if (kind == 'staircase') {
      final s = _staircases[id];
      if (s != null) _staircases[id] = s.copyWith(locked: !s.locked);
    }
    _notify('lock');
  }

  void lockAllWalls(bool lock) {
    for (final id in _walls.keys) {
      _walls[id] = _walls[id]!.copyWith(locked: lock);
    }
    _notify('lock-all');
  }

  // --- CLEAR & SAMPLE ---

  void clear() {
    _walls.clear();
    _openings.clear();
    _furniture.clear();
    _staircases.clear();
    _roomNames.clear();
    _rooms.clear();
    _nextId = 1;
    _notify('clear');
  }

  void loadSample() {
    clear();
    final pts = [
      const Point2D(0, 0),
      const Point2D(7, 0),
      const Point2D(7, 5),
      const Point2D(0, 5),
    ];
    for (int i = 0; i < 4; i++) {
      addWall(start: pts[i], end: pts[(i + 1) % 4]);
    }

    addWall(
      start: const Point2D(4, 0),
      end: const Point2D(4, 5),
      thickness: 0.12,
      material: 'plaster',
    );

    Wall? wallAt(double x, double y) => _walls.values.where(
          (w) => (w.midpoint.x - x).abs() < 1e-4 && (w.midpoint.y - y).abs() < 1e-4,
        ).firstOrNull;

    final south = wallAt(2.0, 5.0);
    if (south != null) addOpening(type: 'door', wallId: south.id, offset: 1.2);

    final divider = wallAt(4.0, 2.5);
    if (divider != null) addOpening(type: 'door', wallId: divider.id, offset: 3.4);

    final northLeft = wallAt(2.0, 0.0);
    if (northLeft != null) addOpening(type: 'window', wallId: northLeft.id, offset: 2.0, width: 1.6);

    final northRight = wallAt(5.5, 0.0);
    if (northRight != null) addOpening(type: 'window', wallId: northRight.id, offset: 1.5);

    final east = wallAt(7.0, 2.5);
    if (east != null) addOpening(type: 'window', wallId: east.id, offset: 2.5);

    addFurniture(type: 'sofa', x: 2.0, y: 4.2);
    addFurniture(type: 'table', x: 2.0, y: 1.8);
    addFurniture(type: 'chair', x: 1.4, y: 1.05, rotation: 180);
    addFurniture(type: 'chair', x: 2.6, y: 2.55);
    addFurniture(type: 'bed', x: 5.5, y: 1.3);
    addFurniture(type: 'wardrobe', x: 5.5, y: 4.55);

    _notify('sample');
  }

  Map<String, dynamic> toMap() => {
    'format': 'gesture-architect',
    'version': 1,
    'settings': _settings.toJson(),
    'nextId': _nextId,
    'walls': _walls.values.map((w) => w.toJson()).toList(),
    'openings': _openings.values.map((o) => o.toJson()).toList(),
    'furniture': _furniture.values.map((f) => f.toJson()).toList(),
    'staircases': _staircases.values.map((s) => s.toJson()).toList(),
    'rooms': _rooms.map((r) => {'key': r.key, 'name': r.name, 'area': r.area}).toList(),
  };

  void loadFromMap(Map<String, dynamic> map) {
    clear();
    _settings = ModelSettings.fromJson(map['settings'] as Map<String, dynamic>?);
    _nextId = (map['nextId'] as num?)?.toInt() ?? 1;

    for (final w in (map['walls'] as List? ?? [])) {
      final wall = Wall.fromJson(w as Map<String, dynamic>);
      _walls[wall.id] = wall;
    }
    for (final o in (map['openings'] as List? ?? [])) {
      final opening = Opening.fromJson(o as Map<String, dynamic>);
      _openings[opening.id] = opening;
    }
    for (final f in (map['furniture'] as List? ?? [])) {
      final furniture = Furniture.fromJson(f as Map<String, dynamic>);
      _furniture[furniture.id] = furniture;
    }
    for (final s in (map['staircases'] as List? ?? [])) {
      final stair = Staircase.fromJson(s as Map<String, dynamic>);
      _staircases[stair.id] = stair;
    }

    _notify('load');
  }
}
