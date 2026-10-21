import 'package:flutter_test/flutter_test.dart';
import 'package:gesture_architect_flutter/main.dart';
import 'package:gesture_architect_flutter/models/geometry.dart';
import 'package:gesture_architect_flutter/models/entities.dart';
import 'package:gesture_architect_flutter/models/architectural_model.dart';
import 'package:gesture_architect_flutter/services/cad_exporter.dart';

void main() {
  test('ArchitecturalModel addWall, room detection, and sample test', () {
    final model = ArchitecturalModel();
    model.loadSample();

    expect(model.wallList.length, greaterThanOrEqualTo(5));
    expect(model.openingList.length, greaterThanOrEqualTo(4));
    expect(model.furnitureList.length, greaterThanOrEqualTo(5));
    expect(model.rooms.length, greaterThanOrEqualTo(2));
  });

  test('Geometry snapping and angle calculation', () {
    final p = Point2D(1.23, 4.56);
    final snapped = snapToGrid(p, 0.25);
    expect(snapped.x, 1.25);
    expect(snapped.y, 4.50);

    final anchor = Point2D(0, 0);
    final target = Point2D(3.2, 0.4);
    final ortho = snapAngle(anchor, target, stepDeg: 90.0);
    expect(ortho.y, closeTo(0.0, 1e-4));
  });

  test('WalkthroughCharacter wall collision prevents walking through solid walls', () {
    final char = WalkthroughCharacter(x: 2.0, y: 1.0, z: 0.0, yaw: 0.0);
    final wall = Wall(id: 'w1', start: const Point2D(0, 2.0), end: const Point2D(5.0, 2.0), thickness: 0.2);

    // Heading north towards wall at y = 2.0.
    char.moveWithCollision(
      forwardDist: 1.0, // Tries to reach y = 2.0
      strafeDist: 0.0,
      walls: [wall],
      openings: [],
      activeFloor: 0,
    );

    // Wall collision threshold is wall.thickness/2 + collisionRadius = 0.1 + 0.32 = 0.42.
    // Character should be blocked and not reach y >= 1.68!
    expect(char.y, lessThan(1.68));
  });

  test('Staircase navigation and CAD DXF/OBJ Export', () {
    final model = ArchitecturalModel();
    model.loadSample();
    model.addStaircase(x: 2.0, y: 2.0, startFloor: 0, endFloor: 1);

    expect(model.staircaseList.length, 1);

    final dxf = CadExporter.exportToDxf(model);
    expect(dxf.contains('SECTION'), isTrue);
    expect(dxf.contains('A-WALL'), isTrue);
    expect(dxf.contains('A-STAI'), isTrue);

    final obj = CadExporter.exportToObj(model);
    expect(obj.contains('# Gesture Architect 3D BIM Model'), isTrue);
    expect(obj.contains('v '), isTrue);
    expect(obj.contains('f '), isTrue);
  });

  testWidgets('GestureArchitectApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const GestureArchitectApp());
    await tester.pump();

    expect(find.text('GESTURE ARCHITECT'), findsOneWidget);
    expect(find.text('WALL'), findsOneWidget);
    expect(find.text('ROOM'), findsOneWidget);
    expect(find.text('FURNITURE'), findsOneWidget);
  });
}
