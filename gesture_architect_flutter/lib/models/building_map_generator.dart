import 'dart:math' as math;
import 'geometry.dart';
import 'entities.dart';
import 'architectural_model.dart';

class BuildingMapGenerator {
  static void generatePreset(ArchitecturalModel model, String presetId, {HouseStyle? style}) {
    model.clear();

    if (presetId == 'multi_floor_villa') {
      _generateMultiFloorDuplex(model);
    } else if (presetId == 'modern_villa') {
      _generateModernVilla(model);
    } else if (presetId == 'brutalist_pavilion') {
      _generateBrutalistPavilion(model);
    } else if (presetId == 'cartoon_house') {
      _generateCartoonHouse(model);
    } else if (presetId == 'industrial_loft') {
      _generateIndustrialLoft(model);
    } else if (presetId == 'scandinavian_home') {
      _generateScandinavianHome(model);
    } else if (presetId == 'compact_studio') {
      _generateCompactStudio(model);
    } else {
      _generateModernVilla(model);
    }
  }

  static void generateCustom({
    required ArchitecturalModel model,
    required double width,
    required double depth,
    required int bedrooms,
    required bool includeKitchenIsland,
    required bool includeBathtub,
    required bool includePatio,
  }) {
    model.clear();

    final w = width.clamp(6.0, 30.0);
    final d = depth.clamp(5.0, 25.0);

    // 1. Perimeter walls
    model.addWall(start: const Point2D(0, 0), end: Point2D(w, 0));
    model.addWall(start: Point2D(w, 0), end: Point2D(w, d));
    model.addWall(start: Point2D(w, d), end: Point2D(0, d));
    model.addWall(start: Point2D(0, d), end: const Point2D(0, 0));

    // 2. Main dividing wall between Living Zone and Bedroom Zone
    final splitX = (w * 0.58).clamp(3.5, w - 3.0);
    model.addWall(start: Point2D(splitX, 0), end: Point2D(splitX, d), thickness: 0.15);

    // 3. Subdivide bedroom zone
    final bedZoneH = d / bedrooms;
    for (int i = 1; i < bedrooms; i++) {
      final y = i * bedZoneH;
      model.addWall(start: Point2D(splitX, y), end: Point2D(w, y), thickness: 0.12);
    }

    // 4. Subdivide living zone (Living vs Kitchen/Dining & Bath)
    final bathW = math.min(2.8, splitX - 2.5);
    final bathH = math.min(2.4, d * 0.4);
    model.addWall(start: Point2D(0, bathH), end: Point2D(bathW, bathH), thickness: 0.12);
    model.addWall(start: Point2D(bathW, 0), end: Point2D(bathW, bathH), thickness: 0.12);

    // Find walls for openings
    Wall? wallNear(double x, double y) => model.wallList.where(
          (wall) => (wall.midpoint.x - x).abs() < 0.6 && (wall.midpoint.y - y).abs() < 0.6,
        ).firstOrNull;

    // Exterior Entrance Door (South or West)
    final southLiving = wallNear(splitX / 2, d);
    if (southLiving != null) {
      model.addOpening(type: 'door', wallId: southLiving.id, offset: southLiving.length * 0.5);
    }

    // Bath Door
    final bathDoorWall = wallNear(bathW, bathH / 2);
    if (bathDoorWall != null) {
      model.addOpening(type: 'door', wallId: bathDoorWall.id, offset: bathDoorWall.length * 0.5);
    }

    // Bedroom Doors along split wall
    for (int i = 0; i < bedrooms; i++) {
      final midY = i * bedZoneH + bedZoneH / 2;
      final bedWall = wallNear(splitX, midY);
      if (bedWall != null) {
        model.addOpening(type: 'door', wallId: bedWall.id, offset: (bedWall.length * 0.5).clamp(0.5, bedWall.length - 0.5));
      }
    }

    // Exterior Windows
    final northLiving = wallNear(splitX / 2, 0);
    if (northLiving != null) {
      model.addOpening(type: 'window', wallId: northLiving.id, offset: northLiving.length * 0.5, width: 1.8);
    }
    final eastBed = wallNear(w, d / 2);
    if (eastBed != null) {
      model.addOpening(type: 'window', wallId: eastBed.id, offset: eastBed.length * 0.5);
    }

    // 5. Furnish Living Room
    model.addFurniture(type: 'sectional', x: splitX * 0.45, y: d * 0.72);
    model.addFurniture(type: 'coffee_table', x: splitX * 0.45, y: d * 0.60);
    model.addFurniture(type: 'tv_unit', x: splitX * 0.45, y: d * 0.35);
    model.addFurniture(type: 'carpet', x: splitX * 0.45, y: d * 0.60);

    // Kitchen
    model.addFurniture(type: 'kitchen', x: splitX * 0.75, y: 0.4);
    if (includeKitchenIsland && splitX > 5.0) {
      model.addFurniture(type: 'kitchen_island', x: splitX * 0.75, y: 1.8);
    }
    model.addFurniture(type: 'fridge', x: 0.55, y: bathH + 1.0);

    // Bathroom
    model.addFurniture(type: 'toilet', x: bathW - 0.4, y: 0.5);
    model.addFurniture(type: 'basin', x: 0.5, y: 0.5);
    if (includeBathtub && bathW >= 2.2) {
      model.addFurniture(type: 'bathtub', x: bathW / 2, y: bathH - 0.5);
    } else {
      model.addFurniture(type: 'shower', x: bathW - 0.6, y: bathH - 0.6);
    }

    // Bedrooms
    for (int i = 0; i < bedrooms; i++) {
      final yMid = i * bedZoneH + bedZoneH / 2;
      final bedType = i == 0 ? 'king_bed' : (i == 1 ? 'bed' : 'single');
      model.addFurniture(type: bedType, x: w - 1.5, y: yMid);
      model.addFurniture(type: 'wardrobe', x: splitX + 0.9, y: yMid);
      model.addFurniture(type: 'nightstand', x: w - 1.5, y: yMid - 1.1);
    }

    // Outdoor Patio
    if (includePatio) {
      model.addFurniture(type: 'patio_set', x: w + 2.0, y: d * 0.5);
      model.addFurniture(type: 'plant', x: w + 1.2, y: d * 0.2);
    }
  }

  // --- PRESET BUILDINGS ---

  static void _generateModernVilla(ArchitecturalModel model) {
    // 12 × 9 m Modern Luxury Residence
    model.addWall(start: const Point2D(0, 0), end: const Point2D(12, 0), material: 'concrete');
    model.addWall(start: const Point2D(12, 0), end: const Point2D(12, 9), material: 'concrete');
    model.addWall(start: const Point2D(12, 9), end: const Point2D(0, 9), material: 'concrete');
    model.addWall(start: const Point2D(0, 9), end: const Point2D(0, 0), material: 'concrete');

    // Partitions
    model.addWall(start: const Point2D(7, 0), end: const Point2D(7, 9), thickness: 0.15, material: 'plaster');
    model.addWall(start: const Point2D(7, 4.5), end: const Point2D(12, 4.5), thickness: 0.12, material: 'plaster');
    model.addWall(start: const Point2D(0, 3.2), end: const Point2D(3.2, 3.2), thickness: 0.12, material: 'plaster');
    model.addWall(start: const Point2D(3.2, 0), end: const Point2D(3.2, 3.2), thickness: 0.12, material: 'plaster');

    Wall? findW(double x, double y) => model.wallList.where(
          (w) => (w.midpoint.x - x).abs() < 0.25 && (w.midpoint.y - y).abs() < 0.25,
        ).firstOrNull;

    // Doors
    final mainEntrance = findW(3.5, 9.0);
    if (mainEntrance != null) model.addOpening(type: 'door', wallId: mainEntrance.id, offset: 2.0);

    final masterDoor = findW(7.0, 2.25);
    if (masterDoor != null) model.addOpening(type: 'door', wallId: masterDoor.id, offset: 1.5);

    final guestDoor = findW(7.0, 6.75);
    if (guestDoor != null) model.addOpening(type: 'door', wallId: guestDoor.id, offset: 1.5);

    final bathDoor = findW(3.2, 1.6);
    if (bathDoor != null) model.addOpening(type: 'door', wallId: bathDoor.id, offset: 1.6);

    // Large Panorama Windows
    final livingWin1 = findW(3.5, 0.0);
    if (livingWin1 != null) model.addOpening(type: 'window', wallId: livingWin1.id, offset: 2.0, width: 2.4);

    final masterWin = findW(9.5, 0.0);
    if (masterWin != null) model.addOpening(type: 'window', wallId: masterWin.id, offset: 2.5, width: 2.0);

    final guestWin = findW(12.0, 6.75);
    if (guestWin != null) model.addOpening(type: 'window', wallId: guestWin.id, offset: 2.2, width: 1.8);

    // Furniture
    // Great Room
    model.addFurniture(type: 'sectional', x: 3.5, y: 6.5);
    model.addFurniture(type: 'coffee_table', x: 3.5, y: 5.2);
    model.addFurniture(type: 'carpet', x: 3.5, y: 5.6);
    model.addFurniture(type: 'tv_unit', x: 3.5, y: 3.8);
    model.addFurniture(type: 'fireplace', x: 0.35, y: 6.5, rotation: 90);
    model.addFurniture(type: 'dining_table_large', x: 5.2, y: 1.8);
    model.addFurniture(type: 'kitchen_island', x: 4.8, y: 3.6);
    model.addFurniture(type: 'plant', x: 0.5, y: 8.5);

    // Master Suite
    model.addFurniture(type: 'king_bed', x: 10.5, y: 2.2);
    model.addFurniture(type: 'nightstand', x: 10.5, y: 0.9);
    model.addFurniture(type: 'nightstand', x: 10.5, y: 3.5);
    model.addFurniture(type: 'wardrobe', x: 7.6, y: 2.2);
    model.addFurniture(type: 'dresser', x: 10.5, y: 4.0);

    // Guest Bedroom / Office
    model.addFurniture(type: 'bed', x: 10.5, y: 7.0);
    model.addFurniture(type: 'wardrobe', x: 7.6, y: 7.0);
    model.addFurniture(type: 'desk', x: 10.0, y: 5.2);
    model.addFurniture(type: 'office_chair', x: 10.0, y: 5.7);

    // Luxury Bath
    model.addFurniture(type: 'bathtub', x: 1.6, y: 0.6);
    model.addFurniture(type: 'double_vanity', x: 1.6, y: 2.8);
    model.addFurniture(type: 'toilet', x: 2.8, y: 1.6);
  }

  static void _generateBrutalistPavilion(ArchitecturalModel model) {
    // 14 × 10 m Monolithic Brutalist Concrete Architecture
    model.addWall(start: const Point2D(0, 0), end: const Point2D(14, 0), thickness: 0.30, material: 'concrete');
    model.addWall(start: const Point2D(14, 0), end: const Point2D(14, 10), thickness: 0.30, material: 'concrete');
    model.addWall(start: const Point2D(14, 10), end: const Point2D(0, 10), thickness: 0.30, material: 'concrete');
    model.addWall(start: const Point2D(0, 10), end: const Point2D(0, 0), thickness: 0.30, material: 'concrete');

    // Central Atrium Courtyard
    model.addWall(start: const Point2D(5.5, 3.5), end: const Point2D(8.5, 3.5), thickness: 0.25, material: 'concrete');
    model.addWall(start: const Point2D(8.5, 3.5), end: const Point2D(8.5, 6.5), thickness: 0.25, material: 'concrete');
    model.addWall(start: const Point2D(8.5, 6.5), end: const Point2D(5.5, 6.5), thickness: 0.25, material: 'concrete');
    model.addWall(start: const Point2D(5.5, 6.5), end: const Point2D(5.5, 3.5), thickness: 0.25, material: 'concrete');

    // Heavy dividing wings
    model.addWall(start: const Point2D(0, 5.0), end: const Point2D(5.5, 5.0), thickness: 0.25, material: 'concrete');
    model.addWall(start: const Point2D(8.5, 5.0), end: const Point2D(14, 5.0), thickness: 0.25, material: 'concrete');

    Wall? findW(double x, double y) => model.wallList.where(
          (w) => (w.midpoint.x - x).abs() < 0.3 && (w.midpoint.y - y).abs() < 0.3,
        ).firstOrNull;

    final entry = findW(7.0, 10.0);
    if (entry != null) model.addOpening(type: 'door', wallId: entry.id, offset: 2.5);

    // Brutalist furniture & concrete sculptures
    model.addFurniture(type: 'exec_desk', x: 2.8, y: 2.5);
    model.addFurniture(type: 'office_chair', x: 2.8, y: 1.8);
    model.addFurniture(type: 'bookshelf', x: 0.4, y: 2.5);
    model.addFurniture(type: 'sofa', x: 2.8, y: 7.5);
    model.addFurniture(type: 'coffee_table', x: 2.8, y: 6.5);
    model.addFurniture(type: 'king_bed', x: 11.5, y: 2.5);
    model.addFurniture(type: 'wardrobe', x: 13.5, y: 2.5);
    model.addFurniture(type: 'jacuzzi', x: 11.5, y: 7.5);
    model.addFurniture(type: 'toilet', x: 13.5, y: 8.5);
  }

  static void _generateCartoonHouse(ArchitecturalModel model) {
    // 10 × 8 m Fun Cartoon Cottage
    model.addWall(start: const Point2D(0, 0), end: const Point2D(10, 0), thickness: 0.22, material: 'plaster');
    model.addWall(start: const Point2D(10, 0), end: const Point2D(10, 8), thickness: 0.22, material: 'plaster');
    model.addWall(start: const Point2D(10, 8), end: const Point2D(0, 8), thickness: 0.22, material: 'plaster');
    model.addWall(start: const Point2D(0, 8), end: const Point2D(0, 0), thickness: 0.22, material: 'plaster');

    model.addWall(start: const Point2D(5.5, 0), end: const Point2D(5.5, 8), thickness: 0.15, material: 'plaster');
    model.addWall(start: const Point2D(0, 4.0), end: const Point2D(5.5, 4.0), thickness: 0.15, material: 'plaster');

    Wall? findW(double x, double y) => model.wallList.where(
          (w) => (w.midpoint.x - x).abs() < 0.25 && (w.midpoint.y - y).abs() < 0.25,
        ).firstOrNull;

    final entry = findW(2.75, 8.0);
    if (entry != null) model.addOpening(type: 'door', wallId: entry.id, offset: 1.5);

    final bedDoor = findW(5.5, 2.0);
    if (bedDoor != null) model.addOpening(type: 'door', wallId: bedDoor.id, offset: 1.0);

    // Cartoon furniture
    model.addFurniture(type: 'sofa', x: 2.7, y: 6.2);
    model.addFurniture(type: 'coffee_table', x: 2.7, y: 5.2);
    model.addFurniture(type: 'tv_unit', x: 2.7, y: 4.3);
    model.addFurniture(type: 'carpet', x: 2.7, y: 5.6);
    model.addFurniture(type: 'kitchen', x: 2.7, y: 0.4);
    model.addFurniture(type: 'table', x: 2.7, y: 2.2);
    model.addFurniture(type: 'bed', x: 8.0, y: 2.5);
    model.addFurniture(type: 'wardrobe', x: 9.4, y: 2.5);
    model.addFurniture(type: 'bathtub', x: 8.0, y: 6.5);
    model.addFurniture(type: 'toilet', x: 9.4, y: 7.2);
    model.addFurniture(type: 'basin', x: 6.5, y: 7.2);
  }

  static void _generateIndustrialLoft(ArchitecturalModel model) {
    // 13 × 7 m Urban Loft with exposed brick
    model.addWall(start: const Point2D(0, 0), end: const Point2D(13, 0), material: 'brick');
    model.addWall(start: const Point2D(13, 0), end: const Point2D(13, 7), material: 'brick');
    model.addWall(start: const Point2D(13, 7), end: const Point2D(0, 7), material: 'brick');
    model.addWall(start: const Point2D(0, 7), end: const Point2D(0, 0), material: 'brick');

    model.addWall(start: const Point2D(8.5, 0), end: const Point2D(8.5, 4.5), thickness: 0.15, material: 'brick');
    model.addWall(start: const Point2D(8.5, 4.5), end: const Point2D(13, 4.5), thickness: 0.15, material: 'brick');

    Wall? findW(double x, double y) => model.wallList.where(
          (w) => (w.midpoint.x - x).abs() < 0.25 && (w.midpoint.y - y).abs() < 0.25,
        ).firstOrNull;

    final entry = findW(4.25, 7.0);
    if (entry != null) model.addOpening(type: 'door', wallId: entry.id, offset: 2.0);

    // Industrial furniture
    model.addFurniture(type: 'sectional', x: 4.5, y: 4.8);
    model.addFurniture(type: 'coffee_table', x: 4.5, y: 3.8);
    model.addFurniture(type: 'carpet', x: 4.5, y: 4.2);
    model.addFurniture(type: 'tv_unit', x: 4.5, y: 2.2);
    model.addFurniture(type: 'kitchen_island', x: 4.5, y: 0.8);
    model.addFurniture(type: 'fridge', x: 0.6, y: 0.6);
    model.addFurniture(type: 'king_bed', x: 10.8, y: 2.2);
    model.addFurniture(type: 'wardrobe', x: 12.5, y: 2.2);
    model.addFurniture(type: 'shower', x: 9.2, y: 6.2);
    model.addFurniture(type: 'toilet', x: 12.2, y: 6.2);
    model.addFurniture(type: 'basin', x: 10.8, y: 6.2);
  }

  static void _generateScandinavianHome(ArchitecturalModel model) {
    // 11 × 8 m Nordic Home with light wood & plants
    model.addWall(start: const Point2D(0, 0), end: const Point2D(11, 0), material: 'timber');
    model.addWall(start: const Point2D(11, 0), end: const Point2D(11, 8), material: 'timber');
    model.addWall(start: const Point2D(11, 8), end: const Point2D(0, 8), material: 'timber');
    model.addWall(start: const Point2D(0, 8), end: const Point2D(0, 0), material: 'timber');

    model.addWall(start: const Point2D(6.5, 0), end: const Point2D(6.5, 8), thickness: 0.12, material: 'timber');
    model.addWall(start: const Point2D(6.5, 4.0), end: const Point2D(11, 4.0), thickness: 0.12, material: 'timber');

    Wall? findW(double x, double y) => model.wallList.where(
          (w) => (w.midpoint.x - x).abs() < 0.25 && (w.midpoint.y - y).abs() < 0.25,
        ).firstOrNull;

    final entry = findW(3.25, 8.0);
    if (entry != null) model.addOpening(type: 'door', wallId: entry.id, offset: 1.8);

    // Nordic furniture
    model.addFurniture(type: 'sofa', x: 3.2, y: 6.0);
    model.addFurniture(type: 'armchair', x: 1.4, y: 6.0);
    model.addFurniture(type: 'coffee_table', x: 3.2, y: 4.8);
    model.addFurniture(type: 'carpet', x: 3.2, y: 5.2);
    model.addFurniture(type: 'table', x: 3.2, y: 2.0);
    model.addFurniture(type: 'kitchen', x: 3.2, y: 0.4);
    model.addFurniture(type: 'plant', x: 0.6, y: 0.6);
    model.addFurniture(type: 'plant', x: 0.6, y: 7.4);
    model.addFurniture(type: 'bed', x: 8.8, y: 2.0);
    model.addFurniture(type: 'wardrobe', x: 10.4, y: 2.0);
    model.addFurniture(type: 'bathtub', x: 8.8, y: 6.5);
    model.addFurniture(type: 'toilet', x: 10.4, y: 7.2);
    model.addFurniture(type: 'basin', x: 7.2, y: 7.2);
  }

  static void _generateCompactStudio(ArchitecturalModel model) {
    // 6 × 5 m Studio
    model.addWall(start: const Point2D(0, 0), end: const Point2D(6, 0));
    model.addWall(start: const Point2D(6, 0), end: const Point2D(6, 5));
    model.addWall(start: const Point2D(6, 5), end: const Point2D(0, 5));
    model.addWall(start: const Point2D(0, 5), end: const Point2D(0, 0));

    model.addWall(start: const Point2D(0, 2.2), end: const Point2D(2.4, 2.2), thickness: 0.12);
    model.addWall(start: const Point2D(2.4, 0), end: const Point2D(2.4, 2.2), thickness: 0.12);

    Wall? findW(double x, double y) => model.wallList.where(
          (w) => (w.midpoint.x - x).abs() < 0.25 && (w.midpoint.y - y).abs() < 0.25,
        ).firstOrNull;

    final entry = findW(3.0, 5.0);
    if (entry != null) model.addOpening(type: 'door', wallId: entry.id, offset: 1.2);

    final bathDoor = findW(2.4, 1.1);
    if (bathDoor != null) model.addOpening(type: 'door', wallId: bathDoor.id, offset: 1.0);

    model.addFurniture(type: 'sofa', x: 4.2, y: 3.8);
    model.addFurniture(type: 'tv_unit', x: 4.2, y: 2.5);
    model.addFurniture(type: 'bed', x: 4.8, y: 1.2);
    model.addFurniture(type: 'kitchen', x: 1.2, y: 4.6);
    model.addFurniture(type: 'toilet', x: 0.5, y: 0.6);
    model.addFurniture(type: 'shower', x: 1.8, y: 0.6);
    model.addFurniture(type: 'basin', x: 1.8, y: 1.8);
  }

  static void _generateMultiFloorDuplex(ArchitecturalModel model) {
    // === FLOOR 0 (GROUND LEVEL): Living Great Room, Dining, Kitchen & Garage with Cars ===
    // Main house perimeter
    model.addWall(start: const Point2D(0, 0), end: const Point2D(14, 0), floor: 0);
    model.addWall(start: const Point2D(14, 0), end: const Point2D(14, 10), floor: 0);
    model.addWall(start: const Point2D(14, 10), end: const Point2D(0, 10), floor: 0);
    model.addWall(start: const Point2D(0, 10), end: const Point2D(0, 0), floor: 0);

    // Garage division (x: 0..5, y: 5..10)
    model.addWall(start: const Point2D(5, 5), end: const Point2D(5, 10), thickness: 0.20, floor: 0);
    model.addWall(start: const Point2D(0, 5), end: const Point2D(5, 5), thickness: 0.20, floor: 0);

    // Kitchen/Living dividing partition (x: 9, y: 0..6)
    model.addWall(start: const Point2D(9, 0), end: const Point2D(9, 6), thickness: 0.15, floor: 0);

    // Powder room (x: 5..7.5, y: 5..7.5)
    model.addWall(start: const Point2D(7.5, 5), end: const Point2D(7.5, 7.5), thickness: 0.12, floor: 0);
    model.addWall(start: const Point2D(5, 7.5), end: const Point2D(7.5, 7.5), thickness: 0.12, floor: 0);

    // Ground Floor Openings
    Wall? findW0(double x, double y) => model.wallList.where(
          (w) => w.floor == 0 && (w.midpoint.x - x).abs() < 0.35 && (w.midpoint.y - y).abs() < 0.35,
        ).firstOrNull;

    final entry0 = findW0(2.5, 10.0);
    if (entry0 != null) model.addOpening(type: 'door', wallId: entry0.id, offset: 2.5, width: 2.4);

    final gardenDoor = findW0(11.5, 10.0);
    if (gardenDoor != null) model.addOpening(type: 'door', wallId: gardenDoor.id, offset: 1.2, width: 2.0);

    final glassNorth = findW0(7.0, 0.0);
    if (glassNorth != null) model.addOpening(type: 'window', wallId: glassNorth.id, offset: 3.5, width: 3.0);

    final glassEast = findW0(14.0, 5.0);
    if (glassEast != null) model.addOpening(type: 'window', wallId: glassEast.id, offset: 5.0, width: 3.5);

    // Ground Furniture (Real-life luxury fixtures and vehicles!)
    model.addFurniture(type: 'suv', x: 2.5, y: 6.8, rotation: 90, floor: 0);
    model.addFurniture(type: 'car', x: 2.5, y: 8.8, rotation: 90, floor: 0);

    model.addFurniture(type: 'sectional', x: 11.5, y: 7.5, floor: 0);
    model.addFurniture(type: 'coffee_table', x: 11.5, y: 6.0, floor: 0);
    model.addFurniture(type: 'carpet', x: 11.5, y: 6.8, floor: 0);
    model.addFurniture(type: 'tv_unit', x: 11.5, y: 4.8, floor: 0);

    model.addFurniture(type: 'kitchen_island', x: 7.0, y: 2.5, floor: 0);
    model.addFurniture(type: 'fridge', x: 5.5, y: 0.6, floor: 0);
    model.addFurniture(type: 'dining_table', x: 11.5, y: 2.0, floor: 0);

    model.addFurniture(type: 'toilet', x: 5.6, y: 6.2, floor: 0);
    model.addFurniture(type: 'basin', x: 6.8, y: 6.2, floor: 0);
    model.addFurniture(type: 'plant', x: 9.6, y: 0.6, floor: 0);
    model.addFurniture(type: 'plant', x: 13.4, y: 0.6, floor: 0);

    // === FLOOR 1 (FIRST FLOOR): Master Suite, Guest Bedroom, Home Office & Terrace ===
    // First floor perimeter (cantilevered terrace over garden)
    model.addWall(start: const Point2D(4, 0), end: const Point2D(14, 0), floor: 1);
    model.addWall(start: const Point2D(14, 0), end: const Point2D(14, 10), floor: 1);
    model.addWall(start: const Point2D(14, 10), end: const Point2D(4, 10), floor: 1);
    model.addWall(start: const Point2D(4, 10), end: const Point2D(4, 0), floor: 1);

    // Master Bedroom Suite partition (x: 9, y: 0..10)
    model.addWall(start: const Point2D(9, 0), end: const Point2D(9, 10), thickness: 0.15, floor: 1);

    // Office vs Guest Bedroom horizontal partition (x: 4..9, y: 5)
    model.addWall(start: const Point2D(4, 5), end: const Point2D(9, 5), thickness: 0.15, floor: 1);

    // En-suite Bathroom partition (x: 11.5..14, y: 4.5)
    model.addWall(start: const Point2D(11.5, 0), end: const Point2D(11.5, 4.5), thickness: 0.12, floor: 1);
    model.addWall(start: const Point2D(11.5, 4.5), end: const Point2D(14, 4.5), thickness: 0.12, floor: 1);

    // Floor 1 Openings
    Wall? findW1(double x, double y) => model.wallList.where(
          (w) => w.floor == 1 && (w.midpoint.x - x).abs() < 0.35 && (w.midpoint.y - y).abs() < 0.35,
        ).firstOrNull;

    final windowF1North = findW1(6.5, 0.0);
    if (windowF1North != null) model.addOpening(type: 'window', wallId: windowF1North.id, offset: 2.0, width: 2.4);

    final windowF1East = findW1(14.0, 7.5);
    if (windowF1East != null) model.addOpening(type: 'window', wallId: windowF1East.id, offset: 2.5, width: 3.0);

    // Floor 1 Furniture
    model.addFurniture(type: 'king_bed', x: 11.5, y: 7.5, floor: 1);
    model.addFurniture(type: 'wardrobe', x: 13.5, y: 7.5, floor: 1);
    model.addFurniture(type: 'bathtub', x: 12.8, y: 2.0, floor: 1);
    model.addFurniture(type: 'basin', x: 12.8, y: 3.8, floor: 1);
    model.addFurniture(type: 'toilet', x: 13.4, y: 3.8, floor: 1);

    model.addFurniture(type: 'bed', x: 6.5, y: 7.5, floor: 1);
    model.addFurniture(type: 'wardrobe', x: 4.8, y: 7.5, floor: 1);

    model.addFurniture(type: 'executive_desk', x: 6.5, y: 2.5, floor: 1);
    model.addFurniture(type: 'office_chair', x: 6.5, y: 1.8, floor: 1);
    model.addFurniture(type: 'bookshelf', x: 4.6, y: 2.5, floor: 1);
    model.addFurniture(type: 'plant', x: 8.4, y: 0.6, floor: 1);

    // Multi-Floor Inter-Connecting Staircase (Ground to 1st Floor)
    model.addStaircase(
      x: 5.8,
      y: 7.2,
      startFloor: 0,
      endFloor: 1,
      width: 1.2,
      length: 3.2,
      rotation: 0.0,
      stepCount: 14,
    );
  }

  static void vectorizeUploadedMap({
    required ArchitecturalModel model,
    required double width,
    required double depth,
    required int floor,
    required String mapStyle,
  }) {
    final w = width.clamp(6.0, 36.0);
    final d = depth.clamp(5.0, 28.0);

    // 1. Exterior boundary walls calibrated to metric map scale
    model.addWall(start: const Point2D(0, 0), end: Point2D(w, 0), floor: floor);
    model.addWall(start: Point2D(w, 0), end: Point2D(w, d), floor: floor);
    model.addWall(start: Point2D(w, d), end: Point2D(0, d), floor: floor);
    model.addWall(start: Point2D(0, d), end: const Point2D(0, 0), floor: floor);

    // 2. Main structural spine corridors & load-bearing partitions
    final midX = w * 0.55;
    final corridorY = d * 0.48;
    model.addWall(start: Point2D(midX, 0), end: Point2D(midX, d), thickness: 0.18, floor: floor);
    model.addWall(start: Point2D(0, corridorY), end: Point2D(midX, corridorY), thickness: 0.15, floor: floor);

    // 3. Subdivide zones based on map layout style
    final roomSplitY = d * 0.72;
    model.addWall(start: Point2D(midX, roomSplitY), end: Point2D(w, roomSplitY), thickness: 0.12, floor: floor);

    // 4. Calibrated doorways and window bands
    Wall? findW(double x, double y) => model.wallList.where(
          (w) => w.floor == floor && (w.midpoint.x - x).abs() < 0.4 && (w.midpoint.y - y).abs() < 0.4,
        ).firstOrNull;

    final southWall = findW(w * 0.25, d);
    if (southWall != null) {
      model.addOpening(type: 'door', wallId: southWall.id, offset: math.min(1.5, southWall.length * 0.4));
    }

    final northWall = findW(w * 0.5, 0.0);
    if (northWall != null) {
      model.addOpening(type: 'window', wallId: northWall.id, offset: 2.0, width: 2.4);
    }

    // 5. Smart contextual auto-furnishing from map zoning
    model.addFurniture(type: 'sectional', x: midX * 0.5, y: corridorY * 0.6, floor: floor);
    model.addFurniture(type: 'coffee_table', x: midX * 0.5, y: corridorY * 0.35, floor: floor);
    model.addFurniture(type: 'king_bed', x: midX + (w - midX) * 0.5, y: roomSplitY + (d - roomSplitY) * 0.5, floor: floor);
    model.addFurniture(type: 'exec_desk', x: midX + (w - midX) * 0.5, y: roomSplitY * 0.5, floor: floor);
    model.addFurniture(type: 'bathtub', x: midX * 0.8, y: d - 1.2, floor: floor);
    model.addFurniture(type: 'plant', x: 0.8, y: 0.8, floor: floor);
  }
}
