// 2D floor-plan editor on a <canvas>. Mouse and hand gestures both arrive through
// pointerDown / pointerMove / pointerUp / pointerCancel with canvas-local pixels,
// so every tool works the same way with either input.

import {
  distance, nearestEndpoint, nearestWall, openingPosition, pointAtDistance, pointInPolygon, pointInRect,
  polygonCentroid, projectOnSegment, rectCorners, snapAngle, snapToGrid, wallDirection, wallLength,
} from './geometry.js';
import { FURNITURE, MATERIALS, OPENING_DEFAULTS } from './model.js';
import { axisLock } from './object_manipulation.js';
import { PlanViewport, formatArea, formatLength, niceScaleBar, parseLength } from './measurement_system.js';

const INK = '#111111';
const PAPER = '#f4f1ea';
const ACCENT = '#ffd400';
const SELECT = '#0047ff';
const ERROR = '#ff3c00';
const SNAP_PX = 14;
const DRAG_PX = 6;

export class FloorPlanEditor {
  constructor(canvas, { model, history, state, manipulator, notify }) {
    this.canvas = canvas;
    this.ctx = canvas.getContext('2d');
    this.model = model;
    this.history = history;
    this.state = state;           // shared app state: tool, selection, grid, snapping…
    this.manip = manipulator;
    this.notify = notify;
    this.view = new PlanViewport({ pxPerMetre: 100 });
    this.chain = null;            // wall drawing: { anchor: {x,y} }
    this.cursor = null;           // last snapped world point
    this.snap = null;             // { point, kind }
    this.hover = null;            // hovered element { kind, id }
    this.press = null;            // pointer-down info
    this.typed = '';              // typed length while drawing
    this._dirty = true;
    this._fitted = false;
    new ResizeObserver(() => this.resize()).observe(canvas.parentElement);
    this.resize();
    const loop = () => {
      if (this._dirty) this.render();
      requestAnimationFrame(loop);
    };
    requestAnimationFrame(loop);
  }

  invalidate() {
    this._dirty = true;
  }

  resize() {
    const rect = this.canvas.parentElement.getBoundingClientRect();
    const dpr = window.devicePixelRatio || 1;
    this.width = Math.max(10, rect.width);
    this.height = Math.max(10, rect.height);
    this.canvas.width = Math.round(this.width * dpr);
    this.canvas.height = Math.round(this.height * dpr);
    this.canvas.style.width = `${this.width}px`;
    this.canvas.style.height = `${this.height}px`;
    this.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    if (!this._fitted && this.width > 50) {
      this.fitView();
      this._fitted = true;
    }
    this.invalidate();
  }

  fitView() {
    const pts = this.model.wallList().flatMap((w) => [w.start, w.end]);
    const b = pts.length
      ? { minX: Math.min(...pts.map((p) => p.x)), minY: Math.min(...pts.map((p) => p.y)), maxX: Math.max(...pts.map((p) => p.x)), maxY: Math.max(...pts.map((p) => p.y)) }
      : null;
    this.view.fit(b, this.width, this.height);
    this.invalidate();
  }

  // ------------------------------------------------------------ snapping
  snapPoint(world, { anchor = null, ignoreWallId = null } = {}) {
    const assist = this.source === 'hand' ? 2 : 1;      // hands are less precise: snap from further away
    const tol = this.view.pxToMetres(SNAP_PX * assist);
    const walls = this.model.wallList().filter((w) => w.id !== ignoreWallId);
    const end = nearestEndpoint(world, walls, tol);
    if (end) return { point: end.point, kind: 'endpoint' };
    const onWall = nearestWall(world, walls, this.view.pxToMetres(SNAP_PX * 0.7 * assist));
    if (onWall && onWall.t > 0.001 && onWall.t < 0.999) {
      let p = onWall.point;
      if (this.state.snapGrid) {        // snap along the wall to grid-sized steps from its start
        const len = wallLength(onWall.wall);
        const along = Math.round((onWall.t * len) / this.state.gridSize) * this.state.gridSize;
        if (along > 0 && along < len) p = openingPosition(onWall.wall, along);
      }
      return { point: p, kind: 'wall', wallId: onWall.wall.id };
    }
    if (anchor && this.state.ortho) {
      return { point: snapAngle(anchor, world, 90, this.state.snapGrid ? this.state.gridSize : 0), kind: 'ortho' };
    }
    if (this.state.snapGrid) return { point: snapToGrid(world, this.state.gridSize), kind: 'grid' };
    return { point: { ...world }, kind: 'free' };
  }

  // ------------------------------------------------------------ hit testing
  hitTest(world) {
    const tol = this.view.pxToMetres(8);
    const sel = this.state.selection;
    if (sel?.kind === 'wall') {
      const w = this.model.getWall(sel.id);
      if (w) {
        for (const which of ['start', 'end']) {
          if (distance(world, w[which]) <= this.view.pxToMetres(10)) return { kind: 'endpoint', id: w.id, which };
        }
      }
    }
    for (const o of this.model.openings.values()) {
      const w = this.model.getWall(o.wallId);
      const c = openingPosition(w, o.offset);
      const pr = projectOnSegment(world, w.start, w.end);
      if (pr.dist <= w.thickness / 2 + tol && distance(pr.point, c) <= o.width / 2) return { kind: 'opening', id: o.id };
    }
    const wall = nearestWall(world, this.model.wallList(), tol);
    if (wall) return { kind: 'wall', id: wall.wall.id };
    for (const f of [...this.model.furniture.values()].reverse()) {
      if (pointInRect(world, f.x, f.y, f.w, f.d, f.rotation)) return { kind: 'furniture', id: f.id };
    }
    const room = this.model.rooms.find((r) => pointInPolygon(world, r.boundary));
    if (room) return { kind: 'room', id: room.id };
    return null;
  }

  // ------------------------------------------------------------ input
  toWorld(sx, sy) {
    return this.view.screenToWorld({ x: sx, y: sy });
  }

  pointerDown(sx, sy, info = {}) {
    this.source = info.source || 'mouse';
    const world = this.toWorld(sx, sy);
    const tool = this.state.tool;
    this.press = { sx, sy, world, moved: false, angle0: info.angle ?? null, hit: null };

    if (tool === 'wall') {
      const s = this.snapPoint(world, { anchor: this.chain?.anchor });
      if (!this.chain) {
        this.chain = { anchor: s.point };
        this.press.startedChain = true;
      } else {
        this._commitWall(s.point);
      }
    } else if (tool === 'room') {
      const s = this.snapPoint(world);
      if (!this.roomStart) {
        this.roomStart = s.point;
        this.press.startedRoom = true;
      } else {
        this._commitRoom(s.point);
      }
    } else if (tool === 'furniture' || tool === 'door' || tool === 'window') {
      // Placed on RELEASE, at the release point: press, look at the ghost, adjust, let go.
      this.press.place = tool;
      this.cursor = this._placePoint(world);
    } else if (tool === 'select' || tool === 'rotate') {
      const hit = this.hitTest(world);
      this.press.hit = hit;
      if (!hit) this.state.select(null);
      else if (hit.kind === 'endpoint') this.state.select({ kind: 'wall', id: hit.id });
      else this.state.select({ kind: hit.kind, id: hit.id });
    }
    this.invalidate();
  }

  pointerMove(sx, sy, info = {}) {
    if (info.source) this.source = info.source;
    this.freeAxis = !!info.shift;
    const world = this.toWorld(sx, sy);
    const p = this.press;
    if (p && !p.moved && Math.hypot(sx - p.sx, sy - p.sy) > DRAG_PX) {
      p.moved = true;
      this._beginDrag();
    }
    if (p?.moved && p.drag) this._updateDrag(world, info);

    if (this.state.tool === 'wall') {
      this.snap = this.snapPoint(world, { anchor: this.chain?.anchor });
      this.cursor = this.snap.point;
    } else if (this.state.tool === 'room') {
      this.snap = this.snapPoint(world);
      this.cursor = this.snap.point;
    } else if (['furniture', 'door', 'window'].includes(this.state.tool)) {
      this.snap = null;
      this.cursor = this._placePoint(world);
    } else {
      this.snap = null;
      this.cursor = world;
      if (!p) this.hover = this.hitTest(world);
    }
    this.state.setCursor(this.cursor, this._liveMeasure());
    this.invalidate();
  }

  pointerUp(sx, sy) {
    const p = this.press;
    this.press = null;
    if (!p) return;
    if (this.state.tool === 'wall' && p.moved && this.chain) {
      // Drag-to-draw (pinch, drag, release): the release point ends the wall.
      const s = this.snapPoint(this.toWorld(sx, sy), { anchor: this.chain.anchor });
      if (distance(s.point, this.chain.anchor) > 0.01) this._commitWall(s.point);
    }
    if (this.state.tool === 'room' && this.roomStart && p.moved) {
      // Drag-to-draw (pinch, drag, release) finishes the room on release.
      this._commitRoom(this.snapPoint(this.toWorld(sx, sy)).point);
    }
    if (p.place && p.place === this.state.tool) {
      const world = this.toWorld(sx, sy);
      if (p.place === 'furniture') this._placeFurniture(world);
      else this._placeOpening(p.place, world);
    }
    if (p.drag) this.manip.end();
    this.invalidate();
  }

  pointerCancel() {
    if (this.press?.drag) this.manip.cancel();
    this.press = null;
    this.chain = null;
    this.roomStart = null;
    this.typed = '';
    this.invalidate();
  }

  wheel(sx, sy, deltaY) {
    this.view.zoomAt({ x: sx, y: sy }, deltaY < 0 ? 1.12 : 1 / 1.12);
    this.invalidate();
  }

  pan(dx, dy) {
    this.view.panX += dx;
    this.view.panY += dy;
    this.invalidate();
  }

  /** Finish the current operation (Enter, double-click, or the fist gesture). */
  confirm() {
    if (this.roomStart) {
      this.roomStart = null;
      this.notify('Room cancelled.');
      this.invalidate();
      return;
    }
    if (this.chain && this.typed) {
      this.applyTypedLength();          // exact length placed; keep drawing from its end
    } else if (this.chain) {
      this.chain = null;
      this.typed = '';
      this.notify('Wall chain finished.');
    } else if (this.state.selection) {
      this.state.select(null);
    }
    this.invalidate();
  }

  escape() {
    if (this.chain || this.typed || this.roomStart) {
      this.chain = null;
      this.roomStart = null;
      this.typed = '';
    } else {
      this.state.select(null);
    }
    this.invalidate();
  }

  /** Keys typed while drawing a wall build an exact length, e.g. "4.25" then Enter. */
  typeKey(key) {
    if (!this.chain) return false;
    if (key === 'Backspace') this.typed = this.typed.slice(0, -1);
    else if (/^[0-9.,]$/.test(key) || (/^[cm]$/.test(key) && this.typed)) this.typed += key;
    else return false;
    this.state.setCursor(this.cursor, this._liveMeasure());
    this.invalidate();
    return true;
  }

  applyTypedLength() {
    if (!this.chain || !this.typed) return false;
    const len = parseLength(this.typed);
    this.typed = '';
    if (!(len > 0)) {
      this.notify('Could not read that length. Type e.g. 4.25 or 425cm.', 'error');
      return false;
    }
    const toward = this.cursor && distance(this.cursor, this.chain.anchor) > 1e-6
      ? this.cursor : { x: this.chain.anchor.x + 1, y: this.chain.anchor.y };
    let dir = toward;
    if (this.state.ortho) dir = snapAngle(this.chain.anchor, toward, 90);
    this._commitWall(pointAtDistance(this.chain.anchor, dir, len));
    return true;
  }

  // ------------------------------------------------------------ operations
  _commitWall(end) {
    const start = this.chain.anchor;
    if (distance(start, end) < 0.01) return;
    const result = this.history.record('Draw wall', () => this.model.addWall({ start, end }));
    if (!result.ok) {
      this.notify(result.error, 'error');
      return;
    }
    this.chain.anchor = { ...end };
    this.state.select({ kind: 'wall', id: result.id });
    this.notify(`Wall ${formatLength(distance(start, end))} added.`);
  }

  _commitRoom(end) {
    const start = this.roomStart;
    this.roomStart = null;
    if (Math.abs(end.x - start.x) < 0.01 && Math.abs(end.y - start.y) < 0.01) return;
    const result = this.history.record('Draw room', () => this.model.addRoom(start, end));
    if (!result.ok) {
      this.notify(result.error, 'error');
      return;
    }
    const room = this.model.roomAt({ x: (start.x + end.x) / 2, y: (start.y + end.y) / 2 });
    if (room) this.state.select({ kind: 'room', id: room.id });
    this.notify(`Room ${formatLength(result.width)} × ${formatLength(result.depth)} added.`, 'ok');
  }

  /** Where a furniture item would go for this pointer position (grid-snapped). */
  _placePoint(world) {
    return this.state.snapGrid ? snapToGrid(world, this.state.gridSize) : world;
  }

  /** The wall and offset a door/window would get at this point, or null. */
  _openingTarget(world) {
    const tol = this.view.pxToMetres(this.source === 'hand' ? 28 : 14);
    const hit = nearestWall(world, this.model.wallList(), tol);
    if (!hit) return null;
    let offset = hit.t * wallLength(hit.wall);
    if (this.state.snapGrid) offset = Math.round(offset / this.state.gridSize) * this.state.gridSize;
    return { wall: hit.wall, offset };
  }

  _placeFurniture(world) {
    const type = this.state.furnitureType;
    const p = this._placePoint(world);
    const result = this.history.record(`Add ${type}`, () => this.model.addFurniture({ type, x: p.x, y: p.y }));
    if (!result.ok) this.notify(result.error, 'error');
    else {
      this.state.select({ kind: 'furniture', id: result.id });
      this.notify(`${FURNITURE[type].label} added (${FURNITURE[type].w.toFixed(2)} × ${FURNITURE[type].d.toFixed(2)} m).`);
    }
  }

  _placeOpening(type, world) {
    const hit = this._openingTarget(world);
    if (!hit) {
      this.notify(`Release on a wall to place a ${type}.`, 'error');
      return;
    }
    const result = this.history.record(`Add ${type}`, () => this.model.addOpening({ type, wallId: hit.wall.id, offset: hit.offset }));
    if (!result.ok) this.notify(result.error, 'error');
    else {
      this.state.select({ kind: 'opening', id: result.id });
      this.notify(`${type === 'door' ? 'Door' : 'Window'} added (${OPENING_DEFAULTS[type].width.toFixed(2)} m wide).`);
    }
  }

  _beginDrag() {
    const p = this.press;
    const hit = p.hit;
    if (!hit || (this.state.tool !== 'select' && this.state.tool !== 'rotate')) return;
    if (this.state.tool === 'rotate') {
      if (hit.kind !== 'wall' && hit.kind !== 'furniture') return;
      p.drag = { kind: 'rotate', id: hit.id, target: hit.kind };
    } else if (hit.kind === 'furniture') {
      p.drag = { kind: 'furniture', id: hit.id };
    } else if (hit.kind === 'endpoint') {
      p.drag = { kind: 'endpoint', id: hit.id, which: hit.which };
    } else if (hit.kind === 'wall' || hit.kind === 'opening') {
      p.drag = { kind: hit.kind, id: hit.id };
    } else {
      return;
    }
    const target = hit.kind === 'endpoint' ? { kind: 'wall', id: hit.id } : { kind: hit.kind, id: hit.id };
    if (this.model.isLocked(target)) {
      p.drag = null;
      this.notify('Locked. Press UNLOCK in the action bar to move it.', 'error');
      return;
    }
    p.axis = null;
    this.manip.begin(this.state.tool === 'rotate' ? 'Rotate wall' : `Move ${hit.kind}`);
  }

  _updateDrag(world, info) {
    const p = this.press, d = p.drag;
    const grid = this.state.snapGrid ? this.state.gridSize : 0;
    if (d.kind === 'rotate') {
      // Hand: wrist roll. Mouse: horizontal movement (0.5° per pixel).
      const deg = info.angle != null && p.angle0 != null
        ? info.angle - p.angle0
        : (this.view.metresToPx(world.x - p.world.x)) * 0.5;
      const snapped = this.state.snapAngles ? Math.round(deg / 15) * 15 : deg;
      if (d.target === 'furniture') this.manip.rotateFurniture(d.id, snapped);
      else this.manip.rotate(d.id, snapped);
    } else if (d.kind === 'furniture') {
      let [dx, dy] = this._axisLock(world.x - p.world.x, world.y - p.world.y);
      if (grid) { dx = Math.round(dx / grid) * grid; dy = Math.round(dy / grid) * grid; }
      this.manip.translate({ kind: 'furniture', id: d.id }, dx, dy);
    } else if (d.kind === 'endpoint') {
      const w = this.model.getWall(d.id);
      const other = d.which === 'start' ? w.end : w.start;
      const s = this.snapPoint(world, { anchor: other, ignoreWallId: d.id });
      this.manip.moveEndpoint(d.id, d.which, s.point);
    } else if (d.kind === 'wall') {
      let [dx, dy] = this._axisLock(world.x - p.world.x, world.y - p.world.y);
      if (grid) { dx = Math.round(dx / grid) * grid; dy = Math.round(dy / grid) * grid; }
      this.manip.translate({ kind: 'wall', id: d.id }, dx, dy);
    } else if (d.kind === 'opening') {
      const o = this.model.getOpening(d.id);
      const w = this.model.getWall(o.wallId);
      let offset = projectOnSegment(world, w.start, w.end).t * wallLength(w);
      if (grid) offset = Math.round(offset / grid) * grid;
      this.manip.slideOpening(d.id, offset);
    }
  }

  /** Axis lock unless it is switched off in SETTINGS or Shift is held (mouse). */
  _axisLock(dx, dy) {
    return this.state.axisLock && !this.freeAxis ? axisLock(this.press, dx, dy) : [dx, dy];
  }

  _liveMeasure() {
    if (this.state.tool === 'room' && this.roomStart && this.cursor) {
      return { room: { w: Math.abs(this.cursor.x - this.roomStart.x), d: Math.abs(this.cursor.y - this.roomStart.y) } };
    }
    if (this.chain && this.cursor) {
      const len = distance(this.chain.anchor, this.cursor);
      const ang = (Math.atan2(this.cursor.y - this.chain.anchor.y, this.cursor.x - this.chain.anchor.x) * 180) / Math.PI;
      return { length: len, angle: ang, typed: this.typed };
    }
    return null;
  }

  // ------------------------------------------------------------ drawing
  render() {
    this._dirty = false;
    const ctx = this.ctx, v = this.view;
    ctx.fillStyle = PAPER;
    ctx.fillRect(0, 0, this.width, this.height);
    this._drawGrid();
    for (const r of this.model.rooms) this._drawRoom(r);
    for (const w of this.model.walls.values()) this._drawWall(w);
    for (const o of this.model.openings.values()) this._drawOpening(o);
    for (const f of this.model.furniture.values()) this._drawFurniture(f);
    this._drawRoomPreview();
    this._drawFurnitureGhost();
    this._drawOpeningGhost();
    this._drawLocks();
    if (this.state.showDimensions) for (const w of this.model.walls.values()) this._drawDimension(w);
    this._drawPreview();
    this._drawSelectionHandles();
    this._drawChain();
    this._drawSnap();
    this._drawScaleBar();
    void v;
  }

  _drawGrid() {
    const ctx = this.ctx, v = this.view;
    const tl = v.screenToWorld({ x: 0, y: 0 }), br = v.screenToWorld({ x: this.width, y: this.height });
    const lines = (step, color, width) => {
      if (v.metresToPx(step) < 6) return;
      ctx.strokeStyle = color;
      ctx.lineWidth = width;
      ctx.beginPath();
      for (let x = Math.floor(tl.x / step) * step; x <= br.x; x += step) {
        const sx = Math.round(v.worldToScreen({ x, y: 0 }).x) + 0.5;
        ctx.moveTo(sx, 0); ctx.lineTo(sx, this.height);
      }
      for (let y = Math.floor(tl.y / step) * step; y <= br.y; y += step) {
        const sy = Math.round(v.worldToScreen({ x: 0, y }).y) + 0.5;
        ctx.moveTo(0, sy); ctx.lineTo(this.width, sy);
      }
      ctx.stroke();
    };
    lines(this.state.gridSize, 'rgba(17,17,17,0.07)', 1);
    lines(1, 'rgba(17,17,17,0.18)', 1);
    // origin cross
    const o = v.worldToScreen({ x: 0, y: 0 });
    ctx.strokeStyle = INK; ctx.lineWidth = 2;
    ctx.beginPath(); ctx.moveTo(o.x - 10, o.y); ctx.lineTo(o.x + 10, o.y); ctx.moveTo(o.x, o.y - 10); ctx.lineTo(o.x, o.y + 10); ctx.stroke();
  }

  _drawRoom(room) {
    const ctx = this.ctx, v = this.view;
    const sel = this.state.selection?.kind === 'room' && this.state.selection.id === room.id;
    ctx.beginPath();
    room.boundary.forEach((p, i) => {
      const s = v.worldToScreen(p);
      if (i) ctx.lineTo(s.x, s.y); else ctx.moveTo(s.x, s.y);
    });
    ctx.closePath();
    ctx.fillStyle = sel ? 'rgba(0,71,255,0.16)' : 'rgba(255,212,0,0.28)';
    ctx.fill();
    const c = v.worldToScreen(polygonCentroid(room.boundary));
    ctx.textAlign = 'center';
    ctx.fillStyle = INK;
    ctx.font = '900 13px "Arial Black", Arial, sans-serif';
    ctx.fillText(room.name.toUpperCase(), c.x, c.y - 4);
    ctx.font = '600 12px ui-monospace, Consolas, monospace';
    ctx.fillText(formatArea(room.area), c.x, c.y + 12);
  }

  _wallPolygon(w) {
    const ext = this.model.wallEndExtensions(w.id);
    const d = wallDirection(w), n = { x: -d.y, y: d.x }, h = w.thickness / 2;
    const s = { x: w.start.x - d.x * ext.start, y: w.start.y - d.y * ext.start };
    const e = { x: w.end.x + d.x * ext.end, y: w.end.y + d.y * ext.end };
    return [
      { x: s.x + n.x * h, y: s.y + n.y * h }, { x: e.x + n.x * h, y: e.y + n.y * h },
      { x: e.x - n.x * h, y: e.y - n.y * h }, { x: s.x - n.x * h, y: s.y - n.y * h },
    ];
  }

  _drawWall(w) {
    const ctx = this.ctx, v = this.view;
    const sel = this.state.selection?.kind === 'wall' && this.state.selection.id === w.id;
    const hov = this.hover?.kind === 'wall' && this.hover.id === w.id;
    ctx.beginPath();
    this._wallPolygon(w).forEach((p, i) => {
      const s = v.worldToScreen(p);
      if (i) ctx.lineTo(s.x, s.y); else ctx.moveTo(s.x, s.y);
    });
    ctx.closePath();
    ctx.fillStyle = sel ? SELECT : MATERIALS[w.material]?.color ? shade(MATERIALS[w.material].color) : INK;
    ctx.fill();
    ctx.lineWidth = hov && !sel ? 3 : 1.5;
    ctx.strokeStyle = hov && !sel ? ERROR : INK;
    ctx.stroke();
  }

  _drawOpening(o) {
    const ctx = this.ctx, v = this.view;
    const w = this.model.getWall(o.wallId);
    const d = wallDirection(w), n = { x: -d.y, y: d.x };
    const c = openingPosition(w, o.offset);
    const a = { x: c.x - d.x * o.width / 2, y: c.y - d.y * o.width / 2 };
    const b = { x: c.x + d.x * o.width / 2, y: c.y + d.y * o.width / 2 };
    const h = w.thickness / 2 + 0.01;
    const corners = [
      { x: a.x + n.x * h, y: a.y + n.y * h }, { x: b.x + n.x * h, y: b.y + n.y * h },
      { x: b.x - n.x * h, y: b.y - n.y * h }, { x: a.x - n.x * h, y: a.y - n.y * h },
    ].map((p) => v.worldToScreen(p));
    const sel = this.state.selection?.kind === 'opening' && this.state.selection.id === o.id;
    ctx.beginPath();
    corners.forEach((p, i) => (i ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y)));
    ctx.closePath();
    ctx.fillStyle = sel ? '#cfe0ff' : PAPER;
    ctx.fill();
    ctx.strokeStyle = sel ? SELECT : INK;
    ctx.lineWidth = sel ? 2.5 : 1.5;
    ctx.stroke();
    const sa = v.worldToScreen(a), sb = v.worldToScreen(b);
    if (o.type === 'window') {
      ctx.beginPath();
      for (const k of [-0.33, 0, 0.33]) {
        const p1 = v.worldToScreen({ x: a.x + n.x * h * k, y: a.y + n.y * h * k });
        const p2 = v.worldToScreen({ x: b.x + n.x * h * k, y: b.y + n.y * h * k });
        ctx.moveTo(p1.x, p1.y); ctx.lineTo(p2.x, p2.y);
      }
      ctx.stroke();
    } else {
      // Door leaf and swing arc. Hinge at the left or right jamb, swinging to one side.
      const hingeAtA = o.hinge === 'left';
      const hinge = hingeAtA ? a : b;
      const side = o.swing === 'in' ? 1 : -1;
      const leafEnd = { x: hinge.x + n.x * o.width * side, y: hinge.y + n.y * o.width * side };
      const sh = v.worldToScreen(hinge), sl = v.worldToScreen(leafEnd);
      ctx.beginPath(); ctx.moveTo(sh.x, sh.y); ctx.lineTo(sl.x, sl.y); ctx.lineWidth = 2.5; ctx.stroke();
      const closed = hingeAtA ? sb : sa;
      const r = v.metresToPx(o.width);
      const a0 = Math.atan2(sl.y - sh.y, sl.x - sh.x), a1 = Math.atan2(closed.y - sh.y, closed.x - sh.x);
      let delta = a1 - a0;
      while (delta > Math.PI) delta -= 2 * Math.PI;
      while (delta < -Math.PI) delta += 2 * Math.PI;
      ctx.beginPath(); ctx.setLineDash([4, 4]); ctx.lineWidth = 1;
      ctx.arc(sh.x, sh.y, r, a0, a0 + delta, delta < 0);
      ctx.stroke(); ctx.setLineDash([]);
    }
  }

  _drawFurniture(f) {
    const ctx = this.ctx, v = this.view;
    const sel = this.state.selection?.kind === 'furniture' && this.state.selection.id === f.id;
    const pts = rectCorners(f.x, f.y, f.w, f.d, f.rotation).map((p) => v.worldToScreen(p));
    ctx.beginPath();
    pts.forEach((p, i) => (i ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y)));
    ctx.closePath();
    ctx.fillStyle = sel ? 'rgba(0,71,255,0.25)' : 'rgba(255,255,255,0.85)';
    ctx.fill();
    ctx.lineWidth = sel ? 2.5 : 1.5;
    ctx.strokeStyle = sel ? SELECT : INK;
    ctx.stroke();
    if (f.type === 'stairs') {          // tread lines
      ctx.beginPath();
      for (let i = 1; i < 12; i++) {
        const t = i / 12;
        const a = { x: pts[0].x + (pts[3].x - pts[0].x) * t, y: pts[0].y + (pts[3].y - pts[0].y) * t };
        const b = { x: pts[1].x + (pts[2].x - pts[1].x) * t, y: pts[1].y + (pts[2].y - pts[1].y) * t };
        ctx.moveTo(a.x, a.y); ctx.lineTo(b.x, b.y);
      }
      ctx.lineWidth = 1; ctx.stroke();
    }
    if (v.metresToPx(Math.min(f.w, f.d)) > 26) {
      const c = v.worldToScreen(f);
      ctx.fillStyle = INK;
      ctx.font = '700 10px ui-monospace, Consolas, monospace';
      ctx.textAlign = 'center';
      ctx.fillText(FURNITURE[f.type].label.toUpperCase(), c.x, c.y + 3);
    }
  }

  _drawRoomPreview() {
    if (this.state.tool !== 'room' || !this.roomStart || !this.cursor) return;
    const ctx = this.ctx, v = this.view;
    const a = v.worldToScreen(this.roomStart), b = v.worldToScreen(this.cursor);
    ctx.save();
    ctx.setLineDash([8, 5]);
    ctx.lineWidth = Math.max(3, v.metresToPx(this.model.settings.wallThickness));
    ctx.strokeStyle = ERROR;
    ctx.globalAlpha = 0.7;
    ctx.strokeRect(Math.min(a.x, b.x), Math.min(a.y, b.y), Math.abs(b.x - a.x), Math.abs(b.y - a.y));
    ctx.restore();
    const w = Math.abs(this.cursor.x - this.roomStart.x), d = Math.abs(this.cursor.y - this.roomStart.y);
    const label = `${w.toFixed(2)} × ${d.toFixed(2)} m · ${(w * d).toFixed(2)} m²`;
    ctx.font = '900 14px ui-monospace, Consolas, monospace';
    const tw = ctx.measureText(label).width + 14;
    const lx = (a.x + b.x) / 2 - tw / 2, ly = (a.y + b.y) / 2 - 11;
    ctx.fillStyle = INK; ctx.fillRect(lx, ly, tw, 22);
    ctx.fillStyle = ACCENT; ctx.textAlign = 'left'; ctx.fillText(label, lx + 7, ly + 16);
  }

  _drawFurnitureGhost() {
    if (this.state.tool !== 'furniture' || !this.cursor) return;
    const spec = FURNITURE[this.state.furnitureType];
    const p = this._placePoint(this.cursor);
    const pts = rectCorners(p.x, p.y, spec.w, spec.d, 0).map((q) => this.view.worldToScreen(q));
    const ctx = this.ctx;
    ctx.save();
    ctx.setLineDash([5, 4]);
    ctx.strokeStyle = SELECT;
    ctx.lineWidth = 2;
    ctx.beginPath();
    pts.forEach((q, i) => (i ? ctx.lineTo(q.x, q.y) : ctx.moveTo(q.x, q.y)));
    ctx.closePath();
    if (this.press?.place) { ctx.fillStyle = 'rgba(0,71,255,0.18)'; ctx.fill(); }
    ctx.stroke();
    ctx.restore();
    this._tag(this.view.worldToScreen(p), this.press?.place ? 'RELEASE TO PLACE' : `${p.x.toFixed(2)}, ${p.y.toFixed(2)}`);
  }

  /** DOOR / WINDOW tools: show exactly where the opening will land before releasing. */
  _drawOpeningGhost() {
    const type = this.state.tool;
    if ((type !== 'door' && type !== 'window') || !this.cursor) return;
    const ctx = this.ctx, v = this.view;
    const hit = this._openingTarget(this.cursor);
    const at = v.worldToScreen(this.cursor);
    if (!hit) {
      this._tag(at, `MOVE ONTO A WALL`, ERROR);
      return;
    }
    const w = hit.wall, d = wallDirection(w);
    const c = openingPosition(w, hit.offset);
    const half = OPENING_DEFAULTS[type].width / 2;
    const a = v.worldToScreen({ x: c.x - d.x * half, y: c.y - d.y * half });
    const b = v.worldToScreen({ x: c.x + d.x * half, y: c.y + d.y * half });
    ctx.save();
    ctx.lineCap = 'butt';
    ctx.strokeStyle = SELECT;
    ctx.globalAlpha = this.press?.place ? 0.9 : 0.6;
    ctx.lineWidth = Math.max(6, v.metresToPx(w.thickness) + 4);
    ctx.beginPath(); ctx.moveTo(a.x, a.y); ctx.lineTo(b.x, b.y); ctx.stroke();
    ctx.restore();
    const left = hit.offset - half, right = wallLength(w) - hit.offset - half;
    this._tag(v.worldToScreen(c), this.press?.place ? 'RELEASE TO PLACE' : `${left.toFixed(2)} | ${right.toFixed(2)} m`);
  }

  /**
   * The change waiting for ACCEPT / REJECT: new or changed elements in green,
   * their previous position dashed grey, removed elements as red ghosts.
   */
  _drawPreview() {
    const pending = this.approval?.pending;
    if (!pending) return;
    const ctx = this.ctx, v = this.view, d = pending.diff;
    const GREEN = '#19c25a';
    const poly = (pts, stroke, dash, width, fill) => {
      ctx.save();
      ctx.beginPath();
      pts.map((q) => v.worldToScreen(q)).forEach((q, i) => (i ? ctx.lineTo(q.x, q.y) : ctx.moveTo(q.x, q.y)));
      ctx.closePath();
      if (fill) { ctx.fillStyle = fill; ctx.fill(); }
      ctx.setLineDash(dash); ctx.lineWidth = width; ctx.strokeStyle = stroke; ctx.stroke();
      ctx.restore();
    };
    const wallRect = (w) => {
      const dir = wallDirection(w), n = { x: -dir.y, y: dir.x }, h = w.thickness / 2 + 0.03;
      return [
        { x: w.start.x + n.x * h, y: w.start.y + n.y * h }, { x: w.end.x + n.x * h, y: w.end.y + n.y * h },
        { x: w.end.x - n.x * h, y: w.end.y - n.y * h }, { x: w.start.x - n.x * h, y: w.start.y - n.y * h },
      ];
    };
    const openingRect = (o, w) => {
      const dir = wallDirection(w), c = openingPosition(w, o.offset);
      const s0 = { ...w, start: { x: c.x - dir.x * o.width / 2, y: c.y - dir.y * o.width / 2 }, end: { x: c.x + dir.x * o.width / 2, y: c.y + dir.y * o.width / 2 } };
      return wallRect({ ...s0, thickness: w.thickness + 0.08 });
    };
    // previous positions
    for (const w of d.old.walls) poly(wallRect(w), '#777', [4, 4], 1.5);
    for (const f of d.old.furniture) poly(rectCorners(f.x, f.y, f.w, f.d, f.rotation || 0), '#777', [4, 4], 1.5);
    // removed
    for (const w of d.removed.walls) poly(wallRect(w), ERROR, [7, 4], 2.5, 'rgba(255,60,0,0.25)');
    for (const f of d.removed.furniture) poly(rectCorners(f.x, f.y, f.w, f.d, f.rotation || 0), ERROR, [7, 4], 2.5, 'rgba(255,60,0,0.25)');
    for (const o of d.removed.openings) {
      const w = this.model.getWall(o.wallId) || d.removed.openingWalls.get(o.wallId);
      if (w) poly(openingRect(o, w), ERROR, [7, 4], 2.5, 'rgba(255,60,0,0.25)');
    }
    // new / changed
    for (const id of d.touched) {
      const w = this.model.getWall(id), o = this.model.getOpening(id), f = this.model.getFurniture(id);
      if (w) poly(wallRect(w), GREEN, [8, 4], 3);
      else if (o) poly(openingRect(o, this.model.getWall(o.wallId)), GREEN, [8, 4], 3, 'rgba(25,194,90,0.25)');
      else if (f) poly(rectCorners(f.x, f.y, f.w, f.d, f.rotation), GREEN, [8, 4], 3, 'rgba(25,194,90,0.2)');
    }
  }

  /** Small black label with yellow text next to a screen point. */
  _tag(s, text, color = ACCENT) {
    const ctx = this.ctx;
    ctx.font = '900 12px ui-monospace, Consolas, monospace';
    const tw = ctx.measureText(text).width + 12;
    ctx.fillStyle = INK; ctx.fillRect(s.x + 14, s.y - 30, tw, 20);
    ctx.fillStyle = color; ctx.textAlign = 'left'; ctx.fillText(text, s.x + 20, s.y - 16);
  }

  /** Padlock icons on locked walls, openings and furniture. */
  _drawLocks() {
    const v = this.view;
    for (const w of this.model.walls.values()) {
      if (w.locked) this._padlock(v.worldToScreen({ x: (w.start.x + w.end.x) / 2, y: (w.start.y + w.end.y) / 2 }));
    }
    for (const o of this.model.openings.values()) {
      if (o.locked) this._padlock(v.worldToScreen(openingPosition(this.model.getWall(o.wallId), o.offset)));
    }
    for (const f of this.model.furniture.values()) if (f.locked) this._padlock(v.worldToScreen(f));
  }

  _padlock(s) {
    const ctx = this.ctx;
    ctx.save();
    ctx.lineWidth = 2.5; ctx.strokeStyle = INK;
    ctx.beginPath(); ctx.arc(s.x, s.y - 4, 4.5, Math.PI, 0); ctx.stroke();
    ctx.fillStyle = INK; ctx.fillRect(s.x - 7, s.y - 4, 14, 10);
    ctx.fillStyle = ACCENT; ctx.fillRect(s.x - 1.5, s.y - 1, 3, 4);
    ctx.restore();
  }

  _drawDimension(w) {
    const ctx = this.ctx, v = this.view;
    const d = wallDirection(w);
    let n = { x: -d.y, y: d.x };
    // Draughting convention: dimension on the outside. Flip if the +n side is inside a room.
    const probe = { x: (w.start.x + w.end.x) / 2 + n.x * (w.thickness / 2 + 0.05), y: (w.start.y + w.end.y) / 2 + n.y * (w.thickness / 2 + 0.05) };
    if (this.model.rooms.some((r) => pointInPolygon(probe, r.boundary))) n = { x: -n.x, y: -n.y };
    const off = w.thickness / 2 + v.pxToMetres(18);
    const a = v.worldToScreen({ x: w.start.x + n.x * off, y: w.start.y + n.y * off });
    const b = v.worldToScreen({ x: w.end.x + n.x * off, y: w.end.y + n.y * off });
    if (Math.hypot(b.x - a.x, b.y - a.y) < 30) return;
    ctx.strokeStyle = INK; ctx.lineWidth = 1;
    ctx.beginPath(); ctx.moveTo(a.x, a.y); ctx.lineTo(b.x, b.y);
    const tick = (p) => {
      const t = 5;
      ctx.moveTo(p.x - (d.x + n.x) * t, p.y - (d.y + n.y) * t);
      ctx.lineTo(p.x + (d.x + n.x) * t, p.y + (d.y + n.y) * t);
    };
    tick(a); tick(b); ctx.stroke();
    const mid = { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 };
    let ang = Math.atan2(b.y - a.y, b.x - a.x);
    if (ang > Math.PI / 2 || ang < -Math.PI / 2) ang += Math.PI;
    ctx.save();
    ctx.translate(mid.x, mid.y);
    ctx.rotate(ang);
    const text = wallLength(w).toFixed(2);
    ctx.font = '700 11px ui-monospace, Consolas, monospace';
    const tw = ctx.measureText(text).width + 8;
    ctx.fillStyle = PAPER; ctx.fillRect(-tw / 2, -8, tw, 15);
    ctx.fillStyle = INK; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.fillText(text, 0, 0);
    ctx.restore();
    ctx.textBaseline = 'alphabetic';
  }

  _drawSelectionHandles() {
    const sel = this.state.selection;
    if (sel?.kind !== 'wall') return;
    const w = this.model.getWall(sel.id);
    if (!w) return;
    const ctx = this.ctx;
    for (const p of [w.start, w.end]) {
      const s = this.view.worldToScreen(p);
      ctx.fillStyle = ACCENT; ctx.strokeStyle = INK; ctx.lineWidth = 2;
      ctx.fillRect(s.x - 6, s.y - 6, 12, 12); ctx.strokeRect(s.x - 6, s.y - 6, 12, 12);
    }
  }

  _drawChain() {
    if (!this.chain) return;
    const ctx = this.ctx, v = this.view;
    const a = v.worldToScreen(this.chain.anchor);
    ctx.fillStyle = ERROR; ctx.fillRect(a.x - 5, a.y - 5, 10, 10);
    if (!this.cursor) return;
    let end = this.cursor;
    const typedLen = parseLength(this.typed);
    if (this.typed && typedLen > 0) end = pointAtDistance(this.chain.anchor, this.state.ortho ? snapAngle(this.chain.anchor, this.cursor, 90) : this.cursor, typedLen);
    const b = v.worldToScreen(end);
    ctx.strokeStyle = ERROR; ctx.lineWidth = Math.max(3, v.metresToPx(this.model.settings.wallThickness));
    ctx.globalAlpha = 0.55;
    ctx.beginPath(); ctx.moveTo(a.x, a.y); ctx.lineTo(b.x, b.y); ctx.stroke();
    ctx.globalAlpha = 1;
    const len = distance(this.chain.anchor, end);
    const label = this.typed ? `${this.typed}_` : formatLength(len);
    ctx.font = '900 14px ui-monospace, Consolas, monospace';
    const tw = ctx.measureText(label).width + 14;
    const lx = (a.x + b.x) / 2 + 12, ly = (a.y + b.y) / 2 - 26;
    ctx.fillStyle = INK; ctx.fillRect(lx, ly, tw, 22);
    ctx.fillStyle = ACCENT; ctx.textAlign = 'left'; ctx.fillText(label, lx + 7, ly + 16);
  }

  _drawSnap() {
    if (!this.snap || this.state.tool !== 'wall') return;
    const ctx = this.ctx, s = this.view.worldToScreen(this.snap.point);
    ctx.strokeStyle = this.snap.kind === 'endpoint' ? ERROR : this.snap.kind === 'wall' ? SELECT : INK;
    ctx.lineWidth = 2;
    ctx.beginPath();
    if (this.snap.kind === 'endpoint') ctx.rect(s.x - 7, s.y - 7, 14, 14);
    else if (this.snap.kind === 'wall') { ctx.moveTo(s.x, s.y - 8); ctx.lineTo(s.x + 8, s.y + 6); ctx.lineTo(s.x - 8, s.y + 6); ctx.closePath(); }
    else { ctx.moveTo(s.x - 9, s.y); ctx.lineTo(s.x + 9, s.y); ctx.moveTo(s.x, s.y - 9); ctx.lineTo(s.x, s.y + 9); }
    ctx.stroke();
  }

  _drawScaleBar() {
    const ctx = this.ctx;
    const bar = niceScaleBar(this.view.scale);
    const x = 18, y = this.height - 22;
    ctx.fillStyle = INK;
    ctx.fillRect(x, y, bar.px, 6);
    ctx.fillStyle = PAPER;
    ctx.fillRect(x + bar.px / 2, y + 1, bar.px / 2 - 1, 4);
    ctx.fillStyle = INK;
    ctx.font = '700 11px ui-monospace, Consolas, monospace';
    ctx.textAlign = 'left';
    ctx.fillText(`${bar.metres >= 1 ? bar.metres : bar.metres.toFixed(2)} m`, x + bar.px + 8, y + 7);
  }
}

/** Darken a material colour slightly so walls read as solid on paper. */
function shade(hex) {
  const n = parseInt(hex.slice(1), 16);
  const f = 0.55;
  const r = Math.round(((n >> 16) & 255) * f), g = Math.round(((n >> 8) & 255) * f), b = Math.round((n & 255) * f);
  return `rgb(${r},${g},${b})`;
}
