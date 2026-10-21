import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/geometry.dart';
import '../models/entities.dart';
import '../models/architectural_model.dart';
import '../models/app_state.dart';
import '../models/viewport.dart';
import '../models/gesture_event.dart';

class FloorPlanPainter extends CustomPainter {
  final ArchitecturalModel model;
  final AppState state;
  final PlanViewport viewport;
  final GestureCursor? handCursor;
  final Point2D? currentWallStart;
  final Point2D? currentWallEnd;
  final Point2D? currentRoomStart;
  final Point2D? currentRoomEnd;
  final Point2D? ghostPosition;

  FloorPlanPainter({
    required this.model,
    required this.state,
    required this.viewport,
    this.handCursor,
    this.currentWallStart,
    this.currentWallEnd,
    this.currentRoomStart,
    this.currentRoomEnd,
    this.ghostPosition,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final theme = state.currentTheme;

    _drawGrid(canvas, size, theme);
    _drawMapOverlay(canvas, theme);
    _drawRooms(canvas, theme);
    _drawWalls(canvas, theme);
    _drawOpenings(canvas, theme);
    _drawStaircases(canvas, theme);
    _drawFurniture(canvas, theme);
    _drawActiveDrafts(canvas, theme);
    _drawGhost(canvas, theme);
    _drawCalibrationHandles(canvas, theme);
    _drawWalkthroughAvatar(canvas, theme);
    _drawHandCursor(canvas, size);
  }

  void _drawMapOverlay(Canvas canvas, HouseStyleTheme theme) {
    final overlay = state.mapOverlay;
    if (overlay == null || !overlay.visible) return;

    final pTopLeft = viewport.toScreen(Point2D(overlay.x, overlay.y));
    final pBotRight = viewport.toScreen(Point2D(overlay.x + overlay.width, overlay.y + overlay.height));
    final rect = Rect.fromPoints(pTopLeft, pBotRight);

    // Draw blueprint watermark card with technical drafting border
    final bgPaint = Paint()
      ..color = const Color(0xFF0D233A).withValues(alpha: overlay.opacity * 0.4)
      ..style = PaintingStyle.fill;
    canvas.drawRect(rect, bgPaint);

    final borderPaint = Paint()
      ..color = const Color(0xFF00E5FF).withValues(alpha: overlay.opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRect(rect, borderPaint);

    // Technical crosshairs & scale marks
    final crossPaint = Paint()
      ..color = const Color(0xFF00E5FF).withValues(alpha: overlay.opacity * 0.5)
      ..strokeWidth = 0.8;
    canvas.drawLine(Offset(rect.left, rect.top), Offset(rect.left + 15, rect.top), crossPaint);
    canvas.drawLine(Offset(rect.left, rect.top), Offset(rect.left, rect.top + 15), crossPaint);
    canvas.drawLine(Offset(rect.right, rect.bottom), Offset(rect.right - 15, rect.bottom), crossPaint);
    canvas.drawLine(Offset(rect.right, rect.bottom), Offset(rect.right, rect.bottom - 15), crossPaint);

    final labelSpan = TextSpan(
      text: 'ARCHITECTURAL MAP OVERLAY [${overlay.width.toStringAsFixed(1)}m × ${overlay.height.toStringAsFixed(1)}m · 1:100]',
      style: TextStyle(
        color: const Color(0xFF00E5FF).withValues(alpha: overlay.opacity * 0.9),
        fontSize: 9,
        fontWeight: FontWeight.bold,
        fontFamily: 'monospace',
        letterSpacing: 0.8,
      ),
    );
    final tp = TextPainter(text: labelSpan, textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, Offset(rect.left + 8, rect.top + 6));
  }

  void _drawGrid(Canvas canvas, Size size, HouseStyleTheme theme) {
    final bgPaint = Paint()..color = theme.canvasBackground;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bgPaint);

    final minorPaint = Paint()
      ..color = theme.minorGridColor
      ..strokeWidth = 1.0;

    final majorPaint = Paint()
      ..color = theme.majorGridColor
      ..strokeWidth = 1.2;

    final topLeft = viewport.toWorld(Offset.zero);
    final botRight = viewport.toWorld(Offset(size.width, size.height));

    final step = state.gridSize;
    final startX = (topLeft.x / step).floor() * step;
    final endX = (botRight.x / step).ceil() * step;
    final startY = (topLeft.y / step).floor() * step;
    final endY = (botRight.y / step).ceil() * step;

    for (double x = startX; x <= endX; x += step) {
      final p1 = viewport.toScreen(Point2D(x, topLeft.y));
      final p2 = viewport.toScreen(Point2D(x, botRight.y));
      final isMajor = (x.abs() % 1.0).abs() < 1e-4;
      canvas.drawLine(p1, p2, isMajor ? majorPaint : minorPaint);
    }

    for (double y = startY; y <= endY; y += step) {
      final p1 = viewport.toScreen(Point2D(topLeft.x, y));
      final p2 = viewport.toScreen(Point2D(botRight.x, y));
      final isMajor = (y.abs() % 1.0).abs() < 1e-4;
      canvas.drawLine(p1, p2, isMajor ? majorPaint : minorPaint);
    }
  }

  void _drawRooms(Canvas canvas, HouseStyleTheme theme) {
    final isBlueprint = theme.style == HouseStyle.blueprint;
    final activeFloor = state.activeFloor;

    for (final room in model.rooms.where((r) => r.floor == activeFloor)) {
      if (room.points.length < 3) continue;

      final path = Path();
      final p0 = viewport.toScreen(room.points.first);
      path.moveTo(p0.dx, p0.dy);
      for (int i = 1; i < room.points.length; i++) {
        final pt = viewport.toScreen(room.points[i]);
        path.lineTo(pt.dx, pt.dy);
      }
      path.close();

      final roomFill = Paint()
        ..color = theme.roomFill.withValues(alpha: isBlueprint ? 0.4 : 0.65)
        ..style = PaintingStyle.fill;
      canvas.drawPath(path, roomFill);

      // Room label & area
      final center = viewport.toScreen(room.centroid);
      final textColor = isBlueprint ? Colors.white : const Color(0xFF222222);
      final subColor = isBlueprint ? const Color(0xFF00E5FF) : const Color(0xFF555555);

      final textSpan = TextSpan(
        children: [
          TextSpan(
            text: '${room.name.toUpperCase()}\n',
            style: TextStyle(
              color: textColor,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
          TextSpan(
            text: '${room.area.toStringAsFixed(1)} m²',
            style: TextStyle(
              color: subColor,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
      final tp = TextPainter(
        text: textSpan,
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
    }
  }

  void _drawWalls(Canvas canvas, HouseStyleTheme theme) {
    final activeFloor = state.activeFloor;

    for (final wall in model.wallList) {
      if (wall.floor != activeFloor) {
        // Draw faint guide for walls on other floors
        final p1 = viewport.toScreen(wall.start);
        final p2 = viewport.toScreen(wall.end);
        final faintPaint = Paint()
          ..color = theme.wallOutline.withValues(alpha: 0.15)
          ..strokeWidth = 1.0;
        canvas.drawLine(p1, p2, faintPaint);
        continue;
      }

      final isSelected = state.selection?.kind == SelectionKind.wall && state.selection?.id == wall.id;
      final p1 = viewport.toScreen(wall.start);
      final p2 = viewport.toScreen(wall.end);
      final thickPx = viewport.metresToPx(wall.thickness);

      final wallColor = isSelected
          ? const Color(0xFF0047FF)
          : (wall.locked ? const Color(0xFF666666) : theme.wallFill);

      // Main wall body
      final wallPaint = Paint()
        ..color = wallColor
        ..strokeWidth = math.max(2.0, thickPx)
        ..strokeCap = theme.isCartoon ? StrokeCap.round : StrokeCap.square;
      canvas.drawLine(p1, p2, wallPaint);

      // Cartoon outline effect
      if (theme.isCartoon) {
        final outlinePaint = Paint()
          ..color = theme.wallOutline
          ..strokeWidth = math.max(3.5, thickPx + 3.0)
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;
        canvas.drawLine(p1, p2, outlinePaint);
        // redraw inner fill over outline
        canvas.drawLine(p1, p2, wallPaint);
      }

      // Dimension text along wall
      final mid = viewport.toScreen(wall.midpoint);
      final lenText = '${wall.length.toStringAsFixed(2)} m';
      final isBlueprint = theme.style == HouseStyle.blueprint;

      final tp = TextPainter(
        text: TextSpan(
          text: lenText,
          style: TextStyle(
            color: isSelected ? const Color(0xFF0047FF) : (isBlueprint ? const Color(0xFF00E5FF) : const Color(0xFF444444)),
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            backgroundColor: theme.canvasBackground.withValues(alpha: 0.85),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final norm = wall.normal;
      final labelOffset = Offset(mid.dx + norm.x * 14, mid.dy + norm.y * 14);
      tp.paint(canvas, Offset(labelOffset.dx - tp.width / 2, labelOffset.dy - tp.height / 2));
    }
  }

  void _drawOpenings(Canvas canvas, HouseStyleTheme theme) {
    final activeFloor = state.activeFloor;

    for (final op in model.openingList.where((o) => o.floor == activeFloor)) {
      final wall = model.getWall(op.wallId);
      if (wall == null) continue;

      final isSelected = state.selection?.kind == SelectionKind.opening && state.selection?.id == op.id;
      final centerWorld = op.centerOnWall(wall);
      final dir = wall.direction;
      final norm = wall.normal;
      final halfW = op.width / 2;

      final startPt = viewport.toScreen(Point2D(centerWorld.x - dir.x * halfW, centerWorld.y - dir.y * halfW));
      final endPt = viewport.toScreen(Point2D(centerWorld.x + dir.x * halfW, centerWorld.y + dir.y * halfW));

      // Cut out opening in wall (draw over wall in background paper color)
      final cutoutPaint = Paint()
        ..color = theme.canvasBackground
        ..strokeWidth = math.max(3.0, viewport.metresToPx(wall.thickness + 0.02))
        ..strokeCap = StrokeCap.butt;
      canvas.drawLine(startPt, endPt, cutoutPaint);

      if (op.type == 'door') {
        final doorPaint = Paint()
          ..color = isSelected ? const Color(0xFF0047FF) : (theme.isCartoon ? const Color(0xFFFF5722) : const Color(0xFFB5562F))
          ..strokeWidth = theme.isCartoon ? 3.0 : 2.0;

        // Swing hinge point and leaf
        final hingePt = op.hinge == 'left' ? startPt : endPt;
        final sign = (op.hinge == 'left' ? 1 : -1) * (op.swing == 'in' ? 1 : -1);
        final leafPt = Offset(
          hingePt.dx + norm.x * viewport.metresToPx(op.width) * sign,
          hingePt.dy + norm.y * viewport.metresToPx(op.width) * sign,
        );

        canvas.drawLine(hingePt, leafPt, doorPaint);

        // Swing arc
        final arcPaint = Paint()
          ..color = (isSelected ? const Color(0xFF0047FF) : const Color(0xFFB5562F)).withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;

        final radius = viewport.metresToPx(op.width);
        final rect = Rect.fromCircle(center: hingePt, radius: radius);
        final baseAngle = math.atan2(endPt.dy - startPt.dy, endPt.dx - startPt.dx);
        final startAngle = op.hinge == 'left' ? baseAngle : baseAngle + math.pi;
        final sweepAngle = (math.pi / 2) * sign;
        canvas.drawArc(rect, startAngle, sweepAngle, false, arcPaint);
      } else {
        // Window (glass panes lines)
        final winPaint = Paint()
          ..color = isSelected ? const Color(0xFF0047FF) : (theme.style == HouseStyle.blueprint ? const Color(0xFF00E5FF) : const Color(0xFF2E86AB))
          ..strokeWidth = 1.6;

        canvas.drawLine(startPt, endPt, winPaint);
        final offsetPx = viewport.metresToPx(0.04);
        canvas.drawLine(
          Offset(startPt.dx + norm.x * offsetPx, startPt.dy + norm.y * offsetPx),
          Offset(endPt.dx + norm.x * offsetPx, endPt.dy + norm.y * offsetPx),
          winPaint,
        );
        canvas.drawLine(
          Offset(startPt.dx - norm.x * offsetPx, startPt.dy - norm.y * offsetPx),
          Offset(endPt.dx - norm.x * offsetPx, endPt.dy - norm.y * offsetPx),
          winPaint,
        );
      }
    }
  }

  void _drawFurniture(Canvas canvas, HouseStyleTheme theme) {
    final activeFloor = state.activeFloor;

    for (final f in model.furnitureList.where((f) => f.floor == activeFloor)) {
      final isSelected = state.selection?.kind == SelectionKind.furniture && state.selection?.id == f.id;
      final def = kFurnitureDefs[f.type];
      final color = isSelected ? const Color(0xFF0047FF) : (def?.color ?? const Color(0xFFA8794A));

      final corners = f.corners().map((c) => viewport.toScreen(c)).toList();
      final path = Path()..moveTo(corners[0].dx, corners[0].dy);
      for (int i = 1; i < corners.length; i++) {
        path.lineTo(corners[i].dx, corners[i].dy);
      }
      path.close();

      final fillPaint = Paint()
        ..color = color.withValues(alpha: theme.style == HouseStyle.blueprint ? 0.35 : 0.75)
        ..style = PaintingStyle.fill;
      canvas.drawPath(path, fillPaint);

      final strokePaint = Paint()
        ..color = isSelected ? const Color(0xFF0047FF) : (theme.isCartoon ? Colors.black : const Color(0xFF2A2D34))
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? 2.8 : (theme.isCartoon ? 2.0 : 1.2);
      canvas.drawPath(path, strokePaint);

      // Detail symbols for specific real-life furniture
      _drawFurnitureDetails(canvas, f, corners, color, theme);

      // Label
      final center = viewport.toScreen(f.position);
      final labelColor = theme.style == HouseStyle.blueprint ? Colors.white : const Color(0xFF1E2024);
      final tp = TextPainter(
        text: TextSpan(
          text: (def?.label ?? f.type).toUpperCase(),
          style: TextStyle(
            color: isSelected ? const Color(0xFF0047FF) : labelColor,
            fontSize: 8.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
    }
  }

  void _drawFurnitureDetails(Canvas canvas, Furniture f, List<Offset> corners, Color color, HouseStyleTheme theme) {
    final center = viewport.toScreen(f.position);
    final wPx = viewport.metresToPx(f.w);
    final dPx = viewport.metresToPx(f.d);

    if (f.type == 'plant') {
      final pPaint = Paint()
        ..color = const Color(0xFF2E7D32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      canvas.drawCircle(center, math.min(wPx, dPx) * 0.45, pPaint);
      canvas.drawCircle(center, math.min(wPx, dPx) * 0.25, pPaint);
    } else if (f.type == 'bathtub' || f.type == 'jacuzzi') {
      final tubPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: center, width: wPx * 0.8, height: dPx * 0.75), const Radius.circular(8)),
        tubPaint,
      );
    } else if (f.type == 'toilet') {
      final tPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas.drawCircle(center, math.min(wPx, dPx) * 0.35, tPaint);
    } else if (f.type == 'fireplace') {
      final fPaint = Paint()
        ..color = const Color(0xFFFF5722).withValues(alpha: 0.6)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(center, math.min(wPx, dPx) * 0.3, fPaint);
    }
  }

  void _drawStaircases(Canvas canvas, HouseStyleTheme theme) {
    final activeFloor = state.activeFloor;
    final staircases = model.staircaseList.where(
      (s) => s.startFloor == activeFloor || s.endFloor == activeFloor,
    );

    for (final s in staircases) {
      final isStartFloor = s.startFloor == activeFloor;
      final corners = s.corners().map((p) => viewport.toScreen(p)).toList();

      final bgPaint = Paint()
        ..color = (theme.style == HouseStyle.blueprint ? const Color(0xFF0F2642) : const Color(0xFFE4DFD3)).withValues(alpha: 0.9)
        ..style = PaintingStyle.fill;

      final path = Path()..moveTo(corners[0].dx, corners[0].dy);
      for (int i = 1; i < corners.length; i++) {
        path.lineTo(corners[i].dx, corners[i].dy);
      }
      path.close();
      canvas.drawPath(path, bgPaint);

      final borderPaint = Paint()
        ..color = isStartFloor ? const Color(0xFF1E2024) : const Color(0xFF888B94)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawPath(path, borderPaint);

      // Treads
      final rad = (s.rotation * math.pi) / 180.0;
      final stepStep = s.length / s.stepCount;
      final forward = Point2D(-math.sin(rad), math.cos(rad));
      final right = Point2D(math.cos(rad), math.sin(rad));

      final treadPaint = Paint()
        ..color = isStartFloor ? const Color(0xFF333740) : const Color(0xFFA0A4B0)
        ..strokeWidth = 1.0;

      for (int i = 1; i < s.stepCount; i++) {
        final treadCenter = Point2D(s.x + forward.x * (i * stepStep), s.y + forward.y * (i * stepStep));
        final tLeft = viewport.toScreen(Point2D(treadCenter.x - right.x * (s.width / 2), treadCenter.y - right.y * (s.width / 2)));
        final tRight = viewport.toScreen(Point2D(treadCenter.x + right.x * (s.width / 2), treadCenter.y + right.y * (s.width / 2)));
        canvas.drawLine(tLeft, tRight, treadPaint);
      }

      // Direction Arrow and Label
      final center = viewport.toScreen(Point2D(s.x + forward.x * (s.length / 2), s.y + forward.y * (s.length / 2)));
      final tp = TextPainter(
        text: TextSpan(
          text: isStartFloor ? 'UP ➔ Floor ${s.endFloor}' : 'DN ➔ Floor ${s.startFloor}',
          style: TextStyle(
            color: isStartFloor ? const Color(0xFF0047FF) : const Color(0xFF555555),
            fontSize: 9.5,
            fontWeight: FontWeight.bold,
            backgroundColor: Colors.white70,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
    }
  }

  void _drawActiveDrafts(Canvas canvas, HouseStyleTheme theme) {
    if (currentWallStart != null && currentWallEnd != null) {
      final p1 = viewport.toScreen(currentWallStart!);
      final p2 = viewport.toScreen(currentWallEnd!);
      final draftPaint = Paint()
        ..color = const Color(0xFF28A745)
        ..strokeWidth = math.max(3.0, viewport.metresToPx(state.gridSize))
        ..strokeCap = StrokeCap.square;
      canvas.drawLine(p1, p2, draftPaint);

      final len = currentWallStart!.distanceTo(currentWallEnd!);
      final mid = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
      final tp = TextPainter(
        text: TextSpan(
          text: '${len.toStringAsFixed(2)} m',
          style: const TextStyle(
            color: Color(0xFF28A745),
            fontSize: 12,
            fontWeight: FontWeight.bold,
            backgroundColor: Colors.white,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - 20));
    }

    if (currentRoomStart != null && currentRoomEnd != null) {
      final p1 = viewport.toScreen(currentRoomStart!);
      final p2 = viewport.toScreen(currentRoomEnd!);
      final rect = Rect.fromPoints(p1, p2);

      final fillPaint = Paint()
        ..color = const Color(0xFF28A745).withValues(alpha: 0.2)
        ..style = PaintingStyle.fill;
      canvas.drawRect(rect, fillPaint);

      final borderPaint = Paint()
        ..color = const Color(0xFF28A745)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawRect(rect, borderPaint);

      final w = (currentRoomEnd!.x - currentRoomStart!.x).abs();
      final h = (currentRoomEnd!.y - currentRoomStart!.y).abs();
      final tp = TextPainter(
        text: TextSpan(
          text: '${w.toStringAsFixed(2)} × ${h.toStringAsFixed(2)} m\n${(w * h).toStringAsFixed(1)} m²',
          style: const TextStyle(
            color: Color(0xFF28A745),
            fontSize: 12,
            fontWeight: FontWeight.bold,
            backgroundColor: Colors.white,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2));
    }
  }

  void _drawGhost(Canvas canvas, HouseStyleTheme theme) {
    if (ghostPosition == null) return;
    final pos = viewport.toScreen(ghostPosition!);

    if (state.tool == ActiveTool.furniture) {
      final def = kFurnitureDefs[state.activeFurniture];
      if (def != null) {
        final wPx = viewport.metresToPx(def.width);
        final dPx = viewport.metresToPx(def.depth);
        final rect = Rect.fromCenter(center: pos, width: wPx, height: dPx);

        final ghostPaint = Paint()
          ..color = const Color(0xFF28A745).withValues(alpha: 0.3)
          ..style = PaintingStyle.fill;
        canvas.drawRect(rect, ghostPaint);

        final strokePaint = Paint()
          ..color = const Color(0xFF28A745)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;
        canvas.drawRect(rect, strokePaint);
      }
    } else if (state.tool == ActiveTool.staircase) {
      final wPx = viewport.metresToPx(1.2);
      final dPx = viewport.metresToPx(3.2);
      final rect = Rect.fromCenter(center: pos, width: wPx, height: dPx);

      final ghostPaint = Paint()
        ..color = const Color(0xFF9C27B0).withValues(alpha: 0.3)
        ..style = PaintingStyle.fill;
      canvas.drawRect(rect, ghostPaint);

      final strokePaint = Paint()
        ..color = const Color(0xFF9C27B0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas.drawRect(rect, strokePaint);
    }
  }

  void _drawCalibrationHandles(Canvas canvas, HouseStyleTheme theme) {
    if (!state.isCalibratingMap) return;

    void drawPin(Point2D pt, String label, Color color) {
      final p = viewport.toScreen(pt);
      final pPaint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;
      canvas.drawCircle(p, 6.0, pPaint);

      final ringPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawCircle(p, 6.0, ringPaint);

      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.bold,
            backgroundColor: Colors.black87,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(p.dx + 8, p.dy - 6));
    }

    if (state.calibA != null) {
      drawPin(state.calibA!, 'POINT A (START)', const Color(0xFF00E5FF));
    }

    if (state.calibB != null) {
      drawPin(state.calibB!, 'POINT B (END)', const Color(0xFFFFD400));
    }

    if (state.calibA != null && state.calibB != null) {
      final p1 = viewport.toScreen(state.calibA!);
      final p2 = viewport.toScreen(state.calibB!);
      final linePaint = Paint()
        ..color = const Color(0xFFFFD400)
        ..strokeWidth = 2.0;
      canvas.drawLine(p1, p2, linePaint);

      final dist = state.calibA!.distanceTo(state.calibB!);
      final mid = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
      final tp = TextPainter(
        text: TextSpan(
          text: 'CALIBRATION LINE: ${dist.toStringAsFixed(2)} m',
          style: const TextStyle(
            color: Color(0xFFFFD400),
            fontSize: 11,
            fontWeight: FontWeight.bold,
            backgroundColor: Colors.black87,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - 18));
    } else if (state.calibA != null && state.cursorWorld != null) {
      final p1 = viewport.toScreen(state.calibA!);
      final p2 = viewport.toScreen(state.cursorWorld!);
      final linePaint = Paint()
        ..color = const Color(0xFF00E5FF).withValues(alpha: 0.6)
        ..strokeWidth = 1.5;
      canvas.drawLine(p1, p2, linePaint);
    }
  }

  void _drawWalkthroughAvatar(Canvas canvas, HouseStyleTheme theme) {
    final char = state.character;
    final pos = viewport.toScreen(char.position);

    final fovRad = (char.yaw * math.pi) / 180.0;
    final coneLength = 36.0;
    final spread = 0.45;

    final pLeft = Offset(
      pos.dx + math.sin(fovRad - spread) * coneLength,
      pos.dy - math.cos(fovRad - spread) * coneLength,
    );
    final pRight = Offset(
      pos.dx + math.sin(fovRad + spread) * coneLength,
      pos.dy - math.cos(fovRad + spread) * coneLength,
    );

    final conePath = Path()
      ..moveTo(pos.dx, pos.dy)
      ..lineTo(pLeft.dx, pLeft.dy)
      ..lineTo(pRight.dx, pRight.dy)
      ..close();

    final conePaint = Paint()
      ..color = const Color(0xFF00E5FF).withValues(alpha: 0.22)
      ..style = PaintingStyle.fill;
    canvas.drawPath(conePath, conePaint);

    final avatarPaint = Paint()
      ..color = const Color(0xFF0047FF)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(pos, 6.0, avatarPaint);

    final ringPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(pos, 6.0, ringPaint);

    final tip = Offset(pos.dx + math.sin(fovRad) * 11, pos.dy - math.cos(fovRad) * 11);
    final tipPaint = Paint()
      ..color = const Color(0xFFFFD400)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(pos, tip, tipPaint);
  }

  void _drawHandCursor(Canvas canvas, Size size) {
    if (handCursor == null) return;
    final x = handCursor!.x * size.width;
    final y = handCursor!.y * size.height;
    final isPinching = handCursor!.pose == 'pinch';

    if (handCursor!.hold > 0) {
      final ringPaint = Paint()
        ..color = const Color(0xFFFFD400)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5;
      final sweep = handCursor!.hold * math.pi * 2;
      canvas.drawArc(
        Rect.fromCircle(center: Offset(x, y), radius: 18),
        -math.pi / 2,
        sweep,
        false,
        ringPaint,
      );
    }

    final cursorPaint = Paint()
      ..color = isPinching ? const Color(0xFFFF3C00) : const Color(0xFF0047FF)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(x, y), isPinching ? 8.0 : 6.0, cursorPaint);

    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(Offset(x, y), isPinching ? 8.0 : 6.0, borderPaint);
  }

  @override
  bool shouldRepaint(covariant FloorPlanPainter oldDelegate) => true;
}
