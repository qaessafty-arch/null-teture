import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../models/geometry.dart';
import '../models/entities.dart';
import '../models/architectural_model.dart';
import '../models/app_state.dart';
import '../models/history.dart';
import '../models/viewport.dart';
import '../services/gesture_client.dart';
import '../painters/floor_plan_painter.dart';

class ViewportCanvas extends StatefulWidget {
  final ArchitecturalModel model;
  final AppState state;
  final HistoryManager history;
  final GestureClient gestureClient;
  final void Function(String message, [bool isError]) onNotify;

  const ViewportCanvas({
    super.key,
    required this.model,
    required this.state,
    required this.history,
    required this.gestureClient,
    required this.onNotify,
  });

  @override
  State<ViewportCanvas> createState() => _ViewportCanvasState();
}

class _ViewportCanvasState extends State<ViewportCanvas> {
  final PlanViewport _viewport = PlanViewport();
  StreamSubscription? _gestureSub;

  Point2D? _wallStart;
  Point2D? _wallEnd;
  Point2D? _roomStart;
  Point2D? _roomEnd;
  Point2D? _hoverWorld;
  Point2D? _dragStart;
  SelectedItem? _dragItem;

  @override
  void initState() {
    super.initState();
    _gestureSub = widget.gestureClient.events.listen(_handleGestureEvent);
  }

  @override
  void dispose() {
    _gestureSub?.cancel();
    super.dispose();
  }

  void _handleGestureEvent(Map<String, dynamic> event) {
    final type = event['type'] as String?;
    final size = MediaQuery.of(context).size;

    if (type == 'pinch_start') {
      final x = (event['x'] as num).toDouble() * size.width;
      final y = (event['y'] as num).toDouble() * size.height;
      _onPointerDown(Offset(x, y), isHand: true);
    } else if (type == 'pinch_move') {
      final x = (event['x'] as num).toDouble() * size.width;
      final y = (event['y'] as num).toDouble() * size.height;
      _onPointerMove(Offset(x, y), isHand: true);
    } else if (type == 'pinch_end') {
      final x = (event['x'] as num).toDouble() * size.width;
      final y = (event['y'] as num).toDouble() * size.height;
      _onPointerUp(Offset(x, y), isHand: true);
    } else if (type == 'tool_next') {
      widget.state.cycleTool();
      widget.onNotify('Switched tool: ${widget.state.tool.name.toUpperCase()}');
    } else if (type == 'confirm') {
      if (widget.state.pendingApproval != null) {
        widget.state.resolveApproval(true);
        widget.onNotify('Change accepted');
      } else {
        _finishCurrentDraft();
      }
    } else if (type == 'undo') {
      if (widget.state.pendingApproval != null) {
        widget.state.resolveApproval(false);
        widget.onNotify('Change rejected');
      } else {
        widget.history.undo();
        widget.onNotify('Undo');
      }
    }
  }

  Point2D _snap(Point2D raw, {Point2D? anchor}) {
    if (anchor != null && widget.state.ortho) {
      return snapAngle(anchor, raw, stepDeg: 90.0, lengthStep: widget.state.snapGrid ? widget.state.gridSize : 0.0);
    }
    if (widget.state.snapGrid) {
      return snapToGrid(raw, widget.state.gridSize);
    }
    return raw;
  }

  void _onPointerDown(Offset screenPos, {bool isHand = false}) {
    final world = _viewport.toWorld(screenPos);
    _dragStart = world;

    if (widget.state.isCalibratingMap) {
      widget.state.setCalibPoint(world);
      if (widget.state.calibA != null && widget.state.calibB != null) {
        _promptForCalibrationDistance();
      }
      setState(() {});
      return;
    }

    if (widget.state.tool == ActiveTool.wall) {
      if (_wallStart == null) {
        _wallStart = _snap(world);
        _wallEnd = _wallStart;
      } else {
        _commitWall(_snap(world, anchor: _wallStart));
      }
    } else if (widget.state.tool == ActiveTool.room) {
      _roomStart = _snap(world);
      _roomEnd = _roomStart;
    } else if (widget.state.tool == ActiveTool.select) {
      // Hit test selection
      final item = _hitTest(world);
      widget.state.select(item);
      _dragItem = item;
    } else if (widget.state.tool == ActiveTool.furniture) {
      _placeFurniture(_snap(world));
    } else if (widget.state.tool == ActiveTool.staircase) {
      _placeStaircase(_snap(world));
    } else if (widget.state.tool == ActiveTool.door || widget.state.tool == ActiveTool.window) {
      _placeOpening(widget.state.tool == ActiveTool.door ? 'door' : 'window', world);
    } else if (widget.state.tool == ActiveTool.rotate) {
      final item = _hitTest(world);
      if (item != null) {
        if (item.kind == SelectionKind.furniture) {
          widget.history.record('Rotate furniture', () {
            widget.model.rotateFurniture(item.id, 90);
          });
        } else if (item.kind == SelectionKind.wall) {
          widget.history.record('Rotate wall', () {
            widget.model.rotateWall(item.id, 90);
          });
        }
      }
    }

    setState(() {});
  }

  void _onPointerMove(Offset screenPos, {bool isHand = false}) {
    final world = _viewport.toWorld(screenPos);
    _hoverWorld = world;

    if (widget.state.tool == ActiveTool.wall && _wallStart != null) {
      _wallEnd = _snap(world, anchor: _wallStart);
    } else if (widget.state.tool == ActiveTool.room && _roomStart != null) {
      _roomEnd = _snap(world);
    } else if (widget.state.tool == ActiveTool.select && _dragItem != null && _dragStart != null) {
      final dx = world.x - _dragStart!.x;
      final dy = world.y - _dragStart!.y;
      if (dx.abs() > 0.05 || dy.abs() > 0.05) {
        if (_dragItem!.kind == SelectionKind.wall) {
          widget.model.moveWall(_dragItem!.id, dx, dy);
          _dragStart = world;
        } else if (_dragItem!.kind == SelectionKind.furniture) {
          widget.model.moveFurniture(_dragItem!.id, dx, dy);
          _dragStart = world;
        }
      }
    }

    setState(() {});
  }

  void _onPointerUp(Offset screenPos, {bool isHand = false}) {
    if (widget.state.tool == ActiveTool.room && _roomStart != null && _roomEnd != null) {
      if (_roomStart!.distanceTo(_roomEnd!) > 0.5) {
        _commitRoom(_roomStart!, _roomEnd!);
      }
      _roomStart = null;
      _roomEnd = null;
    }

    _dragItem = null;
    _dragStart = null;
    setState(() {});
  }

  SelectedItem? _hitTest(Point2D world) {
    // 0. Hit test staircases
    for (final s in widget.model.staircaseList.reversed) {
      if (s.contains(world)) {
        return SelectedItem(SelectionKind.staircase, s.id);
      }
    }

    // 1. Hit test furniture
    for (final f in widget.model.furnitureList.reversed) {
      if (f.contains(world)) {
        return SelectedItem(SelectionKind.furniture, f.id);
      }
    }

    // 2. Hit test openings
    final openingTol = _viewport.pxToMetres(12.0);
    for (final op in widget.model.openingList) {
      final wall = widget.model.getWall(op.wallId);
      if (wall == null) continue;
      final c = op.centerOnWall(wall);
      if (c.distanceTo(world) <= op.width / 2 + openingTol) {
        return SelectedItem(SelectionKind.opening, op.id);
      }
    }

    // 3. Hit test walls
    final wallTol = _viewport.pxToMetres(10.0);
    for (final w in widget.model.wallList) {
      final proj = projectOnSegment(world, w.start, w.end);
      if (proj.dist <= w.thickness / 2 + wallTol) {
        return SelectedItem(SelectionKind.wall, w.id);
      }
    }

    return null;
  }

  void _commitWall(Point2D end) {
    if (_wallStart == null) return;
    if (_wallStart!.distanceTo(end) < kMinWallLength) return;

    final start = _wallStart!;
    final floor = widget.state.activeFloor;
    widget.history.record('Add wall', () {
      final res = widget.model.addWall(start: start, end: end, floor: floor);
      if (res.ok) {
        widget.onNotify('Wall added: ${start.distanceTo(end).toStringAsFixed(2)} m (Floor $floor)');
        // Continue chain from end point
        _wallStart = end;
        _wallEnd = end;
      } else {
        widget.onNotify(res.error ?? 'Error adding wall', true);
      }
    });
    setState(() {});
  }

  void _commitRoom(Point2D a, Point2D b) {
    final floor = widget.state.activeFloor;
    widget.history.record('Add room', () {
      final res = widget.model.addRoom(a, b, floor: floor);
      if (res.ok) {
        final w = (b.x - a.x).abs();
        final h = (b.y - a.y).abs();
        widget.onNotify('Room added (${(w * h).toStringAsFixed(1)} m² on Floor $floor)');
      } else {
        widget.onNotify(res.error ?? 'Error adding room', true);
      }
    });
  }

  void _placeFurniture(Point2D pos) {
    final floor = widget.state.activeFloor;
    widget.history.record('Place furniture', () {
      final res = widget.model.addFurniture(
        type: widget.state.activeFurniture,
        x: pos.x,
        y: pos.y,
        floor: floor,
      );
      if (res.ok) {
        widget.onNotify('Placed ${widget.state.activeFurniture.toUpperCase()} on Floor $floor');
      }
    });
  }

  void _placeStaircase(Point2D pos) {
    final floor = widget.state.activeFloor;
    widget.history.record('Add staircase', () {
      final res = widget.model.addStaircase(
        x: pos.x - 0.6,
        y: pos.y - 1.6,
        startFloor: floor,
        endFloor: floor + 1,
        width: 1.2,
        length: 3.2,
      );
      if (res.ok) {
        widget.onNotify('Placed STAIRCASE connecting Floor $floor to Floor ${floor + 1}');
      }
    });
  }

  void _promptForCalibrationDistance() {
    final distController = TextEditingController(text: '10.0');
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1B1E24),
        title: const Row(
          children: [
            Icon(Icons.straighten, color: Color(0xFFFFD400), size: 20),
            SizedBox(width: 8),
            Text('REAL-WORLD DISTANCE', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter the actual real-world length between Point A and Point B:',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: distController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: Colors.white, fontSize: 16, fontFamily: 'monospace'),
              decoration: const InputDecoration(
                suffixText: 'metres',
                suffixStyle: TextStyle(color: Color(0xFF00E5FF)),
                filled: true,
                fillColor: Color(0xFF121418),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            child: const Text('CANCEL', style: TextStyle(color: Colors.white54)),
            onPressed: () {
              widget.state.cancelMapCalibration();
              Navigator.of(ctx).pop();
            },
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00E5FF), foregroundColor: Colors.black),
            child: const Text('APPLY SCALE', style: TextStyle(fontWeight: FontWeight.bold)),
            onPressed: () {
              final val = double.tryParse(distController.text.trim()) ?? 10.0;
              widget.state.applyMapScale(val);
              Navigator.of(ctx).pop();
              widget.onNotify('Map overlay calibrated to $val m reference distance!');
            },
          ),
        ],
      ),
    );
  }

  void _placeOpening(String type, Point2D pos) {
    // Find closest wall on active floor
    Wall? bestWall;
    double bestDist = double.infinity;
    double bestOffset = 0.0;
    final activeFloor = widget.state.activeFloor;

    for (final w in widget.model.wallList.where((w) => w.floor == activeFloor)) {
      final proj = projectOnSegment(pos, w.start, w.end);
      if (proj.dist < bestDist && proj.dist <= w.thickness / 2 + 0.5) {
        bestDist = proj.dist;
        bestWall = w;
        bestOffset = proj.t * w.length;
      }
    }

    if (bestWall != null) {
      widget.history.record('Place $type', () {
        final res = widget.model.addOpening(
          type: type,
          wallId: bestWall!.id,
          offset: bestOffset,
        );
        if (res.ok) {
          widget.onNotify('Placed ${type.toUpperCase()} on wall');
        } else {
          widget.onNotify(res.error ?? 'Cannot place opening here', true);
        }
      });
    } else {
      widget.onNotify('Must click on a wall to place a $type', true);
    }
  }

  void _finishCurrentDraft() {
    _wallStart = null;
    _wallEnd = null;
    _roomStart = null;
    _roomEnd = null;
    widget.state.select(null);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (e) => _onPointerDown(e.localPosition),
      onPointerMove: (e) => _onPointerMove(e.localPosition),
      onPointerUp: (e) => _onPointerUp(e.localPosition),
      onPointerSignal: (signal) {
        if (signal is PointerScrollEvent) {
          final factor = signal.scrollDelta.dy < 0 ? 1.12 : (1.0 / 1.12);
          _viewport.zoomAt(signal.localPosition, factor);
          setState(() {});
        }
      },
      child: GestureDetector(
        onPanUpdate: (details) {
          // If middle mouse or multi-touch pan
          if (details.localPosition == Offset.zero) return;
        },
        child: CustomPaint(
          size: Size.infinite,
          painter: FloorPlanPainter(
            model: widget.model,
            state: widget.state,
            viewport: _viewport,
            handCursor: widget.gestureClient.lastCursor,
            currentWallStart: _wallStart,
            currentWallEnd: _wallEnd,
            currentRoomStart: _roomStart,
            currentRoomEnd: _roomEnd,
            ghostPosition: _hoverWorld,
          ),
        ),
      ),
    );
  }
}
