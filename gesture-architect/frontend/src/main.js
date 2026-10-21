// Application bootstrap: creates the model and views, and routes mouse, keyboard
// and hand-gesture input to them.

import { ChangeApproval } from './approval.js';
import { AppState } from './app_state.js';
import { BuildingGenerator } from './building_generator.js';
import { FloorPlanEditor } from './floor_plan.js';
import { GestureClient } from './gesture_client.js';
import { History } from './history.js';
import { ArchitecturalModel, ModelError } from './model.js';
import { ObjectManipulator } from './object_manipulation.js';
import { SceneManager, Viewport3DInput } from './scene_manager.js';
import { UIController } from './ui_controller.js';

const AUTOSAVE_KEY = 'gesture-architect:autosave';
const CALIB_KEY = 'gesture-architect:calibration';
// Camera edges are hard to reach, so by default the inner 76 % of the image maps to the whole window.
// CALIBRATE replaces this with the area the user actually sweeps.
const DEFAULT_CALIB = { x0: 0.12, x1: 0.88, y0: 0.12, y1: 0.88 };

class App {
  constructor() {
    this.model = new ArchitecturalModel();
    this.history = new History(this.model);
    this.state = new AppState();
    this.notify = (text, level) => this.ui?.notify(text, level);
    this.manip = new ObjectManipulator({ model: this.model, history: this.history, notify: this.notify });
    // Walls drawn in one chain form one preview, so you accept the whole chain once.
    this.approval = new ChangeApproval({
      model: this.model, history: this.history,
      canMerge: (a, b) => a === 'Draw wall' && b === 'Draw wall' && Boolean(this.editor?.chain),
    });

    this.editor = new FloorPlanEditor(document.getElementById('plan'), {
      model: this.model, history: this.history, state: this.state, manipulator: this.manip, notify: this.notify,
    });
    this.scene = new SceneManager(document.getElementById('viewport3d'));
    this.building = new BuildingGenerator(this.scene.scene);
    this.scene.pickRoot = this.building.root;
    this.editor.approval = this.approval;
    this.input3d = new Viewport3DInput({ sceneManager: this.scene, state: this.state, manipulator: this.manip });

    const wsPort = new URLSearchParams(location.search).get('ws') || '8765';
    this.gestures = new GestureClient(`ws://${location.hostname || '127.0.0.1'}:${wsPort}`);
    this.ui = new UIController(this);

    this.model.onChange(() => this._modelChanged());
    this.state.addEventListener('selection', () => {
      this.building.setSelection(this.state.selection);
      this.scene.invalidate();
      this.editor.invalidate();
    });
    this.state.addEventListener('options', () => this.editor.invalidate());
    this.approval.addEventListener('change', () => this._previewChanged());
    this.state.addEventListener('tool', () => this.editor.pointerCancel());

    this._bindPlanMouse();
    this._bind3DMouse();
    this._bindGestures();
    this._restoreAutosave();
    this._modelChanged();
    this.ui.refreshPlanLabel();
    this.gestures.connect();
  }

  // ------------------------------------------------------------ model updates
  _modelChanged() {
    const sel = this.state.selection;
    if (sel && !this._exists(sel)) this.state.select(null);
    this.building.sync(this.model);
    this.scene.invalidate();
    this.editor.invalidate();
    this.ui.refreshModelStats();
    if (!this.manip.active) {
      this.ui.renderProperties();
      this.ui.renderContextBar();
    }
    clearTimeout(this._saveTimer);
    this._saveTimer = setTimeout(() => {
      try { localStorage.setItem(AUTOSAVE_KEY, JSON.stringify(this.model.toJSON())); } catch { /* storage unavailable */ }
    }, 400);
  }

  _exists(sel) {
    if (sel.kind === 'wall') return Boolean(this.model.getWall(sel.id));
    if (sel.kind === 'opening') return Boolean(this.model.getOpening(sel.id));
    if (sel.kind === 'room') return Boolean(this.model.getRoom(sel.id));
    if (sel.kind === 'furniture') return Boolean(this.model.getFurniture(sel.id));
    return false;
  }

  _restoreAutosave() {
    let text = null;
    try { text = localStorage.getItem(AUTOSAVE_KEY); } catch { /* storage unavailable */ }
    if (!text) return;
    try {
      this.model.loadJSON(JSON.parse(text));
      this.editor.fitView();
      this.notify('Restored your last session.', 'ok');
    } catch {
      /* ignore a corrupt autosave */
    }
  }

  // ------------------------------------------------------------ actions
  _report(result, okText) {
    if (result && result.ok === false) this.notify(result.error, 'error');
    else if (okText) this.notify(okText, 'ok');
    return result;
  }

  applyWallPatch(id, patch) {
    return this._report(this.history.record('Edit wall', () => this.model.updateWall(id, patch)));
  }

  applyOpeningPatch(id, patch) {
    return this._report(this.history.record('Edit opening', () => this.model.updateOpening(id, patch)));
  }

  updateSettings(patch) {
    return this._report(this.history.record('Settings', () => this.model.updateSettings(patch)), 'Defaults for new walls updated.');
  }

  renameRoom(id, name) {
    return this._report(this.history.record('Rename room', () => this.model.renameRoom(id, name)));
  }

  deleteSelection() {
    const r = this.manip.deleteSelection(this.state.selection);
    if (r.ok) {
      this.state.select(null);
      this.notify('Deleted.');
    }
  }

  /** Move the selection by (dx, dy) metres: walls / furniture move, doors and windows slide. */
  nudge(dx, dy) {
    const sel = this.state.selection;
    if (sel?.kind === 'wall' || sel?.kind === 'furniture') return this.manip.nudge(sel, dx, dy);
    if (sel?.kind === 'opening') {
      const o = this.model.getOpening(sel.id), w = o && this.model.getWall(o.wallId);
      if (!w) return null;
      const d = { x: w.end.x - w.start.x, y: w.end.y - w.start.y }, len = Math.hypot(d.x, d.y);
      const along = (dx * d.x + dy * d.y) / len;         // arrow direction projected on the wall
      const step = Math.abs(along) < 1e-9 ? Math.hypot(dx, dy) : along;
      return this.applyOpeningPatch(sel.id, { offset: o.offset + step });
    }
    return null;
  }

  /** LOCK / UNLOCK the selection (a room locks its walls, doors and windows). */
  toggleLock() {
    const sel = this.state.selection;
    if (!sel) return this.notify('Select something to lock.', 'error');
    const lock = !this.model.isLocked(sel);
    const r = this._report(this.history.record(lock ? 'Lock' : 'Unlock', () => this.model.setLocked(sel, lock)));
    if (r.ok) this.notify(lock ? 'Locked: it cannot be moved, resized or deleted until you unlock it.' : 'Unlocked.', 'ok');
    return r;
  }

  setAllLocked(lock) {
    const r = this._report(this.history.record(lock ? 'Lock all walls' : 'Unlock all', () => this.model.setAllLocked(lock)));
    if (r.ok) this.notify(lock ? `Locked ${r.count} walls, doors and windows. Furniture stays movable.` : 'Everything unlocked.', 'ok');
    return r;
  }

  applyFurniturePatch(id, patch) {
    return this._report(this.history.record('Edit item', () => this.model.updateFurniture(id, patch)));
  }

  duplicateSelection() {
    const r = this.manip.duplicate(this.state.selection);
    if (r.ok) {
      this.state.select({ kind: this.state.selection.kind, id: r.id });
      this.notify('Duplicated.', 'ok');
    }
  }

  splitSelection() {
    const r = this.manip.splitWall(this.state.selection);
    if (r.ok) this.notify('Wall split in two — drag the new corner to shape it.', 'ok');
  }

  rotateSelection(deg) {
    this.manip.rotateStep(this.state.selection, deg);
  }

  // ------------------------------------------------------------ preview: accept / reject
  _previewChanged() {
    const pending = this.approval.pending;
    this.building.setPending(pending ? pending.diff.touched : null);
    this.scene.invalidate();
    this.editor.invalidate();
    this.ui.renderApproval();
    this.ui.renderContextBar();
  }

  acceptPreview() {
    if (!this.approval.pending) return false;
    const title = this.approval.title;
    this.editor.pointerCancel();             // also ends a wall chain
    this.approval.accept();
    this.notify(`Accepted ✓ ${title}`, 'ok');
    this.ui.logCommand(`ACCEPT ✓ ${title.toUpperCase()}`);
    return true;
  }

  rejectPreview() {
    if (!this.approval.pending) return false;
    const title = this.approval.title;
    this.editor.pointerCancel();
    this.approval.reject();
    this.notify(`Rejected ✕ ${title} — nothing changed.`);
    this.ui.logCommand(`REJECT ✕ ${title.toUpperCase()}`);
    return true;
  }

  undo() {
    if (this.rejectPreview()) return;        // while previewing, undo = reject
    this.editor.pointerCancel();
    const label = this.history.undo();
    this.notify(label ? `Undo: ${label}` : 'Nothing to undo.');
  }

  redo() {
    if (this.approval.pending) return this.notify(this.approval.guard(), 'error');
    this.editor.pointerCancel();
    const label = this.history.redo();
    this.notify(label ? `Redo: ${label}` : 'Nothing to redo.');
  }

  newModel() {
    if (this.model.walls.size && !confirm('Start a new, empty model? Unsaved work will be lost (you can still undo).')) return;
    this.history.record('New model', () => { this.model.clear(); return { ok: true }; });
    this.state.select(null);
    this.editor.fitView();
    this.notify('New model.');
  }

  loadSample() {
    const r = this.history.record('Sample', () => {
      this.model.clear();
      const pts = [[0, 0], [7, 0], [7, 5], [0, 5]];
      for (let i = 0; i < 4; i++) {
        const res = this.model.addWall({ start: { x: pts[i][0], y: pts[i][1] }, end: { x: pts[(i + 1) % 4][0], y: pts[(i + 1) % 4][1] } });
        if (!res.ok) return res;
      }
      const partition = this.model.addWall({ start: { x: 4, y: 0 }, end: { x: 4, y: 5 }, thickness: 0.12, material: 'plaster' });
      if (!partition.ok) return partition;
      const wallAt = (x, y) => this.model.wallList().find((w) => Math.abs((w.start.x + w.end.x) / 2 - x) < 1e-6 && Math.abs((w.start.y + w.end.y) / 2 - y) < 1e-6);
      this.model.addOpening({ type: 'door', wallId: wallAt(2, 5).id, offset: 1.2 });
      this.model.addOpening({ type: 'door', wallId: wallAt(4, 2.5).id, offset: 3.4 });
      this.model.addOpening({ type: 'window', wallId: wallAt(2, 0).id, offset: 2.0, width: 1.6 });
      this.model.addOpening({ type: 'window', wallId: wallAt(5.5, 0).id, offset: 1.5 });
      this.model.addOpening({ type: 'window', wallId: wallAt(7, 2.5).id, offset: 2.5 });
      this.model.addFurniture({ type: 'sofa', x: 2, y: 4.2 });
      this.model.addFurniture({ type: 'table', x: 2, y: 1.8 });
      this.model.addFurniture({ type: 'chair', x: 1.4, y: 1.05, rotation: 180 });
      this.model.addFurniture({ type: 'chair', x: 2.6, y: 2.55 });
      this.model.addFurniture({ type: 'bed', x: 5.5, y: 1.3 });
      this.model.addFurniture({ type: 'wardrobe', x: 5.5, y: 4.55 });
      return { ok: true };
    });
    this._report(r, 'Sample: 7 × 5 m plan, two furnished rooms, 3 m walls.');
    this.fit();
  }

  save() {
    const blob = new Blob([JSON.stringify(this.model.toJSON(), null, 2)], { type: 'application/json' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = `gesture-architect-${new Date().toISOString().slice(0, 16).replace(/[:T]/g, '-')}.json`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
    this.notify('Model saved as JSON.', 'ok');
  }

  async loadFile(file) {
    if (this.approval.pending) return this.notify(this.approval.guard(), 'error');
    try {
      const doc = JSON.parse(await file.text());
      const before = this.model.snapshot();
      this.model.loadJSON(doc);
      this.history._push('Load file', before);
      this.state.select(null);
      this.fit();
      this.notify(`Loaded ${file.name}.`, 'ok');
    } catch (err) {
      const msg = err instanceof ModelError ? err.message : `Could not read ${file.name}: ${err.message}`;
      this.notify(msg.split('\n')[0], 'error');
      alert(msg);
    }
  }

  fit() {
    this.editor.fitView();
    this.scene.frame(this.building.bounds());
    this.ui.refreshPlanLabel();
  }

  setCeilings(on) {
    this.building.setShowCeilings(on, this.model);
    this.scene.invalidate();
  }

  onViewChanged() {
    requestAnimationFrame(() => { this.editor.resize(); this.scene.resize(); });
  }

  // ------------------------------------------------------------ mouse input
  _bindPlanMouse() {
    const canvas = document.getElementById('plan');
    let panning = null;
    const local = (e) => {
      const r = canvas.getBoundingClientRect();
      return [e.clientX - r.left, e.clientY - r.top];
    };
    canvas.addEventListener('pointerdown', (e) => {
      canvas.setPointerCapture(e.pointerId);
      const [x, y] = local(e);
      if (e.button === 1 || e.button === 2 || (e.button === 0 && this._spaceDown)) {
        panning = { x: e.clientX, y: e.clientY };
        return;
      }
      if (e.button === 0) this.editor.pointerDown(x, y, { source: 'mouse' });
    });
    canvas.addEventListener('pointermove', (e) => {
      if (panning) {
        this.editor.pan(e.clientX - panning.x, e.clientY - panning.y);
        panning = { x: e.clientX, y: e.clientY };
        return;
      }
      const [x, y] = local(e);
      this.editor.pointerMove(x, y, { source: 'mouse', shift: e.shiftKey });
    });
    canvas.addEventListener('pointerup', (e) => {
      if (panning) { panning = null; return; }
      const [x, y] = local(e);
      this.editor.pointerUp(x, y);
    });
    canvas.addEventListener('dblclick', () => this.editor.confirm());
    canvas.addEventListener('contextmenu', (e) => e.preventDefault());
    canvas.addEventListener('wheel', (e) => {
      e.preventDefault();
      const [x, y] = local(e);
      this.editor.wheel(x, y, e.deltaY);
      this.ui.refreshPlanLabel();
    }, { passive: false });
    window.addEventListener('keydown', (e) => { if (e.code === 'Space' && e.target === document.body) { this._spaceDown = true; e.preventDefault(); } });
    window.addEventListener('keyup', (e) => { if (e.code === 'Space') this._spaceDown = false; });
  }

  _bind3DMouse() {
    const container = document.getElementById('viewport3d');
    const local = (e) => {
      const r = container.getBoundingClientRect();
      return [e.clientX - r.left, e.clientY - r.top];
    };
    // Capture phase: decide before OrbitControls whether this press drags a wall.
    container.addEventListener('pointerdown', (e) => {
      if (e.button !== 0) return;
      const [x, y] = local(e);
      this.input3d.pointerDown(x, y, { source: 'mouse' });
    }, true);
    window.addEventListener('pointermove', (e) => {
      if (!this.input3d.press || this.input3d.press.source !== 'mouse') return;
      const [x, y] = local(e);
      this.input3d.pointerMove(x, y, { source: 'mouse', shift: e.shiftKey });
    });
    window.addEventListener('pointerup', () => {
      if (this.input3d.press?.source === 'mouse') this.input3d.pointerUp();
    });
  }

  // ------------------------------------------------------------ hand gestures
  /** What the hand can do right now, shown in the hand panel. */
  gestureHint() {
    const tool = this.state.tool, sel = this.state.selection;
    if (this.approval.pending) return 'PREVIEW: hold FIST = ACCEPT ✓ · hold V-SIGN = REJECT ✕ · or pinch a button';
    if (this._calibrating) return 'CALIBRATING: sweep your pointing hand over a comfortable area.';
    if (tool === 'wall') {
      return this.editor.chain
        ? 'PINCH = next corner · type a length + Enter · FIST = finish · V = undo'
        : 'PINCH = start a wall (drag & release for one wall) · PALM = next tool';
    }
    if (tool === 'room') {
      return this.editor.roomStart
        ? 'PINCH / RELEASE = opposite corner · live size shown · FIST = cancel'
        : 'PINCH-DRAG = draw a whole room · rooms side by side share a wall';
    }
    if (tool === 'furniture') return 'PINCH = place the item · PINCH a name in the top bar to change item';
    if (sel?.kind === 'furniture') return 'PINCH-DRAG = move · top bar: ROTATE / DUPLICATE / DELETE';
    if (tool === 'door' || tool === 'window') return `PINCH on a wall = place a ${tool} · PALM = next tool`;
    if (tool === 'rotate') return sel?.kind === 'wall' ? 'PINCH the wall + turn your wrist = rotate' : 'PINCH a wall to rotate it';
    if (sel?.kind === 'wall') return 'PINCH-DRAG = move · 2× PINCH = scale / rotate · FIST = deselect · V = undo';
    if (sel?.kind === 'opening') return 'PINCH-DRAG = slide along the wall · FIST = deselect';
    return 'POINT = aim · PINCH = select / drag · PALM = next tool · 2× PINCH = zoom / orbit';
  }

  startCalibration() {
    if (this.gestures.status !== 'connected') {
      this.notify('Start the backend first: calibration needs the camera.', 'error');
      return;
    }
    this._calibrating = { start: performance.now(), xs: [], ys: [] };
    this.ui.showCalibration('Sweep your pointing hand slowly over the area you want to use — reach all four corners.', 5);
    this.ui.logCommand('CALIBRATION STARTED');
  }

  _calibrationTick(ev) {
    const c = this._calibrating;
    c.xs.push(ev.x);
    c.ys.push(ev.y);
    const left = 5 - (performance.now() - c.start) / 1000;
    if (left > 0) {
      this.ui.showCalibration('Sweep your pointing hand slowly over the area you want to use — reach all four corners.', Math.ceil(left));
      return;
    }
    this._calibrating = null;
    this.ui.showCalibration(null);
    const pct = (arr, q) => { const v = [...arr].sort((m, n) => m - n); return v[Math.min(v.length - 1, Math.floor(q * v.length))]; };
    if (c.xs.length < 20) {
      this.notify('Calibration failed: no hand seen. Keep one hand in view and try again.', 'error');
      return;
    }
    const cal = { x0: pct(c.xs, 0.03), x1: pct(c.xs, 0.97), y0: pct(c.ys, 0.03), y1: pct(c.ys, 0.97) };
    if (cal.x1 - cal.x0 < 0.15 || cal.y1 - cal.y0 < 0.12) {
      this.notify('Calibration failed: move your hand over a larger area and try again.', 'error');
      return;
    }
    this.calibration = cal;
    try { localStorage.setItem(CALIB_KEY, JSON.stringify(cal)); } catch { /* storage unavailable */ }
    this.notify('Calibrated: your sweep now covers the whole screen.', 'ok');
    this.ui.logCommand('CALIBRATED');
  }

  resetCalibration() {
    this.calibration = { ...DEFAULT_CALIB };
    try { localStorage.removeItem(CALIB_KEY); } catch { /* storage unavailable */ }
    this.notify('Calibration reset to the default area.');
  }

  _bindGestures() {
    const cursorEl = document.getElementById('hand-cursor');
    const hud = document.getElementById('hand-hud');
    let pressed = null;           // pane that received pinch_start
    let twoHand = null;
    try { this.calibration = { ...DEFAULT_CALIB, ...JSON.parse(localStorage.getItem(CALIB_KEY) || '{}') }; } catch { this.calibration = { ...DEFAULT_CALIB }; }

    const panes = {
      plan: {
        el: document.getElementById('pane-plan'),
        down: (x, y, i) => this.editor.pointerDown(x, y, i),
        move: (x, y, i) => this.editor.pointerMove(x, y, i),
        up: (x, y) => this.editor.pointerUp(x, y),
        cancel: () => this.editor.pointerCancel(),
      },
      view3d: {
        el: document.getElementById('pane-3d'),
        down: (x, y, i) => this.input3d.pointerDown(x, y, i),
        move: (x, y, i) => this.input3d.pointerMove(x, y, i),
        up: () => this.input3d.pointerUp(),
        cancel: () => this.input3d.pointerCancel(),
      },
    };

    // The hand works like a mouse over the WHOLE window, so every button is reachable.
    const toScreen = (ev) => {
      const c = this.calibration;
      const m = (v, lo, hi) => Math.min(1, Math.max(0, (v - lo) / Math.max(0.05, hi - lo)));
      return { x: m(ev.x, c.x0, c.x1) * (window.innerWidth - 1), y: m(ev.y, c.y0, c.y1) * (window.innerHeight - 1) };
    };
    // Any button / toggle under the hand cursor can be pinched like a mouse click.
    // MAGNET: buttons attract the cursor (40 px in panels, 16 px over the drawing),
    // so a slightly shaky hand still hits the button it is aiming at.
    const CLICKABLE = 'button, label.check, summary, [data-furn]';
    const domTarget = (sx, sy) => {
      const el = document.elementFromPoint(sx, sy);
      if (!el) return null;
      const onDrawing = el.tagName === 'CANVAS' || !!el.closest('#viewport3d');
      const direct = onDrawing ? null : el.closest(CLICKABLE);
      if (direct && !direct.disabled) return direct;
      const radius = onDrawing ? 16 : 40;
      let best = null, bestD = radius;
      for (const cand of document.querySelectorAll(CLICKABLE)) {
        if (cand.disabled || cand.closest('[hidden]')) continue;
        const r = cand.getBoundingClientRect();
        if (!r.width || !r.height) continue;
        const d = Math.hypot(Math.max(r.left - sx, 0, sx - r.right), Math.max(r.top - sy, 0, sy - r.bottom));
        if (d < bestD) { best = cand; bestD = d; }
      }
      return best;
    };
    let hovered = null, pressedDom = null;
    const setHover = (el) => {
      if (el === hovered) return;
      hovered?.classList.remove('hand-hover');
      hovered = el;
      hovered?.classList.add('hand-hover');
    };
    const overHud = (sx, sy) => {
      const r = hud.getBoundingClientRect();
      return sx >= r.left && sx <= r.right && sy >= r.top && sy <= r.bottom;
    };
    const paneAt = (sx, sy) => {
      if (overHud(sx, sy)) return null;          // the hand panel is not a drawing surface
      for (const pane of Object.values(panes)) {
        const r = pane.el.getBoundingClientRect();
        if (r.width && sx >= r.left && sx <= r.right && sy >= r.top && sy <= r.bottom) return { pane, r };
      }
      return null;
    };
    const local = (target, s) => [s.x - target.r.left, s.y - target.r.top];

    const placeCursor = (s, ev, target) => {
      let x = s.x, y = s.y, snapped = false, extra = '';
      const magnet = pressedDom || hovered;
      if (magnet) {                              // sit on the button the magnet picked
        const r = magnet.getBoundingClientRect();
        x = r.left + r.width / 2;
        y = r.top + r.height / 2;
        snapped = true;
      }
      // In the plan, show the cursor where the corner will actually land (snapped), plus the live length.
      if (!magnet && target?.pane === panes.plan && this.state.tool === 'wall' && this.editor.snap) {
        const p = this.editor.view.worldToScreen(this.editor.snap.point);
        x = p.x + target.r.left;
        y = p.y + target.r.top;
        snapped = this.editor.snap.kind !== 'free';
        if (this.state.live) extra = ` · ${this.state.live.typed || this.state.live.length.toFixed(2) + ' m'}`;
      }
      cursorEl.hidden = false;
      cursorEl.style.left = `${x}px`;
      cursorEl.style.top = `${y}px`;
      cursorEl.dataset.pose = ev.pose;
      cursorEl.classList.toggle('snapped', snapped);
      cursorEl.querySelector('.pose').textContent = `${ev.pose.replace('_', ' ').toUpperCase()} · ${this.state.tool.toUpperCase()}${extra}`;
      cursorEl.querySelector('.hold').style.width = `${Math.round(ev.hold * 40)}px`;
    };

    const handle = (ev) => {
      switch (ev.type) {
        case 'cursor': {
          if (this._calibrating) this._calibrationTick(ev);
          const s = toScreen(ev);
          this.ui.setPose(ev.pose, ev.hold, ev.hands, { holdPose: ev.holdPose, hand: ev.hand });
          setHover(pressed ? null : domTarget(s.x, s.y));
          const target = pressed || (hovered ? null : paneAt(s.x, s.y));
          if (target && !twoHand) target.pane.move(...local(target, s), { source: 'hand', angle: ev.angle });
          placeCursor(s, ev, target);
          this.ui.setHint(this.gestureHint());
          break;
        }
        case 'pinch_start': {
          if (this._calibrating) break;
          const s = toScreen(ev);
          pressedDom = domTarget(s.x, s.y);
          if (pressedDom) {
            pressedDom.classList.add('hand-press');
            break;
          }
          pressed = paneAt(s.x, s.y);
          if (pressed) pressed.pane.down(...local(pressed, s), { source: 'hand', angle: ev.angle });
          break;
        }
        case 'pinch_move':
          if (pressed) pressed.pane.move(...local(pressed, toScreen(ev)), { source: 'hand', angle: ev.angle });
          break;
        case 'pinch_end': {
          if (pressedDom) {
            const s = toScreen(ev);
            pressedDom.classList.remove('hand-press');
            if (domTarget(s.x, s.y) === pressedDom) {     // released on the same button: click it
              pressedDom.click();
              this.ui.logCommand(`PINCH → ${(pressedDom.textContent || '').trim().replace(/\s+/g, ' ').slice(0, 18)}`);
            }
            pressedDom = null;
            break;
          }
          if (pressed) pressed.pane.up(...local(pressed, toScreen(ev)));
          pressed = null;
          break;
        }
        case 'pinch_cancel':
          pressedDom?.classList.remove('hand-press');
          pressedDom = null;
          if (pressed) pressed.pane.cancel();
          pressed = null;
          break;
        case 'hand_lost':
          if (pressed) {
            pressed.pane.cancel();
            this.notify('Hand lost — the current operation was cancelled.', 'error');
            this.ui.logCommand('HAND LOST · CANCELLED');
          }
          pressed = null;
          pressedDom?.classList.remove('hand-press');
          pressedDom = null;
          setHover(null);
          cursorEl.hidden = true;
          this.ui.setPose(null, 0, 0);
          break;
        case 'tool_next':
          this.state.nextTool();
          this.notify(`Tool: ${this.state.tool.toUpperCase()} (open palm)`);
          this.ui.logCommand(`PALM → ${this.state.tool.toUpperCase()}`);
          break;
        case 'confirm':
          if (pressed) break;                        // never accept in the middle of a drag
          if (this.acceptPreview()) break;
          this.editor.confirm();
          this.ui.logCommand('FIST → CONFIRM');
          break;
        case 'undo':
          if (pressed) { pressed.pane.cancel(); pressed = null; }
          this.undo();
          this.ui.logCommand('V-SIGN → UNDO');
          break;
        case 'two_hand_start': {
          const s = toScreen(ev);
          const sel = this.state.selection;
          if (sel?.kind === 'wall') {
            this.manip.begin('Scale / rotate wall');
            twoHand = { mode: 'object', id: sel.id };
            this.ui.logCommand('2 HANDS → SCALE / ROTATE');
          } else {
            const target = paneAt(s.x, s.y);
            twoHand = { mode: target?.pane === panes.view3d ? 'camera' : 'plan', target, scale: 1, rotation: 0 };
            this.ui.logCommand(`2 HANDS → ${twoHand.mode === 'camera' ? 'ORBIT / ZOOM' : 'ZOOM'}`);
          }
          break;
        }
        case 'two_hand_move': {
          if (!twoHand) break;
          if (twoHand.mode === 'object') {
            const rot = this.state.snapAngles ? Math.round(ev.rotation / 15) * 15 : ev.rotation;
            this.manip.twoHand(twoHand.id, ev.scale, rot);
          } else if (twoHand.mode === 'camera') {
            this.scene.zoomBy(ev.scale / twoHand.scale);
            this.scene.orbitBy(ev.rotation - twoHand.rotation, 0);
          } else if (twoHand.target) {
            const s = toScreen(ev);
            this.editor.view.zoomAt({ x: s.x - twoHand.target.r.left, y: s.y - twoHand.target.r.top }, ev.scale / twoHand.scale);
            this.editor.invalidate();
            this.ui.refreshPlanLabel();
          }
          twoHand.scale = ev.scale;
          twoHand.rotation = ev.rotation;
          break;
        }
        case 'two_hand_end':
          if (twoHand?.mode === 'object') this.manip.end();
          twoHand = null;
          break;
        case 'status':
          this.ui.setTracking(ev);
          break;
        case 'preview':
          this.ui.setPreview(ev);
          break;
        case 'config':
          this.ui.setGestureConfig(ev);
          break;
        default:
          break;
      }
    };
    this.handleGesture = handle;   // exposed for tests and debugging
    this.gestures.addEventListener('gesture', (e) => handle(e.detail));
    this.gestures.addEventListener('status', (e) => {
      this.ui.setConnection(e.detail);
      if (e.detail !== 'connected') {
        if (pressed) pressed.pane.cancel();
        pressed = null;
        cursorEl.hidden = true;
      }
    });
    this.ui.setConnection(this.gestures.status);
    this.ui.setHint(this.gestureHint());
    for (const ev of ['tool', 'selection']) this.state.addEventListener(ev, () => this.ui.setHint(this.gestureHint()));
  }
}

window.__app = new App();
