# Null-Teture · Gesture Architect

> **Spatial Architectural CAD & 3D Building Engine driven by Real-Time Hand Gestures, Computer Vision & MediaPipe.**

![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.11+-3776AB?logo=python&logoColor=white)
![MediaPipe](https://img.shields.io/badge/MediaPipe-Hand%20Landmarks-FF6F00)
![License](https://img.shields.io/badge/License-MIT-green)

---

## Overview

**Null-Teture (Gesture Architect)** is a computer-vision-powered architectural CAD platform. By pairing Google MediaPipe hand tracking with a high-performance Flutter 2D planar graph CAD engine and a 3D multi-floor volumetric engine, users can draw, furnish, inspect, and walk through architectural buildings using intuitive contactless hand gestures.

---

## Key Capabilities

### 1. Contactless Hand Gesture Navigation & CAD Drafting
- **Live Hand Tracking**: WebSocket pipeline streaming 21 3D hand landmarks at 30+ FPS via MediaPipe.
- **Gesture Lexicon**:
  - `Pinch`: Draw walls, create rooms, place furniture, snap to grid vertices.
  - `Point`: Walk forward in first-person mode or place door/window openings on walls.
  - `Open Palm`: Halt movement, cancel draft, pan view.
  - `Hand Tilt & Pan`: Look around, adjust camera heading ($yaw$) and pitch ($pitch$).

### 2. Multi-Story & Floor Management
- **Floor Switcher**: Design across multiple levels (`FL 0 Ground`, `FL 1 1st Floor`, etc.).
- **3D Vertical Stacking**: Floors stack vertically ($z = \text{level} \times 3.0\text{ m}$) with intermediate structural slabs.
- **Active Floor Isolation**: 2D viewport focuses on the active floor while rendering faint alignment guides for underlying stories.

### 3. First-Person Walkthrough Character (Live Interior Inspection)
- **Live Character Avatar**: Explore inside the house at eye level ($1.7\text{ m}$) in real time.
- **Dual Camera Perspectives**:
  - **Orbit View**: Interactive 3D axonometric view with visible surveyor avatar and directional flashlight beam.
  - **Walkthrough (FPS) Mode**: True perspective projection from the character's eye position inside rooms, halls, and patios.
- **On-Screen & Gesture Controls**: Virtual D-Pad buttons, mouse drag look, and hand gesture walk.

### 4. 6 Distinct Architectural Styles & Theming
- **Modern Contemporary**: Crisp white walls, floating slabs, floor-to-ceiling glass, minimalist accents.
- **Raw Brutalism**: Monolithic board-marked concrete, heavy fortress geometry, dark stone slabs.
- **Cartoon / Cel-Shaded**: Comic-book outlines, vibrant coral walls, turquoise mint floors, yellow furniture.
- **Industrial Loft**: Exposed terra-cotta brick, iron framing, polished concrete, reclaimed timber.
- **Scandinavian Nordic**: Light birch wood, sage eucalyptus greens, spa tubs, hygge comfort.
- **Engineering Blueprint**: High-contrast cyan CAD drafting paper with neon wireframes.

### 5. Architectural Glass & Ceilings
- **Glazed Window Bands**: Transparent glass panes with framing and mullions.
- **Ceiling Modes**:
  - `Open`: Cutaway roof for bird's-eye interior viewing.
  - `Flat`: Solid architectural ceiling / upper slab.
  - `Glass Skylight`: Glazed glass skylights with structural framing.

### 6. Realistic Furniture Library & Vehicles
- **28+ Volumetric Items**:
  - **Vehicles**: Sedans, SUVs, Sports Cars (complete with chassis, cabin glass, rubber wheels, headlights).
  - **Living**: Sectional sofas, armchairs, coffee tables, TV media consoles, area rugs, fireplaces.
  - **Bedroom**: King beds with upholstered headboards and pillows, wardrobes, nightstands.
  - **Kitchen & Dining**: Kitchen islands with barstools, refrigerators, dining tables.
  - **Bathroom**: Porcelain bathtubs, showers, vanity basins, toilets.
  - **Executive Office & Outdoor**: Executive desks, ergonomic chairs, bookshelves, potted fiddle-leaf trees, patio loungers.

### 7. Real Map Upload & Auto-Vectorization
- **Blueprint & Cadastral Scans**: Upload or select architectural survey blueprints.
- **Metric Calibration**: Calibrate real-world lot width ($m$) and depth ($m$).
- **Instant Vectorization**: Converts raster map boundaries into CAD perimeter walls, interior partitions, doorways, and smart contextual furniture.
- **Canvas Overlay**: Preserves semi-transparent map blueprint under the 2D drafting grid for tracing and millimeter verification.

---

## Architecture

```
null-teture/
├── gesture-architect/               # Python Computer Vision & WebSocket Server
│   ├── backend/
│   │   ├── main.py                  # Entrypoint for MediaPipe hand tracking & HTTP server
│   │   ├── server.py                # HTTP static host & WebSocket landmark broadcaster
│   │   ├── tracking.py              # OpenCV & MediaPipe 21-landmark hand gesture recognizer
│   │   └── mock_tracking.py         # Synthetic tracking fallback for headless environments
│   └── frontend/
│       └── flutter/                 # Pre-built Flutter Web distribution
├── gesture_architect_flutter/       # Full Cross-Platform Flutter Codebase
│   ├── lib/
│   │   ├── models/                  # CAD Geometry, Entities, Graph Algorithms, App State
│   │   ├── painters/                # 2D Floor Plan & Dimension Painter
│   │   ├── services/                # WebSocket Gesture Client
│   │   ├── widgets/                 # 3D View, Toolbar, Action Bar, HUD, Map Dialog
│   │   └── main.dart                # Main Flutter Application
│   └── test/                        # Flutter Unit & Smoke Tests
└── START_FLUTTER.bat                # One-click Windows launch script
```

---

## Quick Start

### Prerequisites
- Python 3.10+
- Flutter 3.x (optional for development / native compilation; pre-compiled web bundle is already included)
- Webcam (for contactless hand tracking)

### Running the Server
```bash
# Clone the repository
git clone https://github.com/qaessafty-arch/null-teture.git
cd null-teture

# Install Python backend dependencies
cd gesture-architect
python -m venv .venv
.\.venv\Scripts\activate      # On Windows
pip install -r requirements.txt

# Start backend & web interface
python backend/main.py
```
Open **`http://127.0.0.1:8000/`** in Chrome or Edge.

---

## License
MIT License.
