# Gesture Architect — Flutter Edition

A cross-platform Flutter port of **Gesture Architect**, bringing precision 2D CAD floor planning and interactive 3D axonometric building generation to **Windows, Android, Web, macOS, and Linux**.

It connects directly over WebSockets (`ws://127.0.0.1:8765`) to the Python MediaPipe / OpenCV hand-tracking backend to enable gesture-driven CAD design.

---

## Features

- **Native 2D CAD Floor Plan Editor (`CustomPainter`)**:
  - Precision architectural units in real metres.
  - Interactive tools: **SELECT (V)**, **WALL (W)**, **ROOM (Q)**, **DOOR (D)**, **WINDOW (N)**, **FURNITURE (U)**, **ROTATE (R)**.
  - Wall chaining, drag-to-draw, automatic angle snapping (90° ortho), grid snapping (0.25 m), and endpoint snapping.
  - Automatic T-junction splitting: walls meeting existing walls automatically create clean joints.
  - Automatic room detection (shoelace polygon formula & planar graph traversal) with dynamic area calculation ($m^2$).
- **Live 3D Building Generator**:
  - Native axonometric / isometric 3D building projection in Flutter.
  - Real wall heights and thicknesses with Lambertian shading and material coloring (concrete, brick, timber, plaster, stone).
  - Orbit around your building in real time with intuitive drag controls.
- **Hand Gesture Control & Live Camera HUD**:
  - Direct WebSocket client connected to the Python backend.
  - Live decoded camera feed directly in a draggable floating **HAND** panel.
  - Supports point, pinch to draw/drag, fist to confirm/accept, peace sign to undo/reject, and open palm to cycle tools.
- **Context Action Bar**:
  - Wall length adjustments ($-/+$ 10 cm), 90° rotation, split wall, lock/unlock toggle, and directional nudge arrows.
  - Door hinge & swing flip.
- **Transaction & Approval Workflow**:
  - Full Undo / Redo history stack.
  - JSON model export and import (compatible with Gesture Architect format).

---

## Project Structure

```
gesture_architect_flutter/
├── lib/
│   ├── main.dart                      # App entry point, hotkeys & scaffold layout
│   ├── models/
│   │   ├── geometry.dart              # Point2D, snapping, intersections, polygon area
│   │   ├── entities.dart              # Wall, Opening, Furniture, Room models & libraries
│   │   ├── algorithms.dart            # Planar graph room detection & uncovered parts
│   │   ├── architectural_model.dart   # Model state, transactions, T-junction splits, sample
│   │   ├── app_state.dart             # Active tools, selection, approval state
│   │   ├── history.dart               # Undo / Redo history manager
│   │   ├── viewport.dart              # Screen <-> world coordinate transforms & zooming
│   │   └── gesture_event.dart         # Hand tracking event models & cursor
│   ├── services/
│   │   └── gesture_client.dart        # WebSocket channel client with auto-reconnect
│   ├── painters/
│   │   ├── floor_plan_painter.dart    # 2D CAD canvas painter (grid, walls, openings, rooms)
│   │   └── building_3d_painter.dart   # 3D axonometric building painter
│   └── widgets/
│       ├── top_bar.dart               # Brand, File actions, View mode toggles
│       ├── tool_bar.dart              # Vertical tool palette with hotkey badges
│       ├── action_bar.dart            # Contextual controls for selected items
│       ├── approval_banner.dart       # Preview & Accept/Reject bar
│       ├── hand_hud.dart              # Draggable floating camera HUD & metrics
│       ├── furniture_picker.dart      # Dialog to select furniture pieces
│       ├── settings_dialog.dart       # WebSocket IP, grid & snapping configurations
│       ├── viewport_canvas.dart       # Interactive gesture & mouse canvas
│       └── building_3d_view.dart      # 3D building viewer container
└── test/
    └── widget_test.dart               # CAD geometry & app smoke tests
```

---

## How to Run

### Windows Desktop:
```bash
cd gesture_architect_flutter
flutter run -d windows
```
*(Or double-click `START_FLUTTER.bat` from the root directory).*

### Web (Chrome / Edge):
```bash
cd gesture_architect_flutter
flutter run -d chrome
```

### Android (Phone / Tablet):
```bash
cd gesture_architect_flutter
flutter run -d android
```
*(When running on a tablet or mobile device on the same local network, open the in-app **HAND → Settings** icon and change `127.0.0.1` to your computer's local WiFi IP).*
