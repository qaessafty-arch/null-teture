import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/geometry.dart';
import '../models/entities.dart';
import '../models/architectural_model.dart';
import '../models/app_state.dart';
import '../services/gesture_client.dart';

class Building3DView extends StatefulWidget {
  final ArchitecturalModel model;
  final AppState state;
  final GestureClient? gestureClient;

  const Building3DView({
    super.key,
    required this.model,
    required this.state,
    this.gestureClient,
  });

  @override
  State<Building3DView> createState() => _Building3DViewState();
}

class _Building3DViewState extends State<Building3DView> {
  double _azimuth = 45.0; // Orbit azimuth (degrees)
  double _elevation = 32.0; // Orbit elevation (degrees)
  final double _scale = 32.0; // Pixels per metre
  final Offset _pan = Offset.zero;

  @override
  void initState() {
    super.initState();
    widget.gestureClient?.addListener(_onGestureUpdate);
  }

  @override
  void didUpdateWidget(covariant Building3DView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gestureClient != widget.gestureClient) {
      oldWidget.gestureClient?.removeListener(_onGestureUpdate);
      widget.gestureClient?.addListener(_onGestureUpdate);
    }
  }

  @override
  void dispose() {
    widget.gestureClient?.removeListener(_onGestureUpdate);
    super.dispose();
  }

  void _onGestureUpdate() {
    final client = widget.gestureClient;
    if (client == null || !widget.state.isWalkthrough) return;

    final cursor = client.lastCursor;
    if (cursor == null) return;

    // Hand gesture walkthrough navigation
    // 1. Point / Pinch gesture moves character forward with collision
    if (cursor.pose == 'point' || cursor.pose == 'pinch') {
      _moveCharacter(0.14, 0.0);
    }

    // 2. Horizontal hand position turns yaw
    if (cursor.x < 0.38) {
      final turnRate = (0.38 - cursor.x) * 6.0;
      widget.state.character.rotate(-turnRate, 0);
      setState(() {});
    } else if (cursor.x > 0.62) {
      final turnRate = (cursor.x - 0.62) * 6.0;
      widget.state.character.rotate(turnRate, 0);
      setState(() {});
    }

    // 3. Vertical hand position tilts pitch
    if (cursor.y < 0.32) {
      widget.state.character.rotate(0, 1.5);
      setState(() {});
    } else if (cursor.y > 0.68) {
      widget.state.character.rotate(0, -1.5);
      setState(() {});
    }
  }

  void _moveCharacter(double fwd, double strafe) {
    widget.state.character.moveWithCollision(
      forwardDist: fwd,
      strafeDist: strafe,
      walls: widget.model.wallList,
      openings: widget.model.openingList,
      staircases: widget.model.staircaseList,
      floors: widget.model.floors,
      activeFloor: widget.state.activeFloor,
      onFloorChange: (newFloor) {
        widget.state.setActiveFloor(newFloor);
      },
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.state.currentTheme;
    final isWalkthrough = widget.state.isWalkthrough;

    return Container(
      color: theme.style == HouseStyle.blueprint ? const Color(0xFF070F1C) : const Color(0xFF14161A),
      child: Stack(
        children: [
          // 3D Canvas
          GestureDetector(
            onPanUpdate: (details) {
              setState(() {
                if (isWalkthrough) {
                  // Drag to look around in First-Person Walkthrough
                  widget.state.character.rotate(
                    details.delta.dx * 0.4,
                    -details.delta.dy * 0.3,
                  );
                } else {
                  // Orbit camera around building
                  _azimuth = (_azimuth + details.delta.dx * 0.5) % 360;
                  _elevation = (_elevation + details.delta.dy * 0.4).clamp(10.0, 85.0);
                }
              });
            },
            child: CustomPaint(
              size: Size.infinite,
              painter: Building3DPainter(
                model: widget.model,
                state: widget.state,
                theme: theme,
                azimuth: _azimuth,
                elevation: _elevation,
                scale: _scale,
                pan: _pan,
                isWalkthrough: isWalkthrough,
              ),
            ),
          ),

          // Top Info Pill
          Positioned(
            top: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF1E2024).withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFF333740)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isWalkthrough ? Icons.directions_walk : Icons.threed_rotation,
                    size: 14,
                    color: isWalkthrough ? const Color(0xFF00E5FF) : const Color(0xFFFFD400),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isWalkthrough
                        ? 'FIRST-PERSON WALKTHROUGH · EYE LEVEL 1.7m'
                        : '${theme.label.toUpperCase()} · MULTI-FLOOR 3D',
                    style: TextStyle(
                      color: isWalkthrough ? const Color(0xFF00E5FF) : Colors.white70,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Walkthrough On-Screen Navigation Controls & Hand Gesture Guide
          if (isWalkthrough) ...[
            // Gesture Guide Banner
            Positioned(
              top: 12,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF12151A).withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.4)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.pan_tool_alt, color: Color(0xFF00E5FF), size: 14),
                    SizedBox(width: 6),
                    Text(
                      'GESTURE WALK: Point finger to walk · Move hand to turn · Drag to look',
                      style: TextStyle(color: Color(0xFFB0E8F8), fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),

            // Virtual D-Pad / Nav Buttons for Walkthrough Character
            Positioned(
              bottom: 20,
              left: 20,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B1E24).withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF383C46)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Forward
                    _NavBtn(
                      icon: Icons.keyboard_arrow_up,
                      label: 'FWD',
                      onTap: () => _moveCharacter(0.5, 0.0),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Turn Left
                        _NavBtn(
                          icon: Icons.rotate_left,
                          label: 'TURN',
                          onTap: () {
                            setState(() => widget.state.character.rotate(-15, 0));
                          },
                        ),
                        const SizedBox(width: 4),
                        // Backward
                        _NavBtn(
                          icon: Icons.keyboard_arrow_down,
                          label: 'BACK',
                          onTap: () => _moveCharacter(-0.5, 0.0),
                        ),
                        const SizedBox(width: 4),
                        // Turn Right
                        _NavBtn(
                          icon: Icons.rotate_right,
                          label: 'TURN',
                          onTap: () {
                            setState(() => widget.state.character.rotate(15, 0));
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _NavBtn(
                          icon: Icons.arrow_back,
                          label: 'STRAFE L',
                          onTap: () => _moveCharacter(0.0, -0.4),
                        ),
                        const SizedBox(width: 4),
                        _NavBtn(
                          icon: Icons.arrow_forward,
                          label: 'STRAFE R',
                          onTap: () => _moveCharacter(0.0, 0.4),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NavBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _NavBtn({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: const Color(0xFF262A33),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFF454B58)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: const Color(0xFFFFD400), size: 18),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 8, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class _Polygon3D {
  final List<Offset> screenPoints;
  final double depth;
  final Color color;
  final bool isGlass;

  _Polygon3D(this.screenPoints, this.depth, this.color, {this.isGlass = false});
}

class Building3DPainter extends CustomPainter {
  final ArchitecturalModel model;
  final AppState state;
  final HouseStyleTheme theme;
  final double azimuth;
  final double elevation;
  final double scale;
  final Offset pan;
  final bool isWalkthrough;

  Building3DPainter({
    required this.model,
    required this.state,
    required this.theme,
    required this.azimuth,
    required this.elevation,
    required this.scale,
    required this.pan,
    required this.isWalkthrough,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2 + pan.dx, size.height / 2 + pan.dy);

    // Camera setup
    final radAz = (azimuth * math.pi) / 180.0;
    final radEl = (elevation * math.pi) / 180.0;

    final char = state.character;
    final radYaw = (char.yaw * math.pi) / 180.0;
    final radPitch = (char.pitch * math.pi) / 180.0;
    final camEye = Point2D(char.x, char.y);
    final camZ = char.z + char.eyeHeight;

    // 3D Projection functions
    Offset? project(double x, double y, double z) {
      if (isWalkthrough) {
        // Perspective camera from walkthrough character's eyes
        final dx = x - camEye.x;
        final dy = y - camEye.y;
        final dz = z - camZ;

        // Yaw rotation
        final xYaw = dx * math.cos(-radYaw) - dy * math.sin(-radYaw);
        final yYaw = dx * math.sin(-radYaw) + dy * math.cos(-radYaw);
        final zYaw = dz;

        // Pitch rotation
        final yPitch = yYaw * math.cos(-radPitch) - zYaw * math.sin(-radPitch);
        final zPitch = yYaw * math.sin(-radPitch) + zYaw * math.cos(-radPitch);

        // Near plane clipping
        if (yPitch <= 0.15) return null;

        final focal = size.width * 0.85;
        final scrX = center.dx + (xYaw * focal) / yPitch;
        final scrY = center.dy - (zPitch * focal) / yPitch;
        return Offset(scrX, scrY);
      } else {
        // Axonometric orbit camera
        final xRot = x * math.cos(radAz) - y * math.sin(radAz);
        final yRot = x * math.sin(radAz) + y * math.cos(radAz);
        final screenX = center.dx + xRot * scale;
        final screenY = center.dy - (z * math.cos(radEl) - yRot * math.sin(radEl)) * scale;
        return Offset(screenX, screenY);
      }
    }

    double getDepth(double x, double y, double z) {
      if (isWalkthrough) {
        final dx = x - camEye.x;
        final dy = y - camEye.y;
        final yYaw = dx * math.sin(-radYaw) + dy * math.cos(-radYaw);
        return yYaw; // Forward depth distance
      } else {
        final yRot = x * math.sin(radAz) + y * math.cos(radAz);
        return yRot * math.cos(radEl) + z * math.sin(radEl);
      }
    }

    final List<_Polygon3D> polys = [];

    void addQuad(Point2D a, Point2D b, double z0, double z1, Color color, {bool isGlass = false}) {
      final pA0 = project(a.x, a.y, z0);
      final pB0 = project(b.x, b.y, z0);
      final pB1 = project(b.x, b.y, z1);
      final pA1 = project(a.x, a.y, z1);

      if (pA0 == null || pB0 == null || pB1 == null || pA1 == null) return;

      final depth = (getDepth(a.x, a.y, (z0 + z1) / 2) + getDepth(b.x, b.y, (z0 + z1) / 2)) / 2;
      polys.add(_Polygon3D([pA0, pB0, pB1, pA1], depth, color, isGlass: isGlass));
    }

    void addBox(Point2D a, Point2D b, Point2D c, Point2D d, double z0, double z1, Color col) {
      addQuad(a, b, z0, z1, _shade(col, 0.88));
      addQuad(b, c, z0, z1, _shade(col, 0.74));
      addQuad(c, d, z0, z1, _shade(col, 0.88));
      addQuad(d, a, z0, z1, _shade(col, 0.74));

      final aT = project(a.x, a.y, z1);
      final bT = project(b.x, b.y, z1);
      final cT = project(c.x, c.y, z1);
      final dT = project(d.x, d.y, z1);
      if (aT != null && bT != null && cT != null && dT != null) {
        final depth = getDepth((a.x + c.x) / 2, (a.y + c.y) / 2, z1);
        polys.add(_Polygon3D([aT, bT, cT, dT], depth, _shade(col, 1.05)));
      }
    }

    // Determine distinct floor levels in model
    final floorLevels = model.floors.map((f) => f.level).toSet();
    if (floorLevels.isEmpty) floorLevels.add(0);

    // 1. Draw floor slabs for each story
    for (final fl in floorLevels) {
      final baseZ = fl * 3.0;
      final roomsOnFloor = model.rooms.where((r) => r.floor == fl).toList();

      for (final room in roomsOnFloor) {
        if (room.points.length < 3) continue;
        final screenPts = <Offset>[];
        bool valid = true;
        double avgDepth = 0;

        for (final p in room.points) {
          final pt = project(p.x, p.y, baseZ);
          if (pt == null) {
            valid = false;
            break;
          }
          screenPts.add(pt);
          avgDepth += getDepth(p.x, p.y, baseZ);
        }

        if (valid && screenPts.length >= 3) {
          avgDepth /= room.points.length;
          polys.add(_Polygon3D(screenPts, avgDepth - 2.0, theme.slab3DColor));
        }

        // Draw ceiling over room if ceilingMode is flat or glass
        if (state.ceilingMode != CeilingMode.open) {
          final ceilingZ = baseZ + 3.0;
          final ceilPts = <Offset>[];
          bool ceilValid = true;
          double ceilDepth = 0;

          for (final p in room.points) {
            final pt = project(p.x, p.y, ceilingZ);
            if (pt == null) {
              ceilValid = false;
              break;
            }
            ceilPts.add(pt);
            ceilDepth += getDepth(p.x, p.y, ceilingZ);
          }

          if (ceilValid && ceilPts.length >= 3) {
            ceilDepth /= room.points.length;
            final isGlassCeil = state.ceilingMode == CeilingMode.glass;
            final cColor = isGlassCeil ? theme.glassColor : theme.ceilingColor;
            polys.add(_Polygon3D(ceilPts, ceilDepth + 2.0, cColor, isGlass: isGlassCeil));
          }
        }
      }
    }

    // 2. Draw 3D walls & openings per story
    for (final wall in model.wallList) {
      final baseZ = wall.floor * 3.0;
      final topZ = baseZ + wall.height;
      final n = wall.normal;
      final hw = wall.thickness / 2;

      final p1 = Point2D(wall.start.x - n.x * hw, wall.start.y - n.y * hw);
      final p2 = Point2D(wall.end.x - n.x * hw, wall.end.y - n.y * hw);
      final p3 = Point2D(wall.end.x + n.x * hw, wall.end.y + n.y * hw);
      final p4 = Point2D(wall.start.x + n.x * hw, wall.start.y + n.y * hw);

      final wallBaseColor = theme.wall3DColor;
      final cSide1 = _shade(wallBaseColor, 0.92);
      final cSide2 = _shade(wallBaseColor, 0.76);
      final cTop = _shade(wallBaseColor, 1.08);

      final ops = model.openingsOf(wall.id);

      if (ops.isEmpty) {
        // Solid wall
        addQuad(p1, p2, baseZ, topZ, cSide1);
        addQuad(p2, p3, baseZ, topZ, cSide2);
        addQuad(p3, p4, baseZ, topZ, cSide1);
        addQuad(p4, p1, baseZ, topZ, cSide2);

        final p1T = project(p1.x, p1.y, topZ);
        final p2T = project(p2.x, p2.y, topZ);
        final p3T = project(p3.x, p3.y, topZ);
        final p4T = project(p4.x, p4.y, topZ);
        if (p1T != null && p2T != null && p3T != null && p4T != null) {
          final topDepth = (getDepth(p1.x, p1.y, topZ) + getDepth(p3.x, p3.y, topZ)) / 2;
          polys.add(_Polygon3D([p1T, p2T, p3T, p4T], topDepth, cTop));
        }
      } else {
        // Wall with window/door openings
        addQuad(p1, p2, baseZ, topZ, cSide1);
        addQuad(p2, p3, baseZ, topZ, cSide2);
        addQuad(p3, p4, baseZ, topZ, cSide1);
        addQuad(p4, p1, baseZ, topZ, cSide2);

        // Window glass panes
        for (final op in ops) {
          if (op.type == 'window') {
            final centerW = op.centerOnWall(wall);
            final dir = wall.direction;
            final halfW = op.width / 2;
            final gA = Point2D(centerW.x - dir.x * halfW, centerW.y - dir.y * halfW);
            final gB = Point2D(centerW.x + dir.x * halfW, centerW.y + dir.y * halfW);
            final glassZ0 = baseZ + op.sill;
            final glassZ1 = glassZ0 + op.height;

            addQuad(gA, gB, glassZ0, glassZ1, theme.glassColor, isGlass: true);
          }
        }
      }
    }

    // 3. Draw 3D Staircases (risers, stepped treads & railings)
    for (final stair in model.staircaseList) {
      final startFloor = model.floors.firstWhere(
        (f) => f.level == stair.startFloor,
        orElse: () => FloorLevel(level: stair.startFloor, name: 'F', elevation: stair.startFloor * 3.0),
      );
      final endFloor = model.floors.firstWhere(
        (f) => f.level == stair.endFloor,
        orElse: () => FloorLevel(level: stair.endFloor, name: 'F', elevation: stair.endFloor * 3.0),
      );

      final rad = (stair.rotation * math.pi) / 180.0;
      final stepStep = stair.length / stair.stepCount;
      final stepH = (endFloor.elevation - startFloor.elevation) / stair.stepCount;
      final forward = Point2D(-math.sin(rad), math.cos(rad));
      final right = Point2D(math.cos(rad), math.sin(rad));

      final stairColor = theme.style == HouseStyle.scandinavian
          ? const Color(0xFFC4A482)
          : (theme.style == HouseStyle.brutalism ? const Color(0xFF55524D) : const Color(0xFF75787F));

      for (int i = 0; i < stair.stepCount; i++) {
        final stepCenter = Point2D(stair.x + forward.x * (i * stepStep), stair.y + forward.y * (i * stepStep));
        final zStep = startFloor.elevation + i * stepH;

        final p1 = Point2D(stepCenter.x - right.x * (stair.width / 2), stepCenter.y - right.y * (stair.width / 2));
        final p2 = Point2D(stepCenter.x + right.x * (stair.width / 2), stepCenter.y + right.y * (stair.width / 2));
        final p3 = Point2D(p2.x + forward.x * stepStep, p2.y + forward.y * stepStep);
        final p4 = Point2D(p1.x + forward.x * stepStep, p1.y + forward.y * stepStep);

        addBox(p1, p2, p3, p4, zStep, zStep + stepH, stairColor);
      }
    }

    // 4. Draw realistic furniture (Cars, Sofas, Beds, Tables, etc.)
    for (final f in model.furnitureList) {
      final baseZ = f.floor * 3.0;
      final corners = f.corners();
      final p1 = corners[0];
      final p2 = corners[1];
      final p3 = corners[2];
      final p4 = corners[3];
      final fh = f.h;
      final fColor = kFurnitureDefs[f.type]?.color ?? const Color(0xFFA8794A);

      if (f.type == 'car' || f.type == 'suv' || f.type == 'sports_car') {
        // Detailed 3D vehicle: Lower chassis + upper glass cabin + headlights
        final chassisH = fh * 0.45;
        final cabinH = fh;
        addBox(p1, p2, p3, p4, baseZ, baseZ + chassisH, fColor);

        // Inset cabin
        final cabP1 = Point2D(p1.x * 0.85 + f.x * 0.15, p1.y * 0.85 + f.y * 0.15);
        final cabP2 = Point2D(p2.x * 0.85 + f.x * 0.15, p2.y * 0.85 + f.y * 0.15);
        final cabP3 = Point2D(p3.x * 0.85 + f.x * 0.15, p3.y * 0.85 + f.y * 0.15);
        final cabP4 = Point2D(p4.x * 0.85 + f.x * 0.15, p4.y * 0.85 + f.y * 0.15);
        addBox(cabP1, cabP2, cabP3, cabP4, baseZ + chassisH, baseZ + cabinH, const Color(0xFF1E2630));

        // Tinted glass windshield
        addQuad(cabP1, cabP2, baseZ + chassisH, baseZ + cabinH, theme.glassColor, isGlass: true);
      } else if (f.type == 'sectional' || f.type == 'sofa') {
        // Volumetric sofa with backrest
        final seatH = fh * 0.55;
        addBox(p1, p2, p3, p4, baseZ, baseZ + seatH, fColor);

        // Backrest along edge p1-p2
        final backP1 = p1;
        final backP2 = p2;
        final backP3 = Point2D(p2.x * 0.75 + p3.x * 0.25, p2.y * 0.75 + p3.y * 0.25);
        final backP4 = Point2D(p1.x * 0.75 + p4.x * 0.25, p1.y * 0.75 + p4.y * 0.25);
        addBox(backP1, backP2, backP3, backP4, baseZ + seatH, baseZ + fh, _shade(fColor, 0.95));
      } else if (f.type == 'king_bed' || f.type == 'bed') {
        // Mattress + wooden headboard + pillows
        final mattressH = fh * 0.65;
        addBox(p1, p2, p3, p4, baseZ, baseZ + mattressH, const Color(0xFFECEFF1));

        // Headboard along edge p1-p2
        final hbP1 = p1;
        final hbP2 = p2;
        final hbP3 = Point2D(p2.x * 0.88 + p3.x * 0.12, p2.y * 0.88 + p3.y * 0.12);
        final hbP4 = Point2D(p1.x * 0.88 + p4.x * 0.12, p1.y * 0.88 + p4.y * 0.12);
        addBox(hbP1, hbP2, hbP3, hbP4, baseZ, baseZ + fh, const Color(0xFF5D4037));
      } else {
        // Standard architectural block
        addBox(p1, p2, p3, p4, baseZ, baseZ + fh, fColor);
      }
    }

    // 4. Draw Walkthrough Character Avatar in Orbit mode
    if (!isWalkthrough) {
      final charZ = char.z;
      final radYawChar = (char.yaw * math.pi) / 180.0;
      final hw = 0.22;

      // Legs / Pants
      final lP1 = Point2D(char.x - hw, char.y - hw);
      final lP2 = Point2D(char.x + hw, char.y - hw);
      final lP3 = Point2D(char.x + hw, char.y + hw);
      final lP4 = Point2D(char.x - hw, char.y + hw);

      addQuad(lP1, lP2, charZ, charZ + 0.8, const Color(0xFF263238));
      addQuad(lP2, lP3, charZ, charZ + 0.8, const Color(0xFF263238));
      addQuad(lP3, lP4, charZ, charZ + 0.8, const Color(0xFF263238));
      addQuad(lP4, lP1, charZ, charZ + 0.8, const Color(0xFF263238));

      // Torso / Jacket
      addQuad(lP1, lP2, charZ + 0.8, charZ + 1.45, const Color(0xFF0047FF));
      addQuad(lP2, lP3, charZ + 0.8, charZ + 1.45, const Color(0xFF0047FF));
      addQuad(lP3, lP4, charZ + 0.8, charZ + 1.45, const Color(0xFF0047FF));
      addQuad(lP4, lP1, charZ + 0.8, charZ + 1.45, const Color(0xFF0047FF));

      // Head / Helmet
      final hP1 = Point2D(char.x - 0.16, char.y - 0.16);
      final hP2 = Point2D(char.x + 0.16, char.y - 0.16);
      final hP3 = Point2D(char.x + 0.16, char.y + 0.16);
      final hP4 = Point2D(char.x - 0.16, char.y + 0.16);

      addQuad(hP1, hP2, charZ + 1.45, charZ + 1.75, const Color(0xFFFFD400));
      addQuad(hP2, hP3, charZ + 1.45, charZ + 1.75, const Color(0xFFFFD400));
      addQuad(hP3, hP4, charZ + 1.45, charZ + 1.75, const Color(0xFFFFD400));
      addQuad(hP4, hP1, charZ + 1.45, charZ + 1.75, const Color(0xFFFFD400));

      // Flashlight / Vision cone in 3D
      final beamDist = 2.2;
      final tipX = char.x + math.sin(radYawChar) * beamDist;
      final tipY = char.y + math.cos(radYawChar) * beamDist;
      final bP1 = Point2D(char.x, char.y);
      final bP2 = Point2D(tipX, tipY);
      addQuad(bP1, bP2, charZ + 1.2, charZ + 0.1, const Color(0x3300E5FF), isGlass: true);
    }

    // Sort back to front (painter's algorithm)
    if (isWalkthrough) {
      polys.sort((a, b) => b.depth.compareTo(a.depth));
    } else {
      polys.sort((a, b) => a.depth.compareTo(b.depth));
    }

    // Render polygons
    for (final poly in polys) {
      if (poly.screenPoints.length < 3) continue;
      final path = Path()..moveTo(poly.screenPoints.first.dx, poly.screenPoints.first.dy);
      for (int i = 1; i < poly.screenPoints.length; i++) {
        path.lineTo(poly.screenPoints[i].dx, poly.screenPoints[i].dy);
      }
      path.close();

      final fillPaint = Paint()
        ..color = poly.color
        ..style = PaintingStyle.fill;
      canvas.drawPath(path, fillPaint);

      // Outline strokes
      if (!poly.isGlass) {
        final linePaint = Paint()
          ..color = theme.isCartoon
              ? Colors.black
              : (theme.style == HouseStyle.blueprint
                  ? const Color(0xFF00E5FF).withValues(alpha: 0.45)
                  : const Color(0xFF14161A).withValues(alpha: 0.35))
          ..style = PaintingStyle.stroke
          ..strokeWidth = theme.isCartoon ? 2.0 : 0.8;
        canvas.drawPath(path, linePaint);
      } else {
        // Subtle glazed window frame
        final framePaint = Paint()
          ..color = const Color(0xFF00E5FF).withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0;
        canvas.drawPath(path, framePaint);
      }
    }
  }

  Color _shade(Color base, double factor) {
    return Color.from(
      alpha: base.a,
      red: (base.r * factor).clamp(0.0, 1.0),
      green: (base.g * factor).clamp(0.0, 1.0),
      blue: (base.b * factor).clamp(0.0, 1.0),
    );
  }

  @override
  bool shouldRepaint(covariant Building3DPainter oldDelegate) => true;
}
