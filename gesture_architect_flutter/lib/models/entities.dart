import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'geometry.dart';

enum HouseStyle {
  modern,
  brutalism,
  cartoon,
  industrial,
  scandinavian,
  blueprint,
}

enum CeilingMode {
  open, // No ceiling (easy bird's-eye interior inspection)
  flat, // Solid architectural ceiling / floor slab
  glass, // Translucent glass ceiling with skylights
}

class HouseStyleTheme {
  final HouseStyle style;
  final String label;
  final String description;
  final Color canvasBackground;
  final Color minorGridColor;
  final Color majorGridColor;
  final Color wallFill;
  final Color wallOutline;
  final Color roomFill;
  final Color slab3DColor;
  final Color wall3DColor;
  final Color glassColor;
  final Color ceilingColor;
  final Color furnitureAccent;
  final double wallStrokeWidth;
  final bool isCartoon;

  const HouseStyleTheme({
    required this.style,
    required this.label,
    required this.description,
    required this.canvasBackground,
    required this.minorGridColor,
    required this.majorGridColor,
    required this.wallFill,
    required this.wallOutline,
    required this.roomFill,
    required this.slab3DColor,
    required this.wall3DColor,
    required this.glassColor,
    required this.ceilingColor,
    required this.furnitureAccent,
    this.wallStrokeWidth = 1.0,
    this.isCartoon = false,
  });
}

const Map<HouseStyle, HouseStyleTheme> kHouseStyles = {
  HouseStyle.modern: HouseStyleTheme(
    style: HouseStyle.modern,
    label: 'Modern Contemporary',
    description: 'Sleek white & plaster walls, floor-to-ceiling glass, floating slabs and warm minimal accents.',
    canvasBackground: Color(0xFFF7F6F2),
    minorGridColor: Color(0xFFE2DFD6),
    majorGridColor: Color(0xFFD0CCC0),
    wallFill: Color(0xFF22252A),
    wallOutline: Color(0xFF141619),
    roomFill: Color(0xFFE6EFE9),
    slab3DColor: Color(0xFF2E323A),
    wall3DColor: Color(0xFFDCDFE3),
    glassColor: Color(0x6680D8FF),
    ceilingColor: Color(0xFFE8EBEF),
    furnitureAccent: Color(0xFF0047FF),
  ),
  HouseStyle.brutalism: HouseStyleTheme(
    style: HouseStyle.brutalism,
    label: 'Raw Brutalism',
    description: 'Monolithic raw board-marked concrete, heavy fortress-like structural geometry and stone slabs.',
    canvasBackground: Color(0xFFE8E5DF),
    minorGridColor: Color(0xFFD2CEC4),
    majorGridColor: Color(0xFFB8B3A8),
    wallFill: Color(0xFF383531),
    wallOutline: Color(0xFF1C1A18),
    roomFill: Color(0xFFDCD8D0),
    slab3DColor: Color(0xFF1F1E1C),
    wall3DColor: Color(0xFF7E7A73),
    glassColor: Color(0x55546E7A),
    ceilingColor: Color(0xFF6E6B65),
    furnitureAccent: Color(0xFF8C7355),
    wallStrokeWidth: 1.6,
  ),
  HouseStyle.cartoon: HouseStyleTheme(
    style: HouseStyle.cartoon,
    label: 'Cartoon / Cel-Shaded',
    description: 'Playful vibrant pastel colors, thick comic-book outlines, coral floors and turquoise mint walls.',
    canvasBackground: Color(0xFFFFFDF5),
    minorGridColor: Color(0xFFFFECC8),
    majorGridColor: Color(0xFFFFD699),
    wallFill: Color(0xFFFF5277),
    wallOutline: Color(0xFF1A1A1A),
    roomFill: Color(0xFFE0F7FA),
    slab3DColor: Color(0xFFFF8A80),
    wall3DColor: Color(0xFF4DD0E1),
    glassColor: Color(0x88B2EBF2),
    ceilingColor: Color(0xFFFFD180),
    furnitureAccent: Color(0xFFFFD400),
    wallStrokeWidth: 2.2,
    isCartoon: true,
  ),
  HouseStyle.industrial: HouseStyleTheme(
    style: HouseStyle.industrial,
    label: 'Industrial Loft',
    description: 'Exposed terra-cotta brick, iron framing, polished concrete and warm reclaimed timber accents.',
    canvasBackground: Color(0xFFF0ECE4),
    minorGridColor: Color(0xFFD8D2C4),
    majorGridColor: Color(0xFFBDB4A0),
    wallFill: Color(0xFF24272D),
    wallOutline: Color(0xFF121316),
    roomFill: Color(0xFFEBE6DC),
    slab3DColor: Color(0xFF25272B),
    wall3DColor: Color(0xFFB5562F),
    glassColor: Color(0x6690CAF9),
    ceilingColor: Color(0xFF3E2723),
    furnitureAccent: Color(0xFFA8794A),
  ),
  HouseStyle.scandinavian: HouseStyleTheme(
    style: HouseStyle.scandinavian,
    label: 'Scandinavian Nordic',
    description: 'Light birch wood, airy white walls, eucalyptus sage greens and gentle hygge comfort.',
    canvasBackground: Color(0xFFFAF9F6),
    minorGridColor: Color(0xFFEAE5DC),
    majorGridColor: Color(0xFFD9D2C4),
    wallFill: Color(0xFF3B4036),
    wallOutline: Color(0xFF232720),
    roomFill: Color(0xFFF0F4EE),
    slab3DColor: Color(0xFFD2B48C),
    wall3DColor: Color(0xFFECE7DE),
    glassColor: Color(0x55E0F2F1),
    ceilingColor: Color(0xFFF5F0E6),
    furnitureAccent: Color(0xFF5E8B75),
  ),
  HouseStyle.blueprint: HouseStyleTheme(
    style: HouseStyle.blueprint,
    label: 'Engineering Blueprint',
    description: 'Deep royal blue CAD drafting paper with electric cyan walls and glowing neon fixtures.',
    canvasBackground: Color(0xFF0C192E),
    minorGridColor: Color(0xFF152A4A),
    majorGridColor: Color(0xFF214373),
    wallFill: Color(0xFF00E5FF),
    wallOutline: Color(0xFFB2EBF2),
    roomFill: Color(0xFF122849),
    slab3DColor: Color(0xFF070F1C),
    wall3DColor: Color(0xFF00B4D8),
    glassColor: Color(0x7700E5FF),
    ceilingColor: Color(0xFF0077B6),
    furnitureAccent: Color(0xFFFF007F),
  ),
};

const Map<String, MaterialInfo> kMaterials = {
  'concrete': MaterialInfo(label: 'Concrete', color: Color(0xFFB9B6AE)),
  'brick': MaterialInfo(label: 'Brick', color: Color(0xFFB5562F)),
  'plaster': MaterialInfo(label: 'Plaster', color: Color(0xFFEFECE4)),
  'timber': MaterialInfo(label: 'Timber', color: Color(0xFFC49A5A)),
  'stone': MaterialInfo(label: 'Stone', color: Color(0xFF8F8B82)),
};

class MaterialInfo {
  final String label;
  final Color color;
  const MaterialInfo({required this.label, required this.color});
}

enum FurnitureCategory { living, bedroom, kitchenDining, bathroom, office, outdoor, vehicle }

class FurnitureDef {
  final String type;
  final String label;
  final FurnitureCategory category;
  final double width;
  final double depth;
  final double height;
  final Color color;
  final IconData icon;

  const FurnitureDef({
    required this.type,
    required this.label,
    required this.category,
    required this.width,
    required this.depth,
    required this.height,
    required this.color,
    required this.icon,
  });
}

const Map<String, FurnitureDef> kFurnitureDefs = {
  // Living Room
  'sofa': FurnitureDef(type: 'sofa', label: '3-Seater Sofa', category: FurnitureCategory.living, width: 2.1, depth: 0.9, height: 0.85, color: Color(0xFF7D8FA6), icon: Icons.weekend),
  'sectional': FurnitureDef(type: 'sectional', label: 'L-Sectional Sofa', category: FurnitureCategory.living, width: 2.7, depth: 2.0, height: 0.85, color: Color(0xFF6B7B91), icon: Icons.weekend_outlined),
  'armchair': FurnitureDef(type: 'armchair', label: 'Lounge Armchair', category: FurnitureCategory.living, width: 0.9, depth: 0.85, height: 0.8, color: Color(0xFF8A9BA8), icon: Icons.chair),
  'coffee_table': FurnitureDef(type: 'coffee_table', label: 'Coffee Table', category: FurnitureCategory.living, width: 1.2, depth: 0.6, height: 0.45, color: Color(0xFFA8794A), icon: Icons.table_bar),
  'tv_unit': FurnitureDef(type: 'tv_unit', label: 'TV & Media Console', category: FurnitureCategory.living, width: 1.8, depth: 0.45, height: 0.5, color: Color(0xFF4A4E58), icon: Icons.tv),
  'bookshelf': FurnitureDef(type: 'bookshelf', label: 'Wall Bookshelf', category: FurnitureCategory.living, width: 1.2, depth: 0.35, height: 2.0, color: Color(0xFFB38B59), icon: Icons.menu_book),
  'carpet': FurnitureDef(type: 'carpet', label: 'Area Living Rug', category: FurnitureCategory.living, width: 2.6, depth: 1.8, height: 0.02, color: Color(0xFFD4CCBD), icon: Icons.texture),
  'fireplace': FurnitureDef(type: 'fireplace', label: 'Modern Fireplace', category: FurnitureCategory.living, width: 1.5, depth: 0.45, height: 1.0, color: Color(0xFF2C2F36), icon: Icons.fireplace),

  // Bedroom
  'king_bed': FurnitureDef(type: 'king_bed', label: 'King Size Bed', category: FurnitureCategory.bedroom, width: 2.0, depth: 2.1, height: 0.6, color: Color(0xFFC7B299), icon: Icons.bed),
  'bed': FurnitureDef(type: 'bed', label: 'Double Bed', category: FurnitureCategory.bedroom, width: 1.6, depth: 2.0, height: 0.55, color: Color(0xFFD8C3A0), icon: Icons.single_bed),
  'single': FurnitureDef(type: 'single', label: 'Single Bed', category: FurnitureCategory.bedroom, width: 0.9, depth: 2.0, height: 0.5, color: Color(0xFFD8C3A0), icon: Icons.single_bed_outlined),
  'nightstand': FurnitureDef(type: 'nightstand', label: 'Bedside Nightstand', category: FurnitureCategory.bedroom, width: 0.5, depth: 0.45, height: 0.5, color: Color(0xFFA8794A), icon: Icons.layers),
  'wardrobe': FurnitureDef(type: 'wardrobe', label: '3-Door Wardrobe', category: FurnitureCategory.bedroom, width: 1.5, depth: 0.6, height: 2.2, color: Color(0xFFC9B89A), icon: Icons.door_sliding),
  'dresser': FurnitureDef(type: 'dresser', label: 'Bedroom Dresser', category: FurnitureCategory.bedroom, width: 1.2, depth: 0.5, height: 0.9, color: Color(0xFFA8794A), icon: Icons.view_compact),

  // Kitchen & Dining
  'table': FurnitureDef(type: 'table', label: 'Dining Table (4P)', category: FurnitureCategory.kitchenDining, width: 1.6, depth: 0.9, height: 0.75, color: Color(0xFFA8794A), icon: Icons.table_restaurant),
  'dining_table_large': FurnitureDef(type: 'dining_table_large', label: 'Dining Table (8P)', category: FurnitureCategory.kitchenDining, width: 2.4, depth: 1.0, height: 0.75, color: Color(0xFF94683C), icon: Icons.table_restaurant_outlined),
  'chair': FurnitureDef(type: 'chair', label: 'Dining Chair', category: FurnitureCategory.kitchenDining, width: 0.45, depth: 0.5, height: 0.9, color: Color(0xFFA8794A), icon: Icons.chair_alt),
  'kitchen': FurnitureDef(type: 'kitchen', label: 'Kitchen Counter', category: FurnitureCategory.kitchenDining, width: 2.4, depth: 0.6, height: 0.9, color: Color(0xFFE8E5DD), icon: Icons.countertops),
  'kitchen_island': FurnitureDef(type: 'kitchen_island', label: 'Kitchen Island & Bar', category: FurnitureCategory.kitchenDining, width: 2.0, depth: 0.9, height: 0.9, color: Color(0xFFDFDACF), icon: Icons.kitchen),
  'fridge': FurnitureDef(type: 'fridge', label: 'French Door Fridge', category: FurnitureCategory.kitchenDining, width: 0.9, depth: 0.75, height: 1.85, color: Color(0xFFBCC1CA), icon: Icons.kitchen_outlined),

  // Bathroom
  'toilet': FurnitureDef(type: 'toilet', label: 'WC Toilet', category: FurnitureCategory.bathroom, width: 0.4, depth: 0.7, height: 0.8, color: Color(0xFFFFFFFF), icon: Icons.wc),
  'basin': FurnitureDef(type: 'basin', label: 'Vanity Wash Basin', category: FurnitureCategory.bathroom, width: 0.6, depth: 0.45, height: 0.85, color: Color(0xFFFFFFFF), icon: Icons.wash),
  'double_vanity': FurnitureDef(type: 'double_vanity', label: 'Double Sink Vanity', category: FurnitureCategory.bathroom, width: 1.4, depth: 0.55, height: 0.85, color: Color(0xFFF0F0F0), icon: Icons.bathtub_outlined),
  'shower': FurnitureDef(type: 'shower', label: 'Walk-In Shower', category: FurnitureCategory.bathroom, width: 1.0, depth: 1.0, height: 0.05, color: Color(0xFFDFE8EF), icon: Icons.shower),
  'bathtub': FurnitureDef(type: 'bathtub', label: 'Freestanding Bathtub', category: FurnitureCategory.bathroom, width: 1.7, depth: 0.75, height: 0.6, color: Color(0xFFFFFFFF), icon: Icons.bathtub),
  'jacuzzi': FurnitureDef(type: 'jacuzzi', label: 'Corner Spa Jacuzzi', category: FurnitureCategory.bathroom, width: 1.6, depth: 1.6, height: 0.7, color: Color(0xFFE3F2FD), icon: Icons.hot_tub),

  // Office
  'desk': FurnitureDef(type: 'desk', label: 'Home Office Desk', category: FurnitureCategory.office, width: 1.4, depth: 0.7, height: 0.75, color: Color(0xFFA8794A), icon: Icons.desk),
  'exec_desk': FurnitureDef(type: 'exec_desk', label: 'Executive L-Desk', category: FurnitureCategory.office, width: 1.8, depth: 1.4, height: 0.75, color: Color(0xFF7A5432), icon: Icons.computer),
  'office_chair': FurnitureDef(type: 'office_chair', label: 'Ergonomic Office Chair', category: FurnitureCategory.office, width: 0.6, depth: 0.6, height: 1.0, color: Color(0xFF22252A), icon: Icons.event_seat),

  // Vehicles
  'car': FurnitureDef(type: 'car', label: 'Modern Sedan Car', category: FurnitureCategory.vehicle, width: 1.8, depth: 4.6, height: 1.45, color: Color(0xFF384358), icon: Icons.directions_car),
  'suv': FurnitureDef(type: 'suv', label: 'Luxury SUV Car', category: FurnitureCategory.vehicle, width: 2.0, depth: 4.9, height: 1.75, color: Color(0xFF1E2128), icon: Icons.directions_car_filled),
  'sports_car': FurnitureDef(type: 'sports_car', label: 'Sports Coupe Car', category: FurnitureCategory.vehicle, width: 1.9, depth: 4.4, height: 1.25, color: Color(0xFFD32F2F), icon: Icons.sports_motorsports),

  // Outdoor & Architecture
  'patio_set': FurnitureDef(type: 'patio_set', label: 'Outdoor Patio Set', category: FurnitureCategory.outdoor, width: 1.5, depth: 1.5, height: 0.75, color: Color(0xFF8B7355), icon: Icons.deck),
  'sunbed': FurnitureDef(type: 'sunbed', label: 'Pool Sun Lounger', category: FurnitureCategory.outdoor, width: 0.7, depth: 2.0, height: 0.4, color: Color(0xFFC0A678), icon: Icons.beach_access),
  'plant': FurnitureDef(type: 'plant', label: 'Planter Greenery', category: FurnitureCategory.outdoor, width: 0.5, depth: 0.5, height: 0.8, color: Color(0xFF4E8D53), icon: Icons.local_florist),
  'stairs': FurnitureDef(type: 'stairs', label: 'Inter-Floor Staircase', category: FurnitureCategory.outdoor, width: 1.1, depth: 3.2, height: 3.0, color: Color(0xFFB9B6AE), icon: Icons.stairs),
};

class OpeningDefaults {
  final double width;
  final double height;
  final double sill;
  const OpeningDefaults({required this.width, required this.height, required this.sill});
}

const Map<String, OpeningDefaults> kOpeningDefaults = {
  'door': OpeningDefaults(width: 0.9, height: 2.1, sill: 0.0),
  'window': OpeningDefaults(width: 1.2, height: 1.2, sill: 0.9),
};

class Wall {
  final String id;
  final Point2D start;
  final Point2D end;
  final double thickness;
  final double height;
  final String material;
  final bool locked;
  final int floor;

  const Wall({
    required this.id,
    required this.start,
    required this.end,
    this.thickness = 0.20,
    this.height = 3.0,
    this.material = 'concrete',
    this.locked = false,
    this.floor = 0,
  });

  double get length => start.distanceTo(end);

  Point2D get direction {
    final len = length;
    if (len < kEps) return const Point2D(1, 0);
    return Point2D((end.x - start.x) / len, (end.y - start.y) / len);
  }

  Point2D get normal {
    final d = direction;
    return Point2D(-d.y, d.x);
  }

  double get angleDeg => (math.atan2(end.y - start.y, end.x - start.x) * 180) / math.pi;

  Point2D get midpoint => Point2D((start.x + end.x) / 2, (start.y + end.y) / 2);

  Wall copyWith({
    String? id,
    Point2D? start,
    Point2D? end,
    double? thickness,
    double? height,
    String? material,
    bool? locked,
    int? floor,
  }) {
    return Wall(
      id: id ?? this.id,
      start: start ?? this.start,
      end: end ?? this.end,
      thickness: thickness ?? this.thickness,
      height: height ?? this.height,
      material: material ?? this.material,
      locked: locked ?? this.locked,
      floor: floor ?? this.floor,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'start': start.toJson(),
    'end': end.toJson(),
    'thickness': thickness,
    'height': height,
    'material': material,
    'floor': floor,
    if (locked) 'locked': true,
  };

  factory Wall.fromJson(Map<String, dynamic> json) {
    return Wall(
      id: json['id'] as String,
      start: Point2D.fromJson(json['start'] as Map<String, dynamic>),
      end: Point2D.fromJson(json['end'] as Map<String, dynamic>),
      thickness: (json['thickness'] as num?)?.toDouble() ?? 0.20,
      height: (json['height'] as num?)?.toDouble() ?? 3.0,
      material: (json['material'] as String?) ?? 'concrete',
      locked: json['locked'] == true,
      floor: (json['floor'] as num?)?.toInt() ?? 0,
    );
  }
}

class Opening {
  final String id;
  final String type; // 'door' or 'window'
  final String wallId;
  final double offset; // Distance from wall.start along the wall
  final double width;
  final double height;
  final double sill;
  final String hinge; // 'left' or 'right'
  final String swing; // 'in' or 'out'
  final bool locked;
  final int floor;

  const Opening({
    required this.id,
    required this.type,
    required this.wallId,
    required this.offset,
    required this.width,
    required this.height,
    required this.sill,
    this.hinge = 'left',
    this.swing = 'in',
    this.locked = false,
    this.floor = 0,
  });

  Point2D centerOnWall(Wall wall) {
    final d = wall.direction;
    return Point2D(wall.start.x + d.x * offset, wall.start.y + d.y * offset);
  }

  Opening copyWith({
    String? id,
    String? type,
    String? wallId,
    double? offset,
    double? width,
    double? height,
    double? sill,
    String? hinge,
    String? swing,
    bool? locked,
    int? floor,
  }) {
    return Opening(
      id: id ?? this.id,
      type: type ?? this.type,
      wallId: wallId ?? this.wallId,
      offset: offset ?? this.offset,
      width: width ?? this.width,
      height: height ?? this.height,
      sill: sill ?? this.sill,
      hinge: hinge ?? this.hinge,
      swing: swing ?? this.swing,
      locked: locked ?? this.locked,
      floor: floor ?? this.floor,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'wallId': wallId,
    'offset': roundTo(offset, 1e-4),
    'width': roundTo(width, 1e-4),
    'height': roundTo(height, 1e-4),
    'sill': roundTo(sill, 1e-4),
    'floor': floor,
    'orientation': {'hinge': hinge, 'swing': swing},
    if (locked) 'locked': true,
  };

  factory Opening.fromJson(Map<String, dynamic> json) {
    final orientation = json['orientation'] as Map<String, dynamic>?;
    return Opening(
      id: json['id'] as String,
      type: json['type'] as String,
      wallId: json['wallId'] as String,
      offset: (json['offset'] as num).toDouble(),
      width: (json['width'] as num).toDouble(),
      height: (json['height'] as num).toDouble(),
      sill: (json['sill'] as num).toDouble(),
      hinge: (orientation?['hinge'] as String?) ?? (json['hinge'] as String?) ?? 'left',
      swing: (orientation?['swing'] as String?) ?? (json['swing'] as String?) ?? 'in',
      locked: json['locked'] == true,
      floor: (json['floor'] as num?)?.toInt() ?? 0,
    );
  }
}

class Furniture {
  final String id;
  final String type;
  final double x;
  final double y;
  final double w;
  final double d;
  final double h;
  final double rotation; // degrees clockwise
  final bool locked;
  final int floor;

  const Furniture({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    required this.w,
    required this.d,
    required this.h,
    this.rotation = 0.0,
    this.locked = false,
    this.floor = 0,
  });

  Point2D get position => Point2D(x, y);

  List<Point2D> corners() => rectCorners(x, y, w, d, rotation);

  bool contains(Point2D p) => pointInRotatedRect(p, x, y, w, d, rotation);

  Furniture copyWith({
    String? id,
    String? type,
    double? x,
    double? y,
    double? w,
    double? d,
    double? h,
    double? rotation,
    bool? locked,
    int? floor,
  }) {
    return Furniture(
      id: id ?? this.id,
      type: type ?? this.type,
      x: x ?? this.x,
      y: y ?? this.y,
      w: w ?? this.w,
      d: d ?? this.d,
      h: h ?? this.h,
      rotation: rotation ?? this.rotation,
      locked: locked ?? this.locked,
      floor: floor ?? this.floor,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'x': roundTo(x, 1e-4),
    'y': roundTo(y, 1e-4),
    'w': roundTo(w, 1e-4),
    'd': roundTo(d, 1e-4),
    'h': roundTo(h, 1e-4),
    'rotation': roundTo(rotation, 1e-2),
    'floor': floor,
    if (locked) 'locked': true,
  };

  factory Furniture.fromJson(Map<String, dynamic> json) {
    return Furniture(
      id: json['id'] as String,
      type: json['type'] as String,
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      w: (json['w'] as num).toDouble(),
      d: (json['d'] as num).toDouble(),
      h: (json['h'] as num).toDouble(),
      rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
      locked: json['locked'] == true,
      floor: (json['floor'] as num?)?.toInt() ?? 0,
    );
  }
}

class RoomModel {
  final String id;
  final String key;
  final String name;
  final List<Point2D> points;
  final double area;
  final double perimeter;
  final List<String> wallIds;
  final int floor;

  const RoomModel({
    required this.id,
    required this.key,
    required this.name,
    required this.points,
    required this.area,
    required this.perimeter,
    required this.wallIds,
    this.floor = 0,
  });

  Point2D get centroid => polygonCentroid(points);
}

class FloorLevel {
  final int level;
  final String name;
  final double elevation; // Metres above ground
  final double height; // Story height in metres

  const FloorLevel({
    required this.level,
    required this.name,
    required this.elevation,
    this.height = 3.0,
  });
}

class Staircase {
  final String id;
  final int startFloor;
  final int endFloor;
  final double x;
  final double y;
  final double width;
  final double length;
  final double rotation; // degrees
  final int stepCount;
  final bool locked;

  const Staircase({
    required this.id,
    this.startFloor = 0,
    this.endFloor = 1,
    required this.x,
    required this.y,
    this.width = 1.2,
    this.length = 3.2,
    this.rotation = 0.0,
    this.stepCount = 14,
    this.locked = false,
  });

  Rect get boundingBox => Rect.fromLTWH(x, y, width, length);

  List<Point2D> corners() => rectCorners(x, y, width, length, rotation);

  bool contains(Point2D p) => pointInRotatedRect(p, x, y, width, length, rotation);

  Staircase copyWith({
    String? id,
    int? startFloor,
    int? endFloor,
    double? x,
    double? y,
    double? width,
    double? length,
    double? rotation,
    int? stepCount,
    bool? locked,
  }) {
    return Staircase(
      id: id ?? this.id,
      startFloor: startFloor ?? this.startFloor,
      endFloor: endFloor ?? this.endFloor,
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      length: length ?? this.length,
      rotation: rotation ?? this.rotation,
      stepCount: stepCount ?? this.stepCount,
      locked: locked ?? this.locked,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'startFloor': startFloor,
    'endFloor': endFloor,
    'x': roundTo(x, 1e-4),
    'y': roundTo(y, 1e-4),
    'width': roundTo(width, 1e-4),
    'length': roundTo(length, 1e-4),
    'rotation': roundTo(rotation, 1e-2),
    'stepCount': stepCount,
    if (locked) 'locked': true,
  };

  factory Staircase.fromJson(Map<String, dynamic> json) {
    return Staircase(
      id: json['id'] as String,
      startFloor: (json['startFloor'] as num?)?.toInt() ?? 0,
      endFloor: (json['endFloor'] as num?)?.toInt() ?? 1,
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      width: (json['width'] as num?)?.toDouble() ?? 1.2,
      length: (json['length'] as num?)?.toDouble() ?? 3.2,
      rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
      stepCount: (json['stepCount'] as num?)?.toInt() ?? 14,
      locked: json['locked'] == true,
    );
  }
}

class MapOverlay {
  final String? base64Image;
  final double x;
  final double y;
  final double width;
  final double height;
  final double opacity;
  final bool visible;
  final Point2D? calibrationA;
  final Point2D? calibrationB;
  final double? calibrationDistanceMeters;

  const MapOverlay({
    this.base64Image,
    this.x = 0.0,
    this.y = 0.0,
    this.width = 15.0,
    this.height = 10.0,
    this.opacity = 0.5,
    this.visible = true,
    this.calibrationA,
    this.calibrationB,
    this.calibrationDistanceMeters,
  });

  MapOverlay copyWith({
    String? base64Image,
    double? x,
    double? y,
    double? width,
    double? height,
    double? opacity,
    bool? visible,
    Point2D? calibrationA,
    Point2D? calibrationB,
    double? calibrationDistanceMeters,
  }) {
    return MapOverlay(
      base64Image: base64Image ?? this.base64Image,
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      height: height ?? this.height,
      opacity: opacity ?? this.opacity,
      visible: visible ?? this.visible,
      calibrationA: calibrationA ?? this.calibrationA,
      calibrationB: calibrationB ?? this.calibrationB,
      calibrationDistanceMeters: calibrationDistanceMeters ?? this.calibrationDistanceMeters,
    );
  }

  Map<String, dynamic> toJson() => {
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'opacity': opacity,
    'visible': visible,
  };
}

class WalkthroughCharacter {
  double x;
  double y;
  double z;
  double yaw; // Degrees heading
  double pitch; // Look up/down
  final double eyeHeight = 1.7; // Metres
  final double collisionRadius = 0.32;

  WalkthroughCharacter({
    this.x = 2.0,
    this.y = 2.0,
    this.z = 0.0,
    this.yaw = 0.0,
    this.pitch = 0.0,
  });

  Point2D get position => Point2D(x, y);

  void moveForward(double dist) {
    final rad = (yaw * math.pi) / 180.0;
    x += math.sin(rad) * dist;
    y += math.cos(rad) * dist;
  }

  void strafe(double dist) {
    final rad = ((yaw + 90) * math.pi) / 180.0;
    x += math.sin(rad) * dist;
    y += math.cos(rad) * dist;
  }

  void rotate(double deltaYaw, double deltaPitch) {
    yaw = (yaw + deltaYaw) % 360;
    pitch = (pitch + deltaPitch).clamp(-60.0, 60.0);
  }

  /// Continuous collision-aware movement with sliding against walls, door clearance, and staircase navigation.
  void moveWithCollision({
    required double forwardDist,
    required double strafeDist,
    required List<Wall> walls,
    required List<Opening> openings,
    List<Staircase> staircases = const [],
    List<FloorLevel> floors = const [],
    int activeFloor = 0,
    void Function(int newFloor)? onFloorChange,
  }) {
    final forwardRad = (yaw * math.pi) / 180.0;
    final strafeRad = ((yaw + 90) * math.pi) / 180.0;

    final dx = math.sin(forwardRad) * forwardDist + math.sin(strafeRad) * strafeDist;
    final dy = math.cos(forwardRad) * forwardDist + math.cos(strafeRad) * strafeDist;

    bool collides(double px, double py) {
      final p = Point2D(px, py);
      for (final wall in walls.where((w) => w.floor == activeFloor)) {
        final len = wall.length;
        if (len < 1e-4) continue;
        final v = Point2D(wall.end.x - wall.start.x, wall.end.y - wall.start.y);
        final t = (((px - wall.start.x) * v.x + (py - wall.start.y) * v.y) / (len * len)).clamp(0.0, 1.0);
        final q = Point2D(wall.start.x + t * v.x, wall.start.y + t * v.y);
        final dist = p.distanceTo(q);
        final threshold = (wall.thickness / 2.0) + collisionRadius;

        if (dist < threshold) {
          // Check if candidate point passes through a door opening along this wall
          final offsetAlongWall = t * len;
          final wallDoors = openings.where((o) => o.wallId == wall.id && o.type == 'door');
          bool insideDoor = false;
          for (final door in wallDoors) {
            if (offsetAlongWall >= (door.offset - 0.1) && offsetAlongWall <= (door.offset + door.width + 0.1)) {
              insideDoor = true;
              break;
            }
          }
          if (!insideDoor) return true;
        }
      }
      return false;
    }

    // Attempt direct move
    if (!collides(x + dx, y + dy)) {
      x += dx;
      y += dy;
    } else if (!collides(x + dx, y)) {
      // Slide horizontally along X
      x += dx;
    } else if (!collides(x, y + dy)) {
      // Slide vertically along Y
      y += dy;
    }

    // Staircase check & elevation interpolation
    final currentPos = Point2D(x, y);
    for (final stair in staircases) {
      if (stair.contains(currentPos)) {
        final rad = (stair.rotation * math.pi) / 180.0;
        final forwardDir = Point2D(-math.sin(rad), math.cos(rad));
        final relX = x - stair.x;
        final relY = y - stair.y;
        final progress = ((relX * forwardDir.x + relY * forwardDir.y) / stair.length).clamp(0.0, 1.0);

        final startElev = floors.firstWhere(
          (f) => f.level == stair.startFloor,
          orElse: () => FloorLevel(level: stair.startFloor, name: 'F', elevation: stair.startFloor * 3.0),
        ).elevation;
        final endElev = floors.firstWhere(
          (f) => f.level == stair.endFloor,
          orElse: () => FloorLevel(level: stair.endFloor, name: 'F', elevation: stair.endFloor * 3.0),
        ).elevation;

        z = startElev + progress * (endElev - startElev);

        if (progress > 0.85 && activeFloor != stair.endFloor) {
          onFloorChange?.call(stair.endFloor);
        } else if (progress < 0.15 && activeFloor != stair.startFloor) {
          onFloorChange?.call(stair.startFloor);
        }
        return;
      }
    }

    // Default to active floor elevation
    final floorDef = floors.firstWhere(
      (f) => f.level == activeFloor,
      orElse: () => FloorLevel(level: activeFloor, name: 'F', elevation: activeFloor * 3.0),
    );
    z = floorDef.elevation;
  }
}
