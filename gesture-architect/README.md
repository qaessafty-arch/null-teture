# GESTURE ARCHITECT

A gesture-driven architectural design tool. Draw dimensioned floor plans with your
hands (or a mouse), and see them become an editable 3D building in real time.

* **2D floor-plan editor** in real metres: walls, corners, T-junctions, doors,
  windows, automatic rooms with areas, dimensions, grid snapping, right angles,
  exact typed lengths, undo/redo.
* **3D building** generated from the plan with Three.js: walls with real height
  and thickness, door and window openings, floor slabs, optional ceilings.
* **Hand control** via MediaPipe: point, pinch to draw / grab / place, hold an
  open palm to switch tools, hold a fist to confirm, hold a V-sign to undo,
  two-hand pinch to scale and rotate, wrist roll to rotate. Everything is in one
  compact, draggable **HAND panel** with calibration, presets and a camera pause.
* **ROOM tool**: drag one rectangle to get four connected walls. Rooms placed
  side by side share their common wall.
* **Furniture library** at real sizes (beds, sofa, tables, chairs, desk,
  wardrobe, kitchen counter, WC, basin, shower, stairs), in 2D and 3D.
* **Action bar** at the top of the drawing area with big buttons for the
  selection: wall length −/+ 10 cm or exact, rotate 90°, split, duplicate,
  delete; door/window narrower/wider/flip; delete room.
* **Hand = mouse for the whole window**: pinch any button, toolbar, tab or
  checkbox to click it (it lights up red under the hand cursor).
* **Preview + ACCEPT / REJECT (v6)**: every place, move, resize, edit or
  delete is first shown as a **preview**: new or changed things in green (2D
  and 3D), the old position dashed grey, removed things as red ghosts. A big
  bar at the top asks **✓ ACCEPT** (hold a **fist**, Enter, or pinch the button)
  or **✕ REJECT** (hold a **V-sign**, Esc, or pinch the button). Nothing else
  can be changed until you answer; rejecting puts everything back exactly.
  Walls drawn in one chain are one preview. Before you place furniture, doors or
  windows, a dashed ghost follows the cursor. Turn it off in SETTINGS → *Ask me
  to accept every change*.
* **Accurate placement (v5)**:
  * **Steady cursor**: the hand cursor follows your index *knuckle*, which
    barely moves when you pinch. Pinch and release use where the cursor was a
    moment before your fingers moved, so things land where you aimed.
  * **Place on release**: with FURNITURE, DOOR and WINDOW, pinch (or press the
    mouse), watch the ghost and its distances, adjust, and let go. It is placed
    where you release.
  * **Axis lock** (on by default): dragging a wall or furniture moves it
    straight along x *or* y, never diagonally by accident. Hold **Shift** with
    the mouse to move freely, or switch it off in SETTINGS.
  * **Arrow buttons** ← ↑ ↓ → in the action bar move the selection by one grid
    step (◀ ▶ slide doors and windows).
  * **Magnetic buttons**: the hand cursor snaps onto the nearest button, so
    pinching a button no longer needs pixel accuracy.
* **LOCK**: select a wall, door, window, furniture or room and press **🔒 LOCK**
  (or **L**). Locked items cannot be moved, resized or deleted, and walls
  attached to them cannot drag them along; a padlock shows on the plan. You can
  still draw new walls that end on a locked wall. SETTINGS has **LOCK ALL
  WALLS** and **UNLOCK ALL**. Locks are saved in the JSON file and can be undone.
* **JSON save / load**, autosave in the browser, full keyboard and mouse
  alternatives. The app works without a camera.

> **Conceptual design only.** Gesture Architect models geometry and areas. It
> performs **no** structural, load, fire, energy or building-code checks, and
> nothing it shows means a design is safe or compliant. Use a qualified engineer
> and the applicable codes for any real construction.

---

## 1. System architecture

```
 ┌──────────────────────────── Python backend ─────────────────────────────┐
 │ camera.py ─► hand_tracking.py ─► gesture_recognition.py ─► command_controller.py │
 │  OpenCV       MediaPipe            poses, smoothing,          gestures → commands │
 │  webcam       21 landmarks/hand    hysteresis, debounce       (pinch_start, …)    │
 │                                                     │                            │
 │                                         server.py ──┘  WebSocket :8765 (JSON)    │
 │                                                     │  HTTP      :8000 (static)  │
 └─────────────────────────────────────────────────────┼───────────────────────────┘
                                                       ▼
 ┌──────────────────────────── Browser frontend ───────────────────────────┐
 │ gesture_client.js ─► main.js (routes hand / mouse / keyboard to the views)  │
 │                         │                                               │
 │   model.js  ◄── history.js (undo/redo)   object_manipulation.js          │
 │   (walls, openings, rooms; metres; validation; JSON)                     │
 │      │ change events                                                     │
 │      ├─► floor_plan.js  (canvas 2D, measurement_system.js for px ↔ m)    │
 │      └─► building_generator.js ─► scene_manager.js (Three.js 3D)         │
 │   geometry.js: pure maths (snapping, intersections, rooms, wall pieces)  │
 │   ui_controller.js: toolbar, properties, measurements, settings          │
 └──────────────────────────────────────────────────────────────────────────┘
```

**One-way flow.** The backend only describes what the hands are doing. The
frontend owns the model and decides what a gesture means for the active tool.
The camera never edits geometry directly.

## 2. Key technical decisions

| Decision | Why |
|----------|-----|
| **Python backend ↔ browser over WebSocket** (JSON events), backend also serves the files over HTTP | Low latency, works on Windows without extra installs, and the frontend runs without the backend (mouse mode). |
| **Commands, not raw landmarks, cross the wire** (`pinch_start`, `tool_next`, …) | Gesture logic stays testable in Python. The frontend never deals with landmark noise. |
| **The model lives in the browser, in metres** | 2D and 3D read the same source of truth, so they cannot disagree. Zoom, pan and camera changes are view transforms only. |
| **`geometry.js` is pure (no DOM, no Three.js)** | Every architectural calculation is unit-tested in Node. |
| **Mouse and hand share one pointer API** (`pointerDown / Move / Up / Cancel`) | Every tool works identically with both inputs, and with no camera at all. |
| **Transactions with full validation** | Every edit is checked (no crossing or overlapping walls, openings that fit, minimum lengths). If invalid, the model is restored and a clear message is shown. |
| **Snapshot undo/redo** | Simple and robust. Drags are recorded once, at the end. |
| **Signature-diffed 3D updates** | Each wall and room keeps a signature, and only changed ones are rebuilt. Editing one wall rebuilds one wall. |
| **Three.js vendored** in `frontend/vendor` | Works offline, no build step, and the version is pinned (0.160.0, MIT). |

## 3. Folder structure

```
gesture-architect/
├── backend/
│   ├── main.py                 entry point: server + tracking thread, CLI options
│   ├── camera.py               webcam open/read/release with clear errors
│   ├── hand_tracking.py        MediaPipe HandLandmarker (model auto-download)
│   ├── gesture_recognition.py  poses, pinch hysteresis, debounce, One Euro smoothing
│   ├── command_controller.py   stable hand states → commands (pure, tested)
│   └── server.py               HTTP static server + WebSocket broadcast
├── frontend/
│   ├── index.html, styles.css  brutalist UI
│   ├── vendor/                 three.module.js + OrbitControls (MIT)
│   └── src/
│       ├── main.js                 bootstrap + input routing (mouse / hand / keys)
│       ├── app_state.js            tool, selection, snapping options
│       ├── model.js                architectural model, validation, JSON
│       ├── geometry.js             pure geometry (tested)
│       ├── measurement_system.js   px ↔ metres, parsing and formatting lengths
│       ├── history.js              undo / redo
│       ├── floor_plan.js           2D canvas editor
│       ├── building_generator.js   2D → 3D meshes, incremental updates
│       ├── scene_manager.js        Three.js scene, camera, picking, 3D input
│       ├── object_manipulation.js  move / rotate / scale / slide / delete
│       ├── gesture_client.js       WebSocket client with auto-reconnect
│       └── ui_controller.js        panels, properties, settings, shortcuts
├── shared/model_schema.json    JSON Schema of the saved file
├── tests/
│   ├── test_gestures.py        gesture recognition + gesture → command mapping
│   └── js/*.test.mjs           geometry, measurement, model, serialisation, undo
├── requirements.txt
└── README.md
```

## 4. How the modules communicate

1. `TrackingLoop` (backend thread) reads a frame, mirrors it, runs MediaPipe,
   and passes the landmarks to `GestureRecognizer`, which outputs stable `HandState`s.
2. `CommandController.update()` turns those into events, for example:
   `{"type":"cursor","x":0.41,"y":0.62,"pose":"pinch","angle":-12.5,"hands":1,"hold":0}`,
   `{"type":"pinch_start",…}`, `{"type":"tool_next"}`, `{"type":"two_hand_move","scale":1.2,"rotation":15,…}`.
3. `AppServer.publish()` broadcasts them as JSON over WebSocket. It also sends a
   `status` message (camera / model state), a `preview` (small JPEG with the
   skeleton, about 8 fps) and the current `config`.
4. In the browser, `main.js` maps the cursor to the workspace and finds the pane
   under it (2D or 3D). Pinch events become `pointerDown/Move/Up` on that pane.
5. Tools call `model.js` (through `history.record` or `ObjectManipulator`). The
   model validates, then emits a change. `floor_plan.js` redraws, and
   `building_generator.js` rebuilds only the changed walls and rooms.
6. Sensitivity sliders send `{"type":"config", …}` back to the backend, which
   applies them live (values are clamped to safe ranges).

### Gestures

| Gesture | Meaning |
|---------|---------|
| **Point** (index finger only) | Move the cursor / hover |
| **Pinch** (thumb + index) | Press. Pinch-drag-release draws a wall, moves a wall or corner, slides a door, or places a door/window |
| **Open palm, held** (0.6 s) | Next tool: SELECT → WALL → DOOR → WINDOW → ROTATE |
| **Fist, held** (0.6 s) | Confirm: finish the wall chain / deselect |
| **V-sign, held** (index + middle finger, 0.6 s) | Undo |
| **Wrist roll while pinching** (ROTATE tool) | Rotate the wall |
| **Both hands pinching** | Wall selected: scale its length and rotate it. Nothing selected: zoom (2D), or zoom and orbit (3D) |

Stabilisation, against accidental commands:
- **Pinch hysteresis:** a pinch starts below a 0.30 ratio and ends above 0.45.
- **Debounce:** a pose must persist for 3 frames.
- **Cursor smoothing:** One Euro filter.
- **Hold gestures:** need a 0.6 s hold, a 1 s cooldown, and fire once per hold.
- **Brief tracking dropouts** (under 0.3 s) are ignored.
- **Losing the hand during a drag cancels it** (it never commits a half-finished edit).
- **Two-hand gestures cancel any one-hand drag.**

All of these can be tuned in the **HAND panel → ⚙**.

### The HAND panel

All hand tracking lives in one small floating panel over the workspace, so the
plan and 3D view keep almost the whole screen:

* **Drag** it by its black header; it remembers where you left it. **Fold** it to
  one line with **–**, a double-click on the header, or the **H** key.
* **Live camera** with the hand skeletons, plus tracking quality: frames per
  second, detection delay (ms) and hand confidence.
* **Current pose and tool**, a **hold bar** that shows which command is about to
  fire (NEXT TOOL / CONFIRM / UNDO), and a **hint line** telling you what each
  gesture does right now.
* **Command log** of the last four gesture commands.
* **PAUSE CAM / RESUME CAM** releases the webcam (saves battery) without closing the app.
* **CALIBRATE**: for 5 seconds, sweep your pointing hand over the area that
  is comfortable to reach. That area then maps onto the whole workspace, so
  small, relaxed movements reach every corner. **RESET CALIBRATION** returns to
  the default.
* **⚙ settings**:
  * **Feel** presets: *Precise* (steadiest), *Balanced*, *Fast* (most responsive).
  * **Cursor hand**: Auto, Right or Left.
  * **Cursor point**: *Index knuckle* (default, steadiest: it does not jump when
    you pinch) or *Fingertip*.
  * Pinch threshold, cursor steadiness, hold time and confirm frames.
  * The full gesture guide.

While drawing walls, the hand cursor jumps to the point the corner will snap to
(blue outline) and shows the live wall length. A pinch made over the HAND panel
is ignored, so it never draws by accident.

## 5. Main implementation challenges (and how they are handled)

* **Noisy landmarks vs. precise dimensions.** Hands are good for intent, not
  millimetres. Every point therefore snaps to existing corners, walls, the grid
  and right angles. Exact values are typed in (`4.25`, `425cm`) or edited in the
  properties panel.
* **Keeping the topology valid.** A wall ending on another wall splits it
  (a T-junction). Moving a corner moves every wall at that corner. Crossing and
  overlapping walls are refused.
* **Rooms from walls.** Rooms are the enclosed faces of the wall graph, found by
  always taking the next clockwise edge at every corner. This handles L-shapes,
  partitions and multiple rooms. Area uses the shoelace formula on wall centre
  lines.
* **Openings in 3D.** Each wall is cut into solid boxes around its doors and
  windows, with sill and lintel pieces. Wall ends extend by half the
  neighbouring thickness so corners close without gaps.
* **Lost tracking.** Short gaps are bridged. Longer ones cancel the current
  operation and show a message.

---

## 6. Installation (Windows 10/11)

Requirements: Windows 10/11 64-bit, an internet connection for the first
start, a webcam (optional), and a current Chrome or Edge.

**Nothing else to install:** double-click **`START.bat`**. If 64-bit Python 3.11
is missing, it downloads the official installer from python.org and installs
it for the current user (no administrator rights), then installs the packages.
The first start takes about 5 minutes; later starts take seconds. If Windows
shows "Windows protected your PC", click **More info → Run anyway**.

Manual setup (any OS), with 64-bit Python 3.10 or 3.11:

```powershell
cd "C:\path\to\gesture-architect"
py -3.11 -m venv .venv
.\.venv\Scripts\Activate.ps1          # if blocked: Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
python -m pip install --upgrade pip
pip install -r requirements.txt
```

Keep the project **outside OneDrive** (e.g. `C:\Users\<you>\GestureArchitect`).
OneDrive syncing the `.venv` folder slows down or breaks `pip install`.

## 7. Running

**Easiest (Windows):** double-click **`START.bat`** in the project folder.
On the first start it sets up Python packages, then it opens the app. A black
window stays open showing **GESTURE ARCHITECT IS RUNNING**; that is normal,
not stuck. Keep it open while you work, and close it (or press Ctrl+C) to stop.

**Something wrong?** Double-click **`DIAGNOSE.bat`**. It checks Python,
packages, ports, app version and every camera (with time limits), and prints
PASS / FAIL for each.

Or from PowerShell:

```powershell
python backend\main.py
```

This starts the server, opens `http://127.0.0.1:8000/` in your browser, and
starts hand tracking. On first start, the hand model (~8 MB) downloads into `models\`.

| Option | Effect |
|--------|--------|
| `--camera 1` | Use another webcam |
| `--no-camera` | Mouse and keyboard only |
| `--no-browser` | Don't open a browser tab |
| `--http-port 8001 --ws-port 8766` | Use other ports |
| `--debug` | Verbose logs; lets tests inject gesture events |

Press **Ctrl+C** in the terminal to stop.

### Quick start

The fastest way to build: press **Q** (ROOM) and drag rectangles. Then **D** / **N**
for doors and windows, and **U** to furnish. Edit anything by selecting it and
using the big action bar at the top.

1. Click **SAMPLE** to load a 7 × 5 m plan with two rooms, or press **W** to draw.
2. Draw walls by clicking (or pinching) corners. To make a wall exactly 4 m,
   start it, aim in its direction, type `4`, then press **Enter**. The wall is
   placed and drawing continues from its end. Press **Enter** again, or hold a
   **fist**, to finish.
3. Close a loop to create a room. Its area appears automatically.
4. Press **D** or **N** and click a wall to add a door or window.
5. Press **V** and select a wall to edit its length, height, thickness, angle and
   material in **Properties**.
6. Use the **2D / 2D+3D / 3D** buttons (or keys 1, 2, 3) to switch views.
   Orbit the 3D view with the mouse; scroll to zoom.

### Keyboard and mouse

| Key | Action |
|-----|--------|
| V / W / Q / D / N / U / R | Select / Wall / Room / Door / Window / Furniture / Rotate tool |
| Ctrl+D | Duplicate the selected wall or furniture |
| digits, `.`, `cm`, `mm` | Type an exact wall length while drawing |
| Enter, double-click | Place the typed length / finish the wall chain |
| Esc | Cancel drawing / deselect |
| Delete / Backspace | Delete selection (a selected room deletes its own walls, keeping shared ones) |
| Arrows (+Shift) | Move the selected wall or furniture by 1 (or 10) grid steps; slide a door/window |
| L | Lock / unlock the selection |
| Enter / Esc (while a preview is shown) | Accept / reject the change |
| Shift while dragging (mouse) | Move freely (ignore axis lock) |
| [ / ] | Rotate the selected wall by −15° / +15° |
| Ctrl+Z / Ctrl+Y | Undo / redo |
| Ctrl+S | Save JSON |
| F | Fit both views to the model |
| H | Fold / unfold the HAND panel |
| 1 / 2 / 3 | 2D / split / 3D view |
| Wheel / right- or middle-drag / Space+drag | Zoom / pan the plan |

## 8. Units and measurements

* The model stores **metres** everywhere. The plan uses x to the right and
  y downwards. In 3D, X = x, Z = y, and Y points up from the floor at 0.
* **Drawing scale** (Drawing → Scale) sets how many screen pixels one metre
  covers at 100 % zoom (default 100 px/m). Zooming changes only the view; the
  plan label shows the current pixels per metre.
* Wall length is the **centre-line** length. Room area is the polygon through
  wall centre lines. Openings are positioned by their **centre offset** from the
  wall start, with width, height and sill height.
* Values are rounded to 1 µm to remove floating-point noise, and tests compare
  with explicit tolerances.

## 9. Tests

```powershell
python -m unittest discover -s tests -v       # gesture recognition and command mapping
node --test "tests/js/*.test.mjs"              # geometry, measurement, model (needs Node.js 20+)
```

They cover:
- pixel ↔ metre conversion
- wall lengths and endpoint connections
- corner and grid snapping
- room areas (rectangle, L-shape, split rooms)
- 2D → 3D wall pieces with doors and windows
- door and window constraints
- serialisation round trips and broken-file rejection
- undo/redo
- gesture → command mapping, including debouncing, cooldowns, lost hands and two-hand gestures

## 10. Troubleshooting

| Problem | Fix |
|---------|-----|
| The PowerShell window "hangs" after starting | That is the app running. Look for **GESTURE ARCHITECT IS RUNNING** and open http://127.0.0.1:8000/. Keep the window open. |
| HAND panel says "camera did not respond" | A camera driver hang: close Teams/Zoom/Camera app/Ghost Lab, run `DIAGNOSE.bat` to see which camera index works, then `START.bat --camera 1` if needed. |
| Tracking panel says **OFFLINE** | The backend is not running. Start `python backend\main.py`. Mouse and keyboard keep working. |
| **"No camera found" / "returned no image"** | Close Teams, Zoom or the Camera app. Check *Settings → Privacy & security → Camera → Let desktop apps access your camera*. Try `--camera 1`. |
| **Hand model download fails** | Download `hand_landmarker.task` from the URL printed in the console and save it to `models\hand_landmarker.task`. |
| **Port already in use** | Another copy is running: close it, or use `--http-port 8001 --ws-port 8766`. |
| Blank page / "Failed to load module script" | Open the app through `http://127.0.0.1:8000/`, not by double-clicking `index.html`. |
| Cursor jittery or laggy | HAND panel → ⚙ → Feel: *Precise* for steadier, *Fast* for quicker. Use good, even light on your hands. |
| Hard to reach the screen edges | HAND panel → **CALIBRATE** and sweep the area you can reach comfortably. |
| Pinches missed or triggered by accident | Adjust *Pinch threshold*. Raise *Confirm frames* for fewer accidental commands. |
| Things land slightly off where I aimed | Keep *Cursor point* on *Index knuckle*, press-adjust-release (placement happens on release), use the ← ↑ ↓ → buttons for the last centimetres, and LOCK what is finished. |
| "Accept ✓ or reject ✕ the preview first" | A change is waiting at the top of the drawing. Fist/Enter keeps it, V-sign/Esc throws it away. |
| "… is locked" | Select it and press **🔓 UNLOCK** (or SETTINGS → UNLOCK ALL). |
| The wrong hand moves the cursor | HAND panel → ⚙ → *Cursor hand*: Right or Left. |
| "Walls cannot cross" | End the wall *on* the other wall to create a junction instead. |
| "Opening does not fit" | Use a longer wall, a narrower opening, or move it away from the wall ends and other openings. |

## 11. Development phases and status

| Phase | Status |
|-------|--------|
| 1. Project structure, camera, hand tracking | ✅ |
| 2. Gesture recognition, basic selection | ✅ |
| 3. 2D editor with accurate dimensions | ✅ |
| 4. Geometry and constraints (snapping, junctions, rooms, validation) | ✅ |
| 5. 3D walls from 2D plans (incremental) | ✅ |
| 6. Doors, windows, floors, ceilings | ✅ |
| 7. Gesture-based 3D manipulation (move, rotate, two-hand scale, orbit) | ✅ |
| 8. Save / load / undo / redo / validation | ✅ |
| 9. Tests and usability | ✅ automated tests; real-webcam tuning still to be done on your hardware |

Ideas for next steps: multiple storeys, wall openings typed by catalogue,
DXF/IFC export, room labels in 3D, and dimension chains for openings.

## Licences

Three.js (frontend/vendor) is © three.js authors, MIT licence; see
`frontend/vendor/THREE_LICENSE.txt`. The MediaPipe hand model is downloaded from
Google under its own terms.
