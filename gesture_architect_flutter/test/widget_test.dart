import 'package:flutter_test/flutter_test.dart';
import 'package:gesture_architect_flutter/main.dart';
import 'package:gesture_architect_flutter/models/geometry.dart';
import 'package:gesture_architect_flutter/models/architectural_model.dart';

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

  testWidgets('GestureArchitectApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const GestureArchitectApp());
    await tester.pump();

    expect(find.text('GESTURE ARCHITECT'), findsOneWidget);
    expect(find.text('WALL'), findsOneWidget);
    expect(find.text('ROOM'), findsOneWidget);
    expect(find.text('FURNITURE'), findsOneWidget);
  });
}
