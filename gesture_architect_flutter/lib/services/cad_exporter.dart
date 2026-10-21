import 'dart:math' as math;
import '../models/geometry.dart';
import '../models/architectural_model.dart';
import '../models/entities.dart';

class CadExporter {
  /// Generates AutoCAD R12/2000 standard ASCII DXF floor plan.
  static String exportToDxf(ArchitecturalModel model, {int? floorFilter}) {
    final sb = StringBuffer();

    // 1. HEADER
    sb.writeln('0\nSECTION\n2\nHEADER');
    sb.writeln('9\n\$ACADVER\n1\nAC1009'); // AutoCAD R11/R12 ASCII DXF
    sb.writeln('9\n\$INSUNITS\n70\n6'); // Metres
    sb.writeln('0\nENDSEC');

    // 2. TABLES (Layers)
    sb.writeln('0\nSECTION\n2\nTABLES');
    sb.writeln('0\nTABLE\n2\nLAYER\n70\n6');

    void writeLayer(String name, int color) {
      sb.writeln('0\nLAYER\n2\n$name\n70\n0\n62\n$color\n6\nCONTINUOUS');
    }

    writeLayer('A-WALL', 7); // White / Black
    writeLayer('A-DOOR', 1); // Red
    writeLayer('A-GLAZ', 4); // Cyan
    writeLayer('A-ROOM', 3); // Green
    writeLayer('A-FURN', 5); // Blue
    writeLayer('A-STAI', 6); // Magenta
    sb.writeln('0\nENDTAB');
    sb.writeln('0\nENDSEC');

    // 3. ENTITIES
    sb.writeln('0\nSECTION\n2\nENTITIES');

    void writeLine(String layer, double x1, double y1, double x2, double y2) {
      sb.writeln('0\nLINE\n8\n$layer');
      sb.writeln('10\n${x1.toStringAsFixed(4)}');
      sb.writeln('20\n${(-y1).toStringAsFixed(4)}');
      sb.writeln('30\n0.0');
      sb.writeln('11\n${x2.toStringAsFixed(4)}');
      sb.writeln('21\n${(-y2).toStringAsFixed(4)}');
      sb.writeln('31\n0.0');
    }

    void writeText(String layer, double x, double y, double height, String text) {
      sb.writeln('0\nTEXT\n8\n$layer');
      sb.writeln('10\n${x.toStringAsFixed(4)}');
      sb.writeln('20\n${(-y).toStringAsFixed(4)}');
      sb.writeln('30\n0.0');
      sb.writeln('40\n${height.toStringAsFixed(4)}');
      sb.writeln('1\n$text');
    }

    final walls = floorFilter != null
        ? model.wallList.where((w) => w.floor == floorFilter).toList()
        : model.wallList;

    // Walls (outline with thickness)
    for (final wall in walls) {
      final norm = wall.normal;
      final halfThick = wall.thickness / 2.0;

      final p1 = Point2D(wall.start.x + norm.x * halfThick, wall.start.y + norm.y * halfThick);
      final p2 = Point2D(wall.end.x + norm.x * halfThick, wall.end.y + norm.y * halfThick);
      final p3 = Point2D(wall.end.x - norm.x * halfThick, wall.end.y - norm.y * halfThick);
      final p4 = Point2D(wall.start.x - norm.x * halfThick, wall.start.y - norm.y * halfThick);

      writeLine('A-WALL', p1.x, p1.y, p2.x, p2.y);
      writeLine('A-WALL', p2.x, p2.y, p3.x, p3.y);
      writeLine('A-WALL', p3.x, p3.y, p4.x, p4.y);
      writeLine('A-WALL', p4.x, p4.y, p1.x, p1.y);
    }

    // Openings (Doors & Windows)
    final openings = floorFilter != null
        ? model.openingList.where((o) => o.floor == floorFilter).toList()
        : model.openingList;

    for (final op in openings) {
      final wall = model.getWall(op.wallId);
      if (wall == null) continue;

      final dir = wall.direction;
      final norm = wall.normal;
      final halfThick = wall.thickness / 2.0;

      final centerDist = op.offset;
      final pCenter = Point2D(wall.start.x + dir.x * centerDist, wall.start.y + dir.y * centerDist);

      final pStart = Point2D(pCenter.x - dir.x * (op.width / 2.0), pCenter.y - dir.y * (op.width / 2.0));
      final pEnd = Point2D(pCenter.x + dir.x * (op.width / 2.0), pCenter.y + dir.y * (op.width / 2.0));

      final layer = op.type == 'door' ? 'A-DOOR' : 'A-GLAZ';

      // Jamb cuts
      writeLine(layer, pStart.x + norm.x * halfThick, pStart.y + norm.y * halfThick,
          pStart.x - norm.x * halfThick, pStart.y - norm.y * halfThick);
      writeLine(layer, pEnd.x + norm.x * halfThick, pEnd.y + norm.y * halfThick,
          pEnd.x - norm.x * halfThick, pEnd.y - norm.y * halfThick);

      if (op.type == 'door') {
        // Door leaf line
        final swingMult = op.swing == 'out' ? -1.0 : 1.0;
        final pSwing = Point2D(pStart.x + norm.x * op.width * swingMult, pStart.y + norm.y * op.width * swingMult);
        writeLine('A-DOOR', pStart.x, pStart.y, pSwing.x, pSwing.y);
        writeLine('A-DOOR', pSwing.x, pSwing.y, pEnd.x, pEnd.y);
      } else {
        // Window glass panes
        writeLine('A-GLAZ', pStart.x, pStart.y, pEnd.x, pEnd.y);
      }
    }

    // Staircases
    final stairs = floorFilter != null
        ? model.staircaseList.where((s) => s.startFloor == floorFilter || s.endFloor == floorFilter).toList()
        : model.staircaseList;

    for (final stair in stairs) {
      final corners = stair.corners();
      for (int i = 0; i < 4; i++) {
        writeLine('A-STAI', corners[i].x, corners[i].y, corners[(i + 1) % 4].x, corners[(i + 1) % 4].y);
      }
      // Treads
      final rad = (stair.rotation * math.pi) / 180.0;
      final stepStep = stair.length / stair.stepCount;
      final forward = Point2D(-math.sin(rad), math.cos(rad));
      final right = Point2D(math.cos(rad), math.sin(rad));
      for (int i = 1; i < stair.stepCount; i++) {
        final treadCenter = Point2D(stair.x + forward.x * (i * stepStep), stair.y + forward.y * (i * stepStep));
        final tLeft = Point2D(treadCenter.x - right.x * (stair.width / 2), treadCenter.y - right.y * (stair.width / 2));
        final tRight = Point2D(treadCenter.x + right.x * (stair.width / 2), treadCenter.y + right.y * (stair.width / 2));
        writeLine('A-STAI', tLeft.x, tLeft.y, tRight.x, tRight.y);
      }
      writeText('A-STAI', stair.x, stair.y, 0.25, 'UP ${stair.stepCount} RISERS');
    }

    // Furniture
    final furniture = floorFilter != null
        ? model.furnitureList.where((f) => f.floor == floorFilter).toList()
        : model.furnitureList;

    for (final furn in furniture) {
      final corners = furn.corners();
      for (int i = 0; i < 4; i++) {
        writeLine('A-FURN', corners[i].x, corners[i].y, corners[(i + 1) % 4].x, corners[(i + 1) % 4].y);
      }
      writeText('A-FURN', furn.x, furn.y, 0.2, furn.type.toUpperCase());
    }

    // Rooms (Centroid labels with square meters)
    final rooms = floorFilter != null
        ? model.rooms.where((r) => r.floor == floorFilter).toList()
        : model.rooms;

    for (final room in rooms) {
      final c = room.centroid;
      writeText('A-ROOM', c.x, c.y + 0.2, 0.35, room.name);
      writeText('A-ROOM', c.x, c.y - 0.2, 0.25, '${room.area.toStringAsFixed(1)} m²');
    }

    sb.writeln('0\nENDSEC');
    sb.writeln('0\nEOF');
    return sb.toString();
  }

  /// Generates a standard Wavefront OBJ 3D Model with vertical multi-floor stacking.
  static String exportToObj(ArchitecturalModel model) {
    final sb = StringBuffer();
    sb.writeln('# Gesture Architect 3D BIM Model');
    sb.writeln('# Exported Wavefront OBJ');
    sb.writeln('mtllib gesture_architect.mtl');

    int vertexIndex = 1;

    void writeBox(double xMin, double xMax, double yMin, double yMax, double zMin, double zMax, String groupName) {
      sb.writeln('\ng $groupName');
      // 8 vertices
      sb.writeln('v $xMin $zMin $yMin'); // 1
      sb.writeln('v $xMax $zMin $yMin'); // 2
      sb.writeln('v $xMax $zMin $yMax'); // 3
      sb.writeln('v $xMin $zMin $yMax'); // 4
      sb.writeln('v $xMin $zMax $yMin'); // 5
      sb.writeln('v $xMax $zMax $yMin'); // 6
      sb.writeln('v $xMax $zMax $yMax'); // 7
      sb.writeln('v $xMin $zMax $yMax'); // 8

      final b = vertexIndex;
      vertexIndex += 8;

      // 6 faces
      sb.writeln('f ${b + 0} ${b + 1} ${b + 2} ${b + 3}'); // bottom
      sb.writeln('f ${b + 4} ${b + 7} ${b + 6} ${b + 5}'); // top
      sb.writeln('f ${b + 0} ${b + 4} ${b + 5} ${b + 1}'); // front
      sb.writeln('f ${b + 2} ${b + 6} ${b + 7} ${b + 3}'); // back
      sb.writeln('f ${b + 0} ${b + 3} ${b + 7} ${b + 4}'); // left
      sb.writeln('f ${b + 1} ${b + 5} ${b + 6} ${b + 2}'); // right
    }

    // Floors Slabs
    for (final floor in model.floors) {
      final elev = floor.elevation;
      final floorWalls = model.wallList.where((w) => w.floor == floor.level).toList();
      if (floorWalls.isEmpty) continue;

      double minX = double.infinity, maxX = -double.infinity;
      double minY = double.infinity, maxY = -double.infinity;
      for (final w in floorWalls) {
        minX = math.min(minX, math.min(w.start.x, w.end.x));
        maxX = math.max(maxX, math.max(w.start.x, w.end.x));
        minY = math.min(minY, math.min(w.start.y, w.end.y));
        maxY = math.max(maxY, math.max(w.start.y, w.end.y));
      }
      writeBox(minX - 0.5, maxX + 0.5, minY - 0.5, maxY + 0.5, elev - 0.25, elev, 'FloorSlab_${floor.level}');
    }

    // Walls
    for (final wall in model.wallList) {
      final floorDef = model.floors.firstWhere((f) => f.level == wall.floor,
          orElse: () => FloorLevel(level: wall.floor, name: 'F', elevation: wall.floor * 3.0));
      final zBase = floorDef.elevation;
      final zTop = zBase + wall.height;

      final norm = wall.normal;
      final halfThick = wall.thickness / 2.0;

      final p1 = Point2D(wall.start.x + norm.x * halfThick, wall.start.y + norm.y * halfThick);
      final p2 = Point2D(wall.end.x + norm.x * halfThick, wall.end.y + norm.y * halfThick);
      final p3 = Point2D(wall.end.x - norm.x * halfThick, wall.end.y - norm.y * halfThick);
      final p4 = Point2D(wall.start.x - norm.x * halfThick, wall.start.y - norm.y * halfThick);

      sb.writeln('\ng Wall_${wall.id}');
      sb.writeln('v ${p1.x} $zBase ${p1.y}');
      sb.writeln('v ${p2.x} $zBase ${p2.y}');
      sb.writeln('v ${p3.x} $zBase ${p3.y}');
      sb.writeln('v ${p4.x} $zBase ${p4.y}');
      sb.writeln('v ${p1.x} $zTop ${p1.y}');
      sb.writeln('v ${p2.x} $zTop ${p2.y}');
      sb.writeln('v ${p3.x} $zTop ${p3.y}');
      sb.writeln('v ${p4.x} $zTop ${p4.y}');

      final b = vertexIndex;
      vertexIndex += 8;

      sb.writeln('f ${b + 0} ${b + 1} ${b + 2} ${b + 3}');
      sb.writeln('f ${b + 4} ${b + 7} ${b + 6} ${b + 5}');
      sb.writeln('f ${b + 0} ${b + 4} ${b + 5} ${b + 1}');
      sb.writeln('f ${b + 2} ${b + 6} ${b + 7} ${b + 3}');
      sb.writeln('f ${b + 0} ${b + 3} ${b + 7} ${b + 4}');
      sb.writeln('f ${b + 1} ${b + 5} ${b + 6} ${b + 2}');
    }

    // Staircases
    for (final stair in model.staircaseList) {
      final startFloor = model.floors.firstWhere((f) => f.level == stair.startFloor,
          orElse: () => FloorLevel(level: stair.startFloor, name: 'F', elevation: stair.startFloor * 3.0));
      final endFloor = model.floors.firstWhere((f) => f.level == stair.endFloor,
          orElse: () => FloorLevel(level: stair.endFloor, name: 'F', elevation: stair.endFloor * 3.0));

      final rad = (stair.rotation * math.pi) / 180.0;
      final stepStep = stair.length / stair.stepCount;
      final stepH = (endFloor.elevation - startFloor.elevation) / stair.stepCount;
      final forward = Point2D(-math.sin(rad), math.cos(rad));
      final right = Point2D(math.cos(rad), math.sin(rad));

      for (int i = 0; i < stair.stepCount; i++) {
        final stepCenter = Point2D(stair.x + forward.x * (i * stepStep), stair.y + forward.y * (i * stepStep));
        final zStep = startFloor.elevation + i * stepH;

        final p1 = Point2D(stepCenter.x - right.x * (stair.width / 2), stepCenter.y - right.y * (stair.width / 2));
        final p2 = Point2D(stepCenter.x + right.x * (stair.width / 2), stepCenter.y + right.y * (stair.width / 2));
        final p3 = Point2D(p2.x + forward.x * stepStep, p2.y + forward.y * stepStep);
        final p4 = Point2D(p1.x + forward.x * stepStep, p1.y + forward.y * stepStep);

        sb.writeln('\ng StairStep_${stair.id}_$i');
        sb.writeln('v ${p1.x} $zStep ${p1.y}');
        sb.writeln('v ${p2.x} $zStep ${p2.y}');
        sb.writeln('v ${p3.x} $zStep ${p3.y}');
        sb.writeln('v ${p4.x} $zStep ${p4.y}');
        sb.writeln('v ${p1.x} ${zStep + stepH} ${p1.y}');
        sb.writeln('v ${p2.x} ${zStep + stepH} ${p2.y}');
        sb.writeln('v ${p3.x} ${zStep + stepH} ${p3.y}');
        sb.writeln('v ${p4.x} ${zStep + stepH} ${p4.y}');

        final b = vertexIndex;
        vertexIndex += 8;

        sb.writeln('f ${b + 0} ${b + 1} ${b + 2} ${b + 3}');
        sb.writeln('f ${b + 4} ${b + 7} ${b + 6} ${b + 5}');
        sb.writeln('f ${b + 0} ${b + 4} ${b + 5} ${b + 1}');
        sb.writeln('f ${b + 2} ${b + 6} ${b + 7} ${b + 3}');
        sb.writeln('f ${b + 0} ${b + 3} ${b + 7} ${b + 4}');
        sb.writeln('f ${b + 1} ${b + 5} ${b + 6} ${b + 2}');
      }
    }

    // Furniture
    for (final furn in model.furnitureList) {
      final floorDef = model.floors.firstWhere((f) => f.level == furn.floor,
          orElse: () => FloorLevel(level: furn.floor, name: 'F', elevation: furn.floor * 3.0));
      final zBase = floorDef.elevation;
      final zTop = zBase + furn.h;

      final corners = furn.corners();
      sb.writeln('\ng Furniture_${furn.id}_${furn.type}');
      sb.writeln('v ${corners[0].x} $zBase ${corners[0].y}');
      sb.writeln('v ${corners[1].x} $zBase ${corners[1].y}');
      sb.writeln('v ${corners[2].x} $zBase ${corners[2].y}');
      sb.writeln('v ${corners[3].x} $zBase ${corners[3].y}');
      sb.writeln('v ${corners[0].x} $zTop ${corners[0].y}');
      sb.writeln('v ${corners[1].x} $zTop ${corners[1].y}');
      sb.writeln('v ${corners[2].x} $zTop ${corners[2].y}');
      sb.writeln('v ${corners[3].x} $zTop ${corners[3].y}');

      final b = vertexIndex;
      vertexIndex += 8;

      sb.writeln('f ${b + 0} ${b + 1} ${b + 2} ${b + 3}');
      sb.writeln('f ${b + 4} ${b + 7} ${b + 6} ${b + 5}');
      sb.writeln('f ${b + 0} ${b + 4} ${b + 5} ${b + 1}');
      sb.writeln('f ${b + 2} ${b + 6} ${b + 7} ${b + 3}');
      sb.writeln('f ${b + 0} ${b + 3} ${b + 7} ${b + 4}');
      sb.writeln('f ${b + 1} ${b + 5} ${b + 6} ${b + 2}');
    }

    return sb.toString();
  }
}
