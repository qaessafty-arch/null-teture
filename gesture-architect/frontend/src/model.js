// The architectural model: walls, openings (doors/windows) and derived rooms.
// Single source of truth for both the 2D plan and the 3D view. All units are metres.
//
// Every mutating method runs inside a transaction: the change is applied, the whole
// model is validated, and if anything is invalid the model is restored and
// { ok: false, error } is returned. Listeners are notified only after success.

import {
  EPS, JOIN_TOL, MIN_WALL_LENGTH, detectRooms, uncoveredParts, distance, openingPosition, pointInPolygon,
  projectOnSegment, roundTo, samePoint, segmentRelation, validateOpening, wallAngle,
  wallDirection, wallLength,
} from './geometry.js';

export const FORMAT = 'gesture-architect';
export const FORMAT_VERSION = 1;

export const MATERIALS = {
  concrete: { label: 'Concrete', color: '#b9b6ae' },
  brick: { label: 'Brick', color: '#b5562f' },
  plaster: { label: 'Plaster', color: '#efece4' },
  timber: { label: 'Timber', color: '#c49a5a' },
  stone: { label: 'Stone', color: '#8f8b82' },
};

/** Furniture and fixtures at typical real sizes (metres): width × depth × height. */
export const FURNITURE = {
  bed: { label: 'Double bed', w: 1.6, d: 2.0, h: 0.5, color: '#d8c3a0' },
  single: { label: 'Single bed', w: 0.9, d: 2.0, h: 0.5, color: '#d8c3a0' },
  sofa: { label: 'Sofa', w: 2.0, d: 0.9, h: 0.8, color: '#7d8fa6' },
  table: { label: 'Dining table', w: 1.6, d: 0.9, h: 0.75, color: '#a8794a' },
  chair: { label: 'Chair', w: 0.45, d: 0.5, h: 0.9, color: '#a8794a' },
  desk: { label: 'Desk', w: 1.4, d: 0.7, h: 0.75, color: '#a8794a' },
  wardrobe: { label: 'Wardrobe', w: 1.2, d: 0.6, h: 2.1, color: '#c9b89a' },
  kitchen: { label: 'Kitchen counter', w: 2.4, d: 0.6, h: 0.9, color: '#e8e5dd' },
  toilet: { label: 'WC', w: 0.4, d: 0.7, h: 0.8, color: '#ffffff' },
  basin: { label: 'Basin', w: 0.6, d: 0.45, h: 0.85, color: '#ffffff' },
  shower: { label: 'Shower tray', w: 0.9, d: 0.9, h: 0.05, color: '#dfe8ef' },
  stairs: { label: 'Stairs', w: 1.0, d: 3.0, h: 3.0, color: '#b9b6ae' },
};

export const OPENING_DEFAULTS = {
  door: { width: 0.9, height: 2.1, sill: 0 },
  window: { width: 1.2, height: 1.2, sill: 0.9 },
};

const r6 = (v) => roundTo(v, 1e-6);
const pt = (p) => ({ x: r6(p.x), y: r6(p.y) });
const finite = (v) => typeof v === 'number' && Number.isFinite(v);

export class ArchitecturalModel {
  constructor() {
    this.walls = new Map();
    this.openings = new Map();
    this.furniture = new Map();
    this.rooms = [];
    this.roomNames = {};
    this.settings = { wallHeight: 3.0, wallThickness: 0.2, material: 'concrete', floorThickness: 0.15 };
    this._nextId = 1;
    this._listeners = new Set();
  }

  // ------------------------------------------------------------ events
  onChange(fn) {
    this._listeners.add(fn);
    return () => this._listeners.delete(fn);
  }

  _changed(reason) {
    this._derive();
    for (const fn of this._listeners) fn(reason);
  }

  _newId(prefix) {
    return `${prefix}-${this._nextId++}`;
  }

  // ------------------------------------------------------------ queries
  getWall(id) { return this.walls.get(id) || null; }
  getOpening(id) { return this.openings.get(id) || null; }
  getRoom(id) { return this.rooms.find((r) => r.id === id) || null; }
  wallList() { return [...this.walls.values()]; }
  openingsOf(wallId) { return [...this.openings.values()].filter((o) => o.wallId === wallId); }

  /** Walls sharing an endpoint with this wall. */
  connectedWallIds(wallId) {
    const w = this.walls.get(wallId);
    if (!w) return [];
    return this.wallList()
      .filter((o) => o.id !== wallId && ['start', 'end'].some((e) => samePoint(o[e], w.start) || samePoint(o[e], w.end)))
      .map((o) => o.id);
  }

  /** Walls meeting this wall's start or end (not counting the wall itself). */
  wallsAt(point, exceptId) {
    return this.wallList().filter((w) => w.id !== exceptId && (samePoint(w.start, point) || samePoint(w.end, point)));
  }

  /** How far each wall end must extend (half the thickness of the walls meeting it) to close corners. */
  wallEndExtensions(id) {
    const w = this.walls.get(id);
    const ext = (point) => Math.max(0, ...this.wallsAt(point, id).map((o) => o.thickness / 2));
    return w ? { start: ext(w.start), end: ext(w.end) } : { start: 0, end: 0 };
  }

  totalFloorArea() {
    return this.rooms.reduce((s, r) => s + r.area, 0);
  }

  // ------------------------------------------------------------ transactions
  _transaction(reason, fn) {
    const before = this.snapshot();
    const guardLocks = reason !== 'lock' && this.hasLocks();
    let result;
    try {
      result = fn() || {};
      if (result.ok === false) throw new ModelError(result.error);
      const problem = this._validateGeometry() || (guardLocks ? this._lockViolation(JSON.parse(before)) : null);
      if (problem) throw new ModelError(problem);
    } catch (err) {
      this._load(JSON.parse(before), { silent: true });
      if (err instanceof ModelError) return { ok: false, error: err.message };
      throw err;
    }
    this._changed(reason);
    return { ok: true, ...result };
  }

  // ------------------------------------------------------------ locking
  hasLocks() {
    for (const map of [this.walls, this.openings, this.furniture]) for (const e of map.values()) if (e.locked) return true;
    return false;
  }

  isLocked(selection) {
    if (!selection) return false;
    if (selection.kind === 'room') {
      const room = this.getRoom(selection.id);
      return !!room && room.wallIds.length > 0 && room.wallIds.every((id) => this.walls.get(id)?.locked);
    }
    const map = { wall: this.walls, opening: this.openings, furniture: this.furniture }[selection.kind];
    return !!map?.get(selection.id)?.locked;
  }

  /** Lock or unlock a wall, opening, furniture item or room (a room locks its walls and their openings). */
  setLocked(selection, locked = true) {
    return this._transaction('lock', () => {
      const targets = [];
      if (selection?.kind === 'room') {
        const room = this.getRoom(selection.id);
        if (!room) return { ok: false, error: 'Room not found.' };
        for (const id of room.wallIds) {
          targets.push(this.walls.get(id));
          targets.push(...this.openingsOf(id));
        }
      } else {
        const map = { wall: this.walls, opening: this.openings, furniture: this.furniture }[selection?.kind];
        const e = map?.get(selection.id);
        if (!e) return { ok: false, error: 'Select something to lock first.' };
        targets.push(e);
      }
      for (const e of targets) if (e) e.locked = !!locked || undefined;
      return { count: targets.length };
    });
  }

  /** LOCK ALL WALLS (walls + doors/windows) or, with locked = false, unlock everything. */
  setAllLocked(locked) {
    return this._transaction('lock', () => {
      const maps = locked ? [this.walls, this.openings] : [this.walls, this.openings, this.furniture];
      let count = 0;
      for (const map of maps) for (const e of map.values()) { e.locked = locked || undefined; count++; }
      return { count };
    });
  }

  /** Compare locked elements of the state before an operation with the current state. */
  _lockViolation(before) {
    const same = (a, b) => Math.abs(a - b) < 1e-6;
    const samePt = (a, b) => same(a.x, b.x) && same(a.y, b.y);
    const after = this.wallList();
    for (const w of before.walls) {
      if (!w.locked) continue;
      // A locked wall may be split by a new junction, as long as its pieces still cover it exactly.
      const pieces = after.filter((a) => a.locked && a.height === w.height && a.thickness === w.thickness && a.material === w.material &&
        projectOnSegment(a.start, w.start, w.end).dist < 1e-6 && projectOnSegment(a.end, w.start, w.end).dist < 1e-6);
      const total = pieces.reduce((s, a) => s + wallLength(a), 0);
      const ends = pieces.flatMap((a) => [a.start, a.end]);
      if (!(same(total, wallLength(w)) && ends.some((p) => samePt(p, w.start)) && ends.some((p) => samePt(p, w.end)))) {
        return 'That wall is locked. Select it and press UNLOCK first (or move a wall that is not connected to it).';
      }
    }
    const walls = new Map(before.walls.map((w) => [w.id, w]));
    for (const o of before.openings) {
      if (!o.locked) continue;
      const now = this.openings.get(o.id);
      const wNow = now && this.walls.get(now.wallId);
      const ok = wNow && samePt(openingPosition(wNow, now.offset), openingPosition(walls.get(o.wallId), o.offset)) &&
        ['width', 'height', 'sill', 'hinge', 'swing'].every((k) => now[k] === o[k]);
      if (!ok) return `That ${o.type} is locked. Select it and press UNLOCK first.`;
    }
    for (const f of before.furniture) {
      if (!f.locked) continue;
      const now = this.furniture.get(f.id);
      if (!now || !['x', 'y', 'rotation', 'w', 'd', 'h'].every((k) => same(now[k], f[k]))) {
        return `That ${FURNITURE[f.type]?.label?.toLowerCase() || 'item'} is locked. Select it and press UNLOCK first.`;
      }
    }
    return null;
  }

  _validateGeometry() {
    const walls = this.wallList();
    for (const w of walls) {
      if (wallLength(w) < MIN_WALL_LENGTH - EPS) return `Wall is too short (minimum ${MIN_WALL_LENGTH.toFixed(2)} m).`;
      if (!(w.height > 0) || !(w.thickness > 0)) return 'Wall height and thickness must be positive.';
    }
    for (let i = 0; i < walls.length; i++) {
      for (let j = i + 1; j < walls.length; j++) {
        const rel = segmentRelation(walls[i].start, walls[i].end, walls[j].start, walls[j].end);
        if (rel.type === 'overlap') return 'Walls cannot overlap each other.';
        if (rel.type === 'cross') return 'Walls cannot cross. End a wall on another wall to make a junction.';
      }
    }
    for (const o of this.openings.values()) {
      const w = this.walls.get(o.wallId);
      if (!w) return 'An opening lost its wall.';
      const err = validateOpening(w, o, this.openingsOf(w.id));
      if (err) return err;
    }
    for (const f of this.furniture.values()) {
      const err = validateFurniture(f);
      if (err) return err;
    }
    return null;
  }

  // ------------------------------------------------------------ walls
  addWall(spec = {}) {
    return this._transaction('add-wall', () => this._addWallRaw(spec));
  }

  /** Add a wall inside an open transaction (splits walls at T-junctions). */
  _addWallRaw({ start, end, height, thickness, material } = {}) {
    {
      const wall = {
        id: this._newId('wall'),
        start: pt(start),
        end: pt(end),
        height: height ?? this.settings.wallHeight,
        thickness: thickness ?? this.settings.wallThickness,
        material: material ?? this.settings.material,
      };
      if (wallLength(wall) < MIN_WALL_LENGTH) return { ok: false, error: `Wall is too short (minimum ${MIN_WALL_LENGTH.toFixed(2)} m).` };
      // T-junctions: an endpoint on another wall's middle splits that wall.
      for (const p of [wall.start, wall.end]) {
        for (const other of this.wallList()) {
          if (samePoint(p, other.start) || samePoint(p, other.end)) continue;
          const pr = projectOnSegment(p, other.start, other.end);
          if (pr.dist <= JOIN_TOL && pr.t > 0 && pr.t < 1) {
            const split = this._splitWall(other.id, p);
            if (!split.ok) return split;
          }
        }
      }
      this.walls.set(wall.id, wall);
      // Existing corners lying on the new wall split the new wall.
      const ids = this._splitByExistingCorners(wall.id);
      return { id: ids[ids.length - 1], ids };
    }
  }

  _splitWall(id, p) {
    const w = this.walls.get(id);
    const len = wallLength(w);
    const at = projectOnSegment(p, w.start, w.end).t * len;
    const openings = this.openingsOf(id);
    if (openings.some((o) => Math.abs(o.offset - at) < o.width / 2 + 0.05)) {
      return { ok: false, error: 'Cannot join here: a door or window is in the way.' };
    }
    const second = { ...w, id: this._newId('wall'), start: pt(p), end: { ...w.end } };
    w.end = pt(p);
    for (const o of openings) {
      if (o.offset > at) {
        o.wallId = second.id;
        o.offset = r6(o.offset - at);
      }
    }
    this.walls.set(second.id, second);
    return { ok: true, ids: [w.id, second.id] };
  }

  _splitByExistingCorners(id) {
    const ids = [id];
    const corners = [];
    for (const other of this.wallList()) {
      if (other.id === id) continue;
      for (const p of [other.start, other.end]) corners.push(p);
    }
    let current = id;
    const w0 = this.walls.get(id);
    const inner = corners
      .map((p) => ({ p, pr: projectOnSegment(p, w0.start, w0.end) }))
      .filter(({ p, pr }) => pr.dist <= JOIN_TOL && !samePoint(p, w0.start) && !samePoint(p, w0.end))
      .sort((a, b) => b.pr.t - a.pr.t);  // split from the far end so the first piece keeps the id
    const seen = new Set();
    for (const { p } of inner) {
      const k = `${p.x.toFixed(4)},${p.y.toFixed(4)}`;
      if (seen.has(k)) continue;
      seen.add(k);
      const res = this._splitWall(current, p);
      if (res.ok) ids.push(res.ids[1]);
    }
    return ids;
  }

  updateWall(id, patch) {
    return this._transaction('update-wall', () => {
      const w = this.walls.get(id);
      if (!w) return { ok: false, error: 'Wall not found.' };
      if (patch.height !== undefined) {
        if (!(finite(patch.height) && patch.height >= 0.5 && patch.height <= 50)) return { ok: false, error: 'Wall height must be between 0.50 and 50 m.' };
        w.height = r6(patch.height);
      }
      if (patch.thickness !== undefined) {
        if (!(finite(patch.thickness) && patch.thickness >= 0.02 && patch.thickness <= 2)) return { ok: false, error: 'Wall thickness must be between 0.02 and 2 m.' };
        w.thickness = r6(patch.thickness);
      }
      if (patch.material !== undefined) {
        if (!MATERIALS[patch.material]) return { ok: false, error: 'Unknown material.' };
        w.material = patch.material;
      }
      if (patch.length !== undefined) {
        if (!(finite(patch.length) && patch.length >= MIN_WALL_LENGTH)) return { ok: false, error: `Length must be at least ${MIN_WALL_LENGTH} m.` };
        const d = wallDirection(w);
        this._moveCorner(w.end, { x: w.start.x + d.x * patch.length, y: w.start.y + d.y * patch.length });
      }
      if (patch.angle !== undefined) {
        if (!finite(patch.angle)) return { ok: false, error: 'Angle must be a number.' };
        const len = wallLength(w), a = (patch.angle * Math.PI) / 180;
        this._moveCorner(w.end, { x: w.start.x + Math.cos(a) * len, y: w.start.y + Math.sin(a) * len });
      }
      return {};
    });
  }

  /** Move every wall endpoint at ``from`` to ``to`` (keeps connected walls connected). */
  _moveCorner(from, to) {
    this._moveCorners([[from, to]]);
  }

  /** Move several corners at once, matching against the original positions only. */
  _moveCorners(moves) {
    const list = moves.map(([from, to]) => [{ ...from }, pt(to)]);
    const updates = [];
    for (const w of this.walls.values()) {
      for (const e of ['start', 'end']) {
        const hit = list.find(([from]) => samePoint(w[e], from));
        if (hit) updates.push([w, e, hit[1]]);
      }
    }
    for (const [w, e, to] of updates) w[e] = { ...to };
  }

  moveEndpoint(id, which, to) {
    return this._transaction('move-endpoint', () => {
      const w = this.walls.get(id);
      if (!w) return { ok: false, error: 'Wall not found.' };
      this._moveCorner(w[which], to);
      return {};
    });
  }

  /** Translate a wall; walls connected at its corners stretch to follow. */
  moveWall(id, dx, dy) {
    return this._transaction('move-wall', () => {
      const w = this.walls.get(id);
      if (!w) return { ok: false, error: 'Wall not found.' };
      const s = { ...w.start }, e = { ...w.end };
      this._moveCorners([[s, { x: s.x + dx, y: s.y + dy }], [e, { x: e.x + dx, y: e.y + dy }]]);
      return {};
    });
  }

  /** Rotate a wall about its midpoint (degrees, clockwise on screen). */
  rotateWall(id, deg) {
    return this._transaction('rotate-wall', () => {
      const w = this.walls.get(id);
      if (!w) return { ok: false, error: 'Wall not found.' };
      const c = { x: (w.start.x + w.end.x) / 2, y: (w.start.y + w.end.y) / 2 };
      const a = (deg * Math.PI) / 180, cos = Math.cos(a), sin = Math.sin(a);
      const rot = (p) => ({ x: c.x + (p.x - c.x) * cos - (p.y - c.y) * sin, y: c.y + (p.x - c.x) * sin + (p.y - c.y) * cos });
      const s = { ...w.start }, e = { ...w.end };
      this._moveCorners([[s, rot(s)], [e, rot(e)]]);
      return {};
    });
  }

  /** Scale a wall's length about its midpoint. */
  scaleWall(id, factor) {
    return this._transaction('scale-wall', () => {
      const w = this.walls.get(id);
      if (!w) return { ok: false, error: 'Wall not found.' };
      if (!(finite(factor) && factor > 0)) return { ok: false, error: 'Invalid scale.' };
      const c = { x: (w.start.x + w.end.x) / 2, y: (w.start.y + w.end.y) / 2 };
      const sc = (p) => ({ x: c.x + (p.x - c.x) * factor, y: c.y + (p.y - c.y) * factor });
      const s = { ...w.start }, e = { ...w.end };
      const oldLen = wallLength(w);
      this._moveCorners([[s, sc(s)], [e, sc(e)]]);
      for (const o of this.openingsOf(id)) o.offset = r6(o.offset + (wallLength(w) - oldLen) / 2);
      return {};
    });
  }

  removeWall(id) {
    return this._transaction('remove-wall', () => {
      if (!this.walls.delete(id)) return { ok: false, error: 'Wall not found.' };
      for (const o of [...this.openings.values()]) if (o.wallId === id) this.openings.delete(o.id);
      return {};
    });
  }

  // ------------------------------------------------------------ openings
  addOpening({ type, wallId, offset, width, height, sill, hinge = 'left', swing = 'in' }) {
    return this._transaction('add-opening', () => {
      if (!OPENING_DEFAULTS[type]) return { ok: false, error: 'Unknown opening type.' };
      const w = this.walls.get(wallId);
      if (!w) return { ok: false, error: 'Doors and windows must be placed on a wall.' };
      const d = OPENING_DEFAULTS[type];
      const o = {
        id: this._newId(type),
        type,
        wallId,
        offset: r6(offset),
        width: width ?? d.width,
        height: height ?? d.height,
        sill: sill ?? d.sill,
        hinge,
        swing,
      };
      const err = validateOpening(w, o, this.openingsOf(wallId));
      if (err) return { ok: false, error: err };
      this.openings.set(o.id, o);
      return { id: o.id };
    });
  }

  updateOpening(id, patch) {
    return this._transaction('update-opening', () => {
      const o = this.openings.get(id);
      if (!o) return { ok: false, error: 'Opening not found.' };
      for (const key of ['offset', 'width', 'height', 'sill']) {
        if (patch[key] !== undefined) {
          if (!finite(patch[key])) return { ok: false, error: `${key} must be a number.` };
          o[key] = r6(patch[key]);
        }
      }
      if (patch.hinge !== undefined) o.hinge = patch.hinge === 'right' ? 'right' : 'left';
      if (patch.swing !== undefined) o.swing = patch.swing === 'out' ? 'out' : 'in';
      return {};
    });
  }

  removeOpening(id) {
    return this._transaction('remove-opening', () => {
      if (!this.openings.delete(id)) return { ok: false, error: 'Opening not found.' };
      return {};
    });
  }

  renameRoom(id, name) {
    const room = this.getRoom(id);
    if (!room) return { ok: false, error: 'Room not found.' };
    this.roomNames[room.key] = String(name).slice(0, 60);
    this._changed('rename-room');
    return { ok: true };
  }

  updateSettings(patch) {
    return this._transaction('settings', () => {
      for (const key of ['wallHeight', 'wallThickness', 'floorThickness']) {
        if (patch[key] !== undefined) {
          if (!(finite(patch[key]) && patch[key] > 0)) return { ok: false, error: `${key} must be positive.` };
          this.settings[key] = r6(patch[key]);
        }
      }
      if (patch.material !== undefined && MATERIALS[patch.material]) this.settings.material = patch.material;
      return {};
    });
  }

  /**
   * ROOM tool: a rectangle of walls between two corners. Edges that lie on existing
   * walls are shared instead of duplicated, so rooms can be placed side by side.
   */
  addRoom(a, b) {
    return this._transaction('add-room', () => {
      const x0 = Math.min(a.x, b.x), x1 = Math.max(a.x, b.x), y0 = Math.min(a.y, b.y), y1 = Math.max(a.y, b.y);
      if (x1 - x0 < 0.5 || y1 - y0 < 0.5) return { ok: false, error: 'A room must be at least 0.50 × 0.50 m.' };
      const c = [{ x: x0, y: y0 }, { x: x1, y: y0 }, { x: x1, y: y1 }, { x: x0, y: y1 }];
      const ids = [];
      for (let i = 0; i < 4; i++) {
        for (const part of uncoveredParts(c[i], c[(i + 1) % 4], this.wallList())) {
          const r = this._addWallRaw(part);
          if (r.ok === false) return r;
          ids.push(...r.ids);
        }
      }
      return { ids, width: r6(x1 - x0), depth: r6(y1 - y0) };
    });
  }

  /** Delete a room's walls, keeping walls it shares with other rooms. */
  removeRoom(id) {
    return this._transaction('remove-room', () => {
      const room = this.getRoom(id);
      if (!room) return { ok: false, error: 'Room not found.' };
      const shared = new Set(this.rooms.filter((r) => r.id !== id).flatMap((r) => r.wallIds));
      for (const wid of room.wallIds) {
        if (shared.has(wid)) continue;
        this.walls.delete(wid);
        for (const o of [...this.openings.values()]) if (o.wallId === wid) this.openings.delete(o.id);
      }
      return {};
    });
  }

  /** Split a wall in two at fraction t of its length (adds a corner you can drag). */
  splitWall(id, t = 0.5) {
    return this._transaction('split-wall', () => {
      const w = this.walls.get(id);
      if (!w) return { ok: false, error: 'Wall not found.' };
      if (wallLength(w) * Math.min(t, 1 - t) < MIN_WALL_LENGTH) return { ok: false, error: 'Wall is too short to split.' };
      const p = { x: w.start.x + (w.end.x - w.start.x) * t, y: w.start.y + (w.end.y - w.start.y) * t };
      return this._splitWall(id, p);
    });
  }

  /** Copy a wall or furniture item next to the original. Tries a few offsets until one is valid. */
  duplicate(selection) {
    if (selection?.kind === 'furniture') {
      const f = this.furniture.get(selection.id);
      if (!f) return { ok: false, error: 'Item not found.' };
      return this.addFurniture({ ...f, x: f.x + 0.3, y: f.y + 0.3 });
    }
    if (selection?.kind !== 'wall') return { ok: false, error: 'Select a wall or a furniture item to duplicate it.' };
    const w = this.walls.get(selection.id);
    if (!w) return { ok: false, error: 'Wall not found.' };
    const d = wallDirection(w);
    let last = null;
    for (const k of [1, -1, 2, -2, 3]) {
      const off = { x: -d.y * k, y: d.x * k };
      const r = this.addWall({ ...w, start: { x: w.start.x + off.x, y: w.start.y + off.y }, end: { x: w.end.x + off.x, y: w.end.y + off.y } });
      if (r.ok) return r;
      last = r;
    }
    return last;
  }

  // ------------------------------------------------------------ furniture
  addFurniture({ type, x, y, rotation = 0, w, d, h }) {
    return this._transaction('add-furniture', () => {
      const spec = FURNITURE[type];
      if (!spec) return { ok: false, error: 'Unknown furniture type.' };
      const item = { id: this._newId('item'), type, x: r6(x), y: r6(y), rotation: r6(rotation), w: w ?? spec.w, d: d ?? spec.d, h: h ?? spec.h };
      const err = validateFurniture(item);
      if (err) return { ok: false, error: err };
      this.furniture.set(item.id, item);
      return { id: item.id };
    });
  }

  updateFurniture(id, patch) {
    return this._transaction('update-furniture', () => {
      const f = this.furniture.get(id);
      if (!f) return { ok: false, error: 'Item not found.' };
      for (const k of ['x', 'y', 'rotation', 'w', 'd', 'h']) {
        if (patch[k] === undefined) continue;
        if (!finite(patch[k])) return { ok: false, error: `${k} must be a number.` };
        f[k] = r6(k === 'rotation' ? ((patch[k] % 360) + 360) % 360 : patch[k]);
      }
      const err = validateFurniture(f);
      return err ? { ok: false, error: err } : {};
    });
  }

  moveFurniture(id, dx, dy) {
    const f = this.furniture.get(id);
    return f ? this.updateFurniture(id, { x: f.x + dx, y: f.y + dy }) : { ok: false, error: 'Item not found.' };
  }

  rotateFurniture(id, deg) {
    const f = this.furniture.get(id);
    return f ? this.updateFurniture(id, { rotation: f.rotation + deg }) : { ok: false, error: 'Item not found.' };
  }

  removeFurniture(id) {
    return this._transaction('remove-furniture', () => (this.furniture.delete(id) ? {} : { ok: false, error: 'Item not found.' }));
  }

  getFurniture(id) { return this.furniture.get(id) || null; }

  clear() {
    this.walls.clear();
    this.openings.clear();
    this.furniture.clear();
    this.roomNames = {};
    this._changed('clear');
  }

  // ------------------------------------------------------------ derived data
  _derive() {
    const rooms = detectRooms(this.wallList());
    let n = 1;
    this.rooms = rooms.map((r) => ({
      id: `room-${hashKey(r.key)}`,
      key: r.key,
      name: this.roomNames[r.key] || `Room ${n++}`,
      boundary: r.points.map(pt),
      area: r6(r.area),
      perimeter: r6(r.perimeter),
      wallIds: r.wallIds,
    }));
  }

  roomAt(p) {
    return this.rooms.find((r) => pointInPolygon(p, r.boundary)) || null;
  }

  // ------------------------------------------------------------ serialisation
  toJSON() {
    return {
      format: FORMAT,
      version: FORMAT_VERSION,
      units: 'm',
      coordinateSystem: 'plan: x right, y down (metres); 3D: X = x, Z = y, Y up',
      settings: { ...this.settings },
      nextId: this._nextId,
      walls: this.wallList().map((w) => ({
        id: w.id,
        start: { ...w.start },
        end: { ...w.end },
        length: r6(wallLength(w)),
        angle: r6(wallAngle(w)),
        height: w.height,
        thickness: w.thickness,
        material: w.material,
        ...(w.locked ? { locked: true } : {}),
        connectedWallIds: this.connectedWallIds(w.id),
      })),
      openings: [...this.openings.values()].map((o) => {
        const w = this.walls.get(o.wallId);
        return {
          id: o.id,
          type: o.type,
          wallId: o.wallId,
          offset: o.offset,
          position: pt(openingPosition(w, o.offset)),
          width: o.width,
          height: o.height,
          sill: o.sill,
          orientation: { angle: r6(wallAngle(w)), hinge: o.hinge, swing: o.swing },
          ...(o.locked ? { locked: true } : {}),
        };
      }),
      rooms: this.rooms.map((r) => ({
        id: r.id, key: r.key, name: r.name, boundary: r.boundary, area: r.area, perimeter: r.perimeter, wallIds: r.wallIds,
      })),
      furniture: [...this.furniture.values()].map((f) => ({ ...f })),
      summary: { wallCount: this.walls.size, openingCount: this.openings.size, roomCount: this.rooms.length, furnitureCount: this.furniture.size, totalFloorArea: r6(this.totalFloorArea()) },
      disclaimer: 'Conceptual design model. Not a structural or building-code verification.',
    };
  }

  snapshot() {
    return JSON.stringify({
      settings: this.settings,
      nextId: this._nextId,
      walls: this.wallList(),
      openings: [...this.openings.values()],
      furniture: [...this.furniture.values()],
      roomNames: this.roomNames,
    });
  }

  restore(snapshotText) {
    this._load(JSON.parse(snapshotText), { silent: false });
  }

  /** Restore without notifying (used while dragging; the next operation notifies). */
  restoreSilently(snapshotText) {
    this._load(JSON.parse(snapshotText), { silent: true });
  }

  /** Notify listeners without a change (e.g. after a silent restore). */
  refresh() {
    this._changed('refresh');
  }

  _load(data, { silent }) {
    this.settings = { ...this.settings, ...data.settings };
    this._nextId = data.nextId || 1;
    this.walls = new Map(data.walls.map((w) => [w.id, { ...w, start: { ...w.start }, end: { ...w.end } }]));
    this.openings = new Map((data.openings || []).map((o) => [o.id, { ...o }]));
    this.furniture = new Map((data.furniture || []).map((f) => [f.id, { ...f }]));
    this.roomNames = { ...(data.roomNames || {}) };
    if (silent) this._derive();
    else this._changed('restore');
  }

  /** Replace the model with a saved JSON document. Throws ModelError listing every problem. */
  loadJSON(doc) {
    const errors = validateDocument(doc);
    if (errors.length) throw new ModelError(`Invalid model file:\n- ${errors.slice(0, 8).join('\n- ')}`);
    const names = {};
    for (const r of doc.rooms || []) if (r.key && r.name) names[r.key] = r.name;
    const maxId = Math.max(0, ...[...doc.walls, ...(doc.openings || []), ...(doc.furniture || [])].map((e) => parseInt(String(e.id).split('-').pop(), 10) || 0));
    const data = {
      settings: doc.settings || {},
      nextId: Math.max(doc.nextId || 1, maxId + 1),
      walls: doc.walls.map((w) => ({ id: w.id, start: pt(w.start), end: pt(w.end), height: w.height, thickness: w.thickness, material: MATERIALS[w.material] ? w.material : 'concrete', ...(w.locked === true ? { locked: true } : {}) })),
      openings: (doc.openings || []).map((o) => ({
        id: o.id, type: o.type, wallId: o.wallId, offset: o.offset, width: o.width, height: o.height, sill: o.sill,
        hinge: o.orientation?.hinge === 'right' ? 'right' : 'left', swing: o.orientation?.swing === 'out' ? 'out' : 'in',
        ...(o.locked === true ? { locked: true } : {}),
      })),
      furniture: (doc.furniture || []).map((f) => ({ id: f.id, type: f.type, x: f.x, y: f.y, rotation: f.rotation || 0, w: f.w, d: f.d, h: f.h, ...(f.locked === true ? { locked: true } : {}) })),
      roomNames: names,
    };
    const backup = this.snapshot();
    this._load(data, { silent: true });
    const problem = this._validateGeometry();
    if (problem) {
      this._load(JSON.parse(backup), { silent: true });
      throw new ModelError(`Invalid model geometry: ${problem}`);
    }
    this._changed('load');
  }
}

export class ModelError extends Error {}

function validateFurniture(f) {
  if (!FURNITURE[f.type]) return 'Unknown furniture type.';
  if (![f.x, f.y, f.rotation].every(finite)) return 'Furniture position must be numbers.';
  for (const k of ['w', 'd', 'h']) if (!(finite(f[k]) && f[k] >= 0.02 && f[k] <= 20)) return 'Furniture size must be between 0.02 and 20 m.';
  return null;
}

function hashKey(text) {
  let h = 2166136261;
  for (let i = 0; i < text.length; i++) h = Math.imul(h ^ text.charCodeAt(i), 16777619);
  return (h >>> 0).toString(36);
}

/** Structural checks of a saved document (types, units, references). */
export function validateDocument(doc) {
  const errors = [];
  if (!doc || typeof doc !== 'object') return ['File is not a JSON object.'];
  if (doc.format !== FORMAT) errors.push(`"format" must be "${FORMAT}".`);
  if (doc.units && doc.units !== 'm') errors.push('Only metre units are supported.');
  if (!Array.isArray(doc.walls)) errors.push('"walls" must be a list.');
  const ids = new Set();
  const isPoint = (p) => p && finite(p.x) && finite(p.y);
  for (const [i, w] of (Array.isArray(doc.walls) ? doc.walls : []).entries()) {
    if (!w.id || ids.has(w.id)) errors.push(`Wall ${i + 1}: missing or duplicate id.`);
    ids.add(w.id);
    if (!isPoint(w.start) || !isPoint(w.end)) errors.push(`Wall ${w.id}: start/end must be {x, y} numbers.`);
    if (!(finite(w.height) && w.height > 0)) errors.push(`Wall ${w.id}: height must be a positive number.`);
    if (!(finite(w.thickness) && w.thickness > 0)) errors.push(`Wall ${w.id}: thickness must be a positive number.`);
    if (isPoint(w.start) && isPoint(w.end) && distance(w.start, w.end) < MIN_WALL_LENGTH) errors.push(`Wall ${w.id}: too short.`);
  }
  for (const [i, f] of (Array.isArray(doc.furniture) ? doc.furniture : []).entries()) {
    if (!f.id || ids.has(f.id)) errors.push(`Furniture ${i + 1}: missing or duplicate id.`);
    ids.add(f.id);
    if (!FURNITURE[f.type]) errors.push(`Furniture ${f.id}: unknown type "${f.type}".`);
    for (const k of ['x', 'y', 'w', 'd', 'h']) if (!finite(f[k])) errors.push(`Furniture ${f.id}: ${k} must be a number.`);
  }
  for (const [i, o] of (Array.isArray(doc.openings) ? doc.openings : []).entries()) {
    if (!o.id || ids.has(o.id)) errors.push(`Opening ${i + 1}: missing or duplicate id.`);
    ids.add(o.id);
    if (!OPENING_DEFAULTS[o.type]) errors.push(`Opening ${o.id}: type must be "door" or "window".`);
    if (!(doc.walls || []).some((w) => w.id === o.wallId)) errors.push(`Opening ${o.id}: wall "${o.wallId}" does not exist.`);
    for (const k of ['offset', 'width', 'height', 'sill']) if (!finite(o[k])) errors.push(`Opening ${o.id}: ${k} must be a number.`);
  }
  return errors;
}
