// DOM side of the app: toolbar, properties panel, measurement read-out, drawing
// settings, hand-tracking panel, save/load and keyboard shortcuts.

import { wallAngle, wallLength } from './geometry.js';
import { FURNITURE, MATERIALS } from './model.js';
import { formatAngle, formatArea, formatLength, parseLength } from './measurement_system.js';

const $ = (sel) => document.querySelector(sel);
const POSE_LABEL = { point: 'POINT', pinch: 'PINCH', open_palm: 'PALM', fist: 'FIST', peace: 'V-SIGN', none: 'HAND' };
const HOLD_ACTION = { open_palm: 'NEXT TOOL', fist: 'CONFIRM', peace: 'UNDO' };
const PRESETS = {
  precise: { pinch: 0.28, smooth: 0.6, frames: 4, beta: 0.01 },
  balanced: { pinch: 0.30, smooth: 1.2, frames: 3, beta: 0.02 },
  fast: { pinch: 0.32, smooth: 2.5, frames: 2, beta: 0.05 },
};

function loadPrefs(key, fallback) {
  try { return { ...fallback, ...JSON.parse(localStorage.getItem(key) || '{}') }; } catch { return { ...fallback }; }
}

function savePrefs(key, value) {
  try { localStorage.setItem(key, JSON.stringify(value)); } catch { /* storage unavailable */ }
}
const TOOL_HINT = {
  select: 'SELECT: click / pinch an element to select it; drag to move. Drag a yellow handle to move a corner.',
  wall: 'WALL: click / pinch to start, click again for each corner. Type a length + Enter for an exact wall. Enter / fist = finish.',
  room: 'ROOM: drag (or pinch-drag) a rectangle — four connected walls in one go. Rooms side by side share their wall.',
  furniture: 'FURNITURE: pick an item in the top bar, then click / pinch to place it at real size.',
  door: 'DOOR: click / pinch on a wall to place a 0.90 m door.',
  window: 'WINDOW: click / pinch on a wall to place a 1.20 m window.',
  rotate: 'ROTATE: drag a wall sideways, or pinch it and turn your wrist.',
};

export class UIController {
  constructor(app) {
    this.app = app;
    this.model = app.model;
    this.state = app.state;
    this._msgTimer = null;
    this._bindToolbar();
    this._bindSettings();
    this._bindMeasure();
    this._bindGestureSettings();
    this._bindTabs();
    this._bindKeyboard();
    this.state.addEventListener('tool', () => this.refreshTool());
    this.state.addEventListener('selection', () => { this.renderProperties(); this.renderContextBar(); });
    this.state.addEventListener('tool', () => this.renderContextBar());
    this.state.addEventListener('cursor', () => this.renderMeasure());
    this.app.history.onChange(() => this.refreshHistory());
    this.refreshTool();
    this.refreshHistory();
    this.setView('split');
  }

  // ------------------------------------------------------------ messages
  notify(text, level = 'info') {
    if (level === 'error' && this.app.approval?.pending && /^Accept/.test(text)) {   // shake the bar so it is noticed
      const bar = $('#approve-bar');
      bar.classList.remove('nag'); void bar.offsetWidth; bar.classList.add('nag');
    }
    const el = $('#status-msg');
    el.textContent = text.toUpperCase();
    el.className = level === 'error' ? 'error' : level === 'ok' ? 'ok' : '';
    clearTimeout(this._msgTimer);
    this._msgTimer = setTimeout(() => { el.className = ''; }, level === 'error' ? 5000 : 2500);
  }

  // ------------------------------------------------------------ toolbar / view
  _bindToolbar() {
    document.querySelectorAll('[data-tool]').forEach((b) => b.addEventListener('click', () => this.state.setTool(b.dataset.tool)));
    document.querySelectorAll('[data-view]').forEach((b) => b.addEventListener('click', () => this.setView(b.dataset.view)));
    const actions = {
      new: () => this.app.newModel(),
      sample: () => this.app.loadSample(),
      save: () => this.app.save(),
      load: () => $('#load-file').click(),
      undo: () => this.app.undo(),
      redo: () => this.app.redo(),
      delete: () => this.app.deleteSelection(),
      fit: () => this.app.fit(),
    };
    document.querySelectorAll('[data-action]').forEach((b) => b.addEventListener('click', () => actions[b.dataset.action]?.()));
    $('#load-file').addEventListener('change', async (e) => {
      const file = e.target.files[0];
      e.target.value = '';
      if (file) this.app.loadFile(file);
    });
    for (const b of document.querySelectorAll('button')) b.addEventListener('mousedown', (e) => e.preventDefault()); // keep keyboard focus on the page
  }

  setView(view) {
    $('#workspace').dataset.view = view;
    document.querySelectorAll('[data-view]').forEach((b) => b.classList.toggle('active', b.dataset.view === view));
    this.app.onViewChanged?.(view);
  }

  refreshTool() {
    document.querySelectorAll('[data-tool]').forEach((b) => b.classList.toggle('active', b.dataset.tool === this.state.tool));
    $('#status-tool').textContent = `TOOL: ${this.state.tool.toUpperCase()}`;
    $('#hud-tool').textContent = this.state.tool.toUpperCase();
    this.app.editor?.invalidate();
    this.refreshHint();
  }

  refreshHint() {
    const empty = this.model.walls.size === 0;
    $('#plan-hint').textContent = empty ? `${TOOL_HINT[this.state.tool]}${this.state.tool !== 'wall' ? '  Press W to draw walls, or SAMPLE.' : ''}` : '';
  }

  refreshHistory() {
    $('[data-action="undo"]').disabled = !this.app.history.canUndo();
    $('[data-action="redo"]').disabled = !this.app.history.canRedo();
  }

  refreshModelStats() {
    const m = this.model;
    $('#status-model').textContent = `${m.walls.size} WALLS · ${m.openings.size} OPENINGS · ${m.rooms.length} ROOMS · ${formatArea(m.totalFloorArea())}`;
    this.refreshHint();
  }

  // ------------------------------------------------------------ settings
  _bindSettings() {
    const st = this.state;
    $('#set-grid').addEventListener('change', (e) => st.setOption('gridSize', parseFloat(e.target.value)));
    $('#set-snap').addEventListener('change', (e) => st.setOption('snapGrid', e.target.checked));
    $('#set-ortho').addEventListener('change', (e) => st.setOption('ortho', e.target.checked));
    $('#set-angles').addEventListener('change', (e) => st.setOption('snapAngles', e.target.checked));
    $('#set-dims').addEventListener('change', (e) => st.setOption('showDimensions', e.target.checked));
    $('#set-axis').addEventListener('change', (e) => {
      st.setOption('axisLock', e.target.checked);
      this.notify(e.target.checked ? 'Axis lock on: drags move straight along x or y.' : 'Axis lock off: drags move freely.');
    });
    $('#set-approve').addEventListener('change', (e) => {
      this.app.approval.setEnabled(e.target.checked);
      this.notify(e.target.checked ? 'Every change is now shown as a preview to ACCEPT or REJECT.' : 'Changes are applied directly (undo still works).');
    });
    $('#approve-yes').addEventListener('click', () => this.app.acceptPreview());
    $('#approve-no').addEventListener('click', () => this.app.rejectPreview());
    $('#lock-walls').addEventListener('click', () => this.app.setAllLocked(true));
    $('#unlock-all').addEventListener('click', () => this.app.setAllLocked(false));
    $('#set-ceilings').addEventListener('change', (e) => this.app.setCeilings(e.target.checked));
    $('#set-scale').addEventListener('change', (e) => {
      const v = parseFloat(e.target.value);
      if (!(v >= 10 && v <= 1000)) {
        this.notify('Drawing scale must be between 10 and 1000 px per metre.', 'error');
        e.target.value = this.app.editor.view.pxPerMetre;
        return;
      }
      this.app.editor.view.setPxPerMetre(v);
      this.app.editor.invalidate();
      this.refreshPlanLabel();
      this.notify(`Drawing scale: 1 m = ${v} px at 100 % zoom. Model dimensions are unchanged.`);
    });
  }

  refreshPlanLabel() {
    const v = this.app.editor.view;
    $('#plan-label').textContent = `PLAN · 1 m = ${Math.round(v.scale)} px · ZOOM ${Math.round(v.zoom * 100)}%`;
  }

  // ------------------------------------------------------------ measurement
  _bindMeasure() {
    $('#exact-form').addEventListener('submit', (e) => {
      e.preventDefault();
      const input = $('#exact-length');
      const value = parseLength(input.value);
      if (!(value > 0)) {
        input.classList.add('invalid');
        this.notify('Type a length such as 4, 4.25, 425cm or 4250mm.', 'error');
        return;
      }
      input.classList.remove('invalid');
      if (this.app.editor.chain) {
        this.app.editor.typed = String(value);
        this.app.editor.applyTypedLength();
      } else if (this.state.selection?.kind === 'wall') {
        this.app.applyWallPatch(this.state.selection.id, { length: value });
      } else {
        this.notify('Start a wall (W) or select a wall first.', 'error');
        return;
      }
      input.value = '';
      input.blur();
    });
  }

  renderMeasure() {
    const live = this.state.live, c = this.state.cursor;
    const main = $('#measure-main'), sub = $('#measure-sub');
    if (live?.room) {
      main.textContent = `${live.room.w.toFixed(2)} × ${live.room.d.toFixed(2)}`;
      sub.textContent = `ROOM · ${formatArea(live.room.w * live.room.d)}`;
    } else if (live) {
      main.textContent = live.typed ? `${live.typed}_` : formatLength(live.length);
      sub.textContent = `ANGLE ${formatAngle(live.angle)}`;
    } else if (this.state.selection?.kind === 'wall') {
      const w = this.model.getWall(this.state.selection.id);
      if (w) {
        main.textContent = formatLength(wallLength(w));
        sub.textContent = `SELECTED WALL · ${formatAngle(wallAngle(w))}`;
      }
    } else if (this.state.selection?.kind === 'room') {
      const r = this.model.getRoom(this.state.selection.id);
      if (r) {
        main.textContent = formatArea(r.area);
        sub.textContent = `${r.name.toUpperCase()} · PERIMETER ${formatLength(r.perimeter)}`;
      }
    } else {
      main.textContent = formatArea(this.model.totalFloorArea());
      sub.textContent = 'TOTAL FLOOR AREA';
    }
    if (c && !live) sub.textContent += `  ·  X ${c.x.toFixed(2)}  Y ${c.y.toFixed(2)}`;
  }

  // ------------------------------------------------------------ properties
  renderProperties() {
    const sel = this.state.selection;
    const body = $('#props-body');
    body.innerHTML = '';
    if (sel?.kind === 'wall' && this.model.getWall(sel.id)) this._wallProps(body, this.model.getWall(sel.id));
    else if (sel?.kind === 'opening' && this.model.getOpening(sel.id)) this._openingProps(body, this.model.getOpening(sel.id));
    else if (sel?.kind === 'room' && this.model.getRoom(sel.id)) this._roomProps(body, this.model.getRoom(sel.id));
    else if (sel?.kind === 'furniture' && this.model.getFurniture(sel.id)) this._furnitureProps(body, this.model.getFurniture(sel.id));
    else this._modelProps(body);
    this.renderMeasure();
  }

  _field(body, label, value, onCommit, { unit = 'm', type = 'length' } = {}) {
    const row = document.createElement('div');
    row.className = 'field';
    const id = `f-${label.replace(/\W+/g, '-').toLowerCase()}`;
    row.innerHTML = `<label for="${id}">${label}${unit ? ` (${unit})` : ''}</label>`;
    const input = document.createElement('input');
    input.type = 'text';
    input.id = id;
    input.value = value;
    const commit = () => {
      const v = type === 'length' ? parseLength(input.value) : parseFloat(input.value);
      if (!Number.isFinite(v)) {
        input.classList.add('invalid');
        this.notify(`${label}: please enter a number.`, 'error');
        return;
      }
      const res = onCommit(v);
      if (res && res.ok === false) input.classList.add('invalid');
      else input.classList.remove('invalid');
    };
    input.addEventListener('change', commit);
    input.addEventListener('keydown', (e) => { if (e.key === 'Enter') input.blur(); });   // blur fires 'change' once
    row.appendChild(input);
    body.appendChild(row);
    return input;
  }

  _select(body, label, options, value, onChange) {
    const row = document.createElement('div');
    row.className = 'field';
    const id = `s-${label.toLowerCase()}`;
    row.innerHTML = `<label for="${id}">${label}</label>`;
    const sel = document.createElement('select');
    sel.id = id;
    for (const [v, text] of options) sel.add(new Option(text, v, false, v === value));
    sel.addEventListener('change', () => onChange(sel.value));
    row.appendChild(sel);
    body.appendChild(row);
  }

  _kv(body, pairs) {
    const dl = document.createElement('dl');
    dl.className = 'kv';
    for (const [k, v] of pairs) dl.insertAdjacentHTML('beforeend', `<dt>${k}</dt><dd>${v}</dd>`);
    body.appendChild(dl);
  }

  _buttons(body, buttons) {
    const row = document.createElement('div');
    row.className = 'row';
    for (const [text, fn, cls] of buttons) {
      const b = document.createElement('button');
      b.textContent = text;
      if (cls) b.className = cls;
      b.addEventListener('click', fn);
      row.appendChild(b);
    }
    body.appendChild(row);
  }

  _wallProps(body, w) {
    $('#props-title').textContent = `WALL ${w.id.split('-')[1]}`;
    const patch = (p) => this.app.applyWallPatch(w.id, p);
    this._field(body, 'Length', wallLength(w).toFixed(3), (v) => patch({ length: v }));
    this._field(body, 'Height', w.height.toFixed(3), (v) => patch({ height: v }));
    this._field(body, 'Thickness', w.thickness.toFixed(3), (v) => patch({ thickness: v }));
    this._field(body, 'Angle', wallAngle(w).toFixed(1), (v) => patch({ angle: v }), { unit: '°', type: 'number' });
    this._select(body, 'Material', Object.entries(MATERIALS).map(([k, m]) => [k, m.label]), w.material, (v) => patch({ material: v }));
    const conn = this.model.connectedWallIds(w.id);
    this._kv(body, [
      ['Start', `${w.start.x.toFixed(2)}, ${w.start.y.toFixed(2)}`],
      ['End', `${w.end.x.toFixed(2)}, ${w.end.y.toFixed(2)}`],
      ['Connected', conn.length ? conn.map((id) => id.split('-')[1]).join(', ') : 'none'],
      ['Openings', String(this.model.openingsOf(w.id).length)],
    ]);
    this._buttons(body, [
      ['⟲ 15°', () => this.app.rotateSelection(-15)],
      ['⟳ 15°', () => this.app.rotateSelection(15)],
      ['DELETE', () => this.app.deleteSelection(), 'danger'],
    ]);
  }

  _openingProps(body, o) {
    const w = this.model.getWall(o.wallId);
    $('#props-title').textContent = `${o.type.toUpperCase()} ${o.id.split('-')[1]}`;
    const patch = (p) => this.app.applyOpeningPatch(o.id, p);
    this._field(body, 'Offset', o.offset.toFixed(3), (v) => patch({ offset: v }));
    this._field(body, 'Width', o.width.toFixed(3), (v) => patch({ width: v }));
    this._field(body, 'Height', o.height.toFixed(3), (v) => patch({ height: v }));
    this._field(body, 'Sill', o.sill.toFixed(3), (v) => patch({ sill: v }));
    if (o.type === 'door') {
      this._select(body, 'Hinge', [['left', 'Left'], ['right', 'Right']], o.hinge, (v) => patch({ hinge: v }));
      this._select(body, 'Swing', [['in', 'Inward'], ['out', 'Outward']], o.swing, (v) => patch({ swing: v }));
    }
    this._kv(body, [
      ['On wall', `${o.wallId.split('-')[1]} (${formatLength(wallLength(w))})`],
      ['Offset', 'centre, from wall start'],
    ]);
    this._buttons(body, [['DELETE', () => this.app.deleteSelection(), 'danger']]);
  }

  _roomProps(body, r) {
    $('#props-title').textContent = 'ROOM';
    const row = document.createElement('div');
    row.className = 'field';
    row.innerHTML = '<label for="room-name">Name</label>';
    const input = document.createElement('input');
    input.type = 'text';
    input.id = 'room-name';
    input.value = r.name;
    input.addEventListener('change', () => this.app.renameRoom(r.id, input.value));
    row.appendChild(input);
    body.appendChild(row);
    this._kv(body, [
      ['Area', formatArea(r.area)],
      ['Perimeter', formatLength(r.perimeter)],
      ['Walls', String(r.wallIds.length)],
      ['Corners', String(r.boundary.length)],
    ]);
    body.insertAdjacentHTML('beforeend', '<div class="hint">Area of the polygon through the wall centre lines.</div>');
  }

  _furnitureProps(body, f) {
    $('#props-title').textContent = FURNITURE[f.type].label.toUpperCase();
    const patch = (p) => this.app.applyFurniturePatch(f.id, p);
    this._field(body, 'Width', f.w.toFixed(3), (v) => patch({ w: v }));
    this._field(body, 'Depth', f.d.toFixed(3), (v) => patch({ d: v }));
    this._field(body, 'Height', f.h.toFixed(3), (v) => patch({ h: v }));
    this._field(body, 'Rotation', f.rotation.toFixed(1), (v) => patch({ rotation: v }), { unit: '°', type: 'number' });
    this._field(body, 'Centre X', f.x.toFixed(3), (v) => patch({ x: v }));
    this._field(body, 'Centre Y', f.y.toFixed(3), (v) => patch({ y: v }));
    this._buttons(body, [
      ['⟳ 90°', () => this.app.rotateSelection(90)],
      ['DUPLICATE', () => this.app.duplicateSelection()],
      ['DELETE', () => this.app.deleteSelection(), 'danger'],
    ]);
  }

  // ------------------------------------------------------------ context action bar
  /** Big, hand-friendly buttons for the current selection (or the furniture palette). */
  /** The ACCEPT / REJECT bar for the change being previewed. */
  renderApproval() {
    const bar = $('#approve-bar'), approval = this.app.approval;
    bar.hidden = !approval.pending;
    if (approval.pending) $('#approve-title').textContent = approval.title;
  }

  renderContextBar() {
    const bar = $('#context-bar');
    if (this.app.approval?.pending) { bar.hidden = true; return; }      // answer the preview first
    if (bar.contains(document.activeElement) && document.activeElement.tagName === 'INPUT') return;  // don't clobber typing
    const sel = this.state.selection, m = this.model, app = this.app;
    const items = [];
    const title = (t) => items.push(`<span class="ctx-title">${t}</span>`);
    const btn = (label, action, cls = '') => items.push(`<button class="${cls}" data-ctx="${action}">${label}</button>`);
    if (this.state.tool === 'furniture') {
      title('PLACE:');
      for (const [key, f] of Object.entries(FURNITURE)) {
        items.push(`<button class="ctx-chip${key === this.state.furnitureType ? ' active' : ''}" data-furn="${key}" title="${f.w} × ${f.d} m">${f.label.toUpperCase()}</button>`);
      }
    } else if (sel && this.app._exists(sel)) {
      const locked = m.isLocked(sel);
      const step = `${Math.round(this._step() * 100)} cm`;
      const arrows = () => {
        items.push('<span class="ctx-pad">');
        btn('←', 'left', 'ctx-arrow'); btn('↑', 'up', 'ctx-arrow'); btn('↓', 'down', 'ctx-arrow'); btn('→', 'right', 'ctx-arrow');
        items.push(`</span><span class="ctx-note">${step}</span>`);
      };
      const lockBtn = () => (locked ? btn('🔓 UNLOCK', 'lock', 'ctx-lock locked') : btn('🔒 LOCK', 'lock', 'ctx-lock'));
      if (sel.kind === 'wall') {
        const w = m.getWall(sel.id);
        title(`${locked ? '🔒 ' : ''}WALL · ${wallLength(w).toFixed(2)} m`);
        if (!locked) {
          arrows();
          btn('−10 cm', 'shorter');
          items.push(`<input type="text" id="ctx-length" value="${wallLength(w).toFixed(2)}" title="Type a length and press Enter" aria-label="Wall length in metres">`);
          btn('+10 cm', 'longer');
          btn('⟳ 90°', 'rot90'); btn('SPLIT', 'split'); btn('DUPLICATE', 'dup');
        }
        lockBtn();
        if (!locked) btn('DELETE', 'delete', 'danger');
      } else if (sel.kind === 'opening') {
        const o = m.getOpening(sel.id);
        title(`${locked ? '🔒 ' : ''}${o.type.toUpperCase()} · ${o.width.toFixed(2)} m`);
        if (!locked) {
          btn('◀', 'slideBack', 'ctx-arrow'); btn('▶', 'slideFwd', 'ctx-arrow');
          items.push(`<span class="ctx-note">${step}</span>`);
          btn('NARROWER', 'narrower'); btn('WIDER', 'wider');
          if (o.type === 'door') { btn('FLIP HINGE', 'hinge'); btn('FLIP SWING', 'swing'); }
        }
        lockBtn();
        if (!locked) btn('DELETE', 'delete', 'danger');
      } else if (sel.kind === 'room') {
        const r = m.getRoom(sel.id);
        title(`${locked ? '🔒 ' : ''}${r.name.toUpperCase()} · ${formatArea(r.area)}`);
        locked ? btn('🔓 UNLOCK ROOM', 'lock', 'ctx-lock locked') : btn('🔒 LOCK ROOM', 'lock', 'ctx-lock');
        if (!locked) btn('DELETE ROOM', 'delete', 'danger');
      } else if (sel.kind === 'furniture') {
        const f = m.getFurniture(sel.id);
        title(`${locked ? '🔒 ' : ''}${FURNITURE[f.type].label.toUpperCase()} · ${f.w.toFixed(2)} × ${f.d.toFixed(2)} m`);
        if (!locked) { arrows(); btn('⟳ 90°', 'rot90'); btn('DUPLICATE', 'dup'); }
        lockBtn();
        if (!locked) btn('DELETE', 'delete', 'danger');
      }
    }
    bar.hidden = items.length === 0;
    bar.innerHTML = items.join('');
    bar.querySelectorAll('[data-furn]').forEach((b) => b.addEventListener('click', () => {
      this.state.furnitureType = b.dataset.furn;
      this.renderContextBar();
      app.editor.invalidate();
      this.notify(`Placing: ${FURNITURE[b.dataset.furn].label}`);
    }));
    bar.querySelectorAll('[data-ctx]').forEach((b) => b.addEventListener('click', () => this._contextAction(b.dataset.ctx)));
    bar.querySelectorAll('button').forEach((b) => b.addEventListener('mousedown', (e) => e.preventDefault()));
    const input = $('#ctx-length');
    if (input) {
      input.addEventListener('keydown', (e) => {
        if (e.key === 'Enter') {
          const v = parseLength(input.value);
          if (v > 0) app.applyWallPatch(sel.id, { length: v });
          else this.notify('Type a length such as 4.25 or 425cm.', 'error');
          input.blur();
          this.renderContextBar();
        } else if (e.key === 'Escape') input.blur();
      });
    }
  }

  /** One arrow press = one grid step (at least 1 cm). */
  _step() {
    return Math.max(0.01, this.state.gridSize);
  }

  _contextAction(action) {
    const app = this.app, sel = this.state.selection, m = this.model;
    const w = sel?.kind === 'wall' ? m.getWall(sel.id) : null;
    const o = sel?.kind === 'opening' ? m.getOpening(sel.id) : null;
    const st = this._step();
    const actions = {
      left: () => app.nudge(-st, 0),
      right: () => app.nudge(st, 0),
      up: () => app.nudge(0, -st),
      down: () => app.nudge(0, st),
      slideBack: () => app.applyOpeningPatch(sel.id, { offset: o.offset - st }),
      slideFwd: () => app.applyOpeningPatch(sel.id, { offset: o.offset + st }),
      lock: () => app.toggleLock(),
      shorter: () => app.applyWallPatch(sel.id, { length: Math.max(0.05, wallLength(w) - 0.1) }),
      longer: () => app.applyWallPatch(sel.id, { length: wallLength(w) + 0.1 }),
      rot90: () => app.rotateSelection(90),
      split: () => app.splitSelection(),
      dup: () => app.duplicateSelection(),
      delete: () => app.deleteSelection(),
      narrower: () => app.applyOpeningPatch(sel.id, { width: o.width - 0.1 }),
      wider: () => app.applyOpeningPatch(sel.id, { width: o.width + 0.1 }),
      hinge: () => app.applyOpeningPatch(sel.id, { hinge: o.hinge === 'left' ? 'right' : 'left' }),
      swing: () => app.applyOpeningPatch(sel.id, { swing: o.swing === 'in' ? 'out' : 'in' }),
    };
    actions[action]?.();
    this.renderContextBar();
  }

  _modelProps(body) {
    $('#props-title').textContent = 'MODEL';
    const m = this.model;
    this._kv(body, [
      ['Walls', String(m.walls.size)],
      ['Doors / windows', String(m.openings.size)],
      ['Rooms', String(m.rooms.length)],
      ['Floor area', formatArea(m.totalFloorArea())],
    ]);
    body.insertAdjacentHTML('beforeend', '<div class="tag">NEW WALLS</div>');
    this._field(body, 'Height', m.settings.wallHeight.toFixed(2), (v) => this.app.updateSettings({ wallHeight: v }));
    this._field(body, 'Thickness', m.settings.wallThickness.toFixed(2), (v) => this.app.updateSettings({ wallThickness: v }));
    this._select(body, 'Material', Object.entries(MATERIALS).map(([k, mm]) => [k, mm.label]), m.settings.material, (v) => this.app.updateSettings({ material: v }));
  }

  // ------------------------------------------------------------ hand panel (HUD)
  _bindGestureSettings() {
    const hud = $('#hand-hud');
    this._hudPrefs = loadPrefs('gesture-architect:hud', { collapsed: false, left: null, top: null });
    this._log = [];
    this._paused = false;

    // fold / unfold
    const setCollapsed = (on) => {
      hud.dataset.collapsed = String(on);
      $('#hud-collapse').textContent = on ? '+' : '–';
      this._hudPrefs.collapsed = on;
      savePrefs('gesture-architect:hud', this._hudPrefs);
      requestAnimationFrame(() => this.placeHud());
    };
    this.toggleHud = () => setCollapsed(hud.dataset.collapsed !== 'true');
    $('#hud-collapse').addEventListener('click', (e) => { e.stopPropagation(); this.toggleHud(); });
    $('#hud-head').addEventListener('dblclick', () => this.toggleHud());
    setCollapsed(this._hudPrefs.collapsed);

    // drag by the header; position is remembered
    let drag = null;
    $('#hud-head').addEventListener('pointerdown', (e) => {
      if (e.target.closest('button')) return;
      const r = hud.getBoundingClientRect();
      drag = { dx: e.clientX - r.left, dy: e.clientY - r.top };
      hud.classList.add('dragging');
      $('#hud-head').setPointerCapture(e.pointerId);
    });
    $('#hud-head').addEventListener('pointermove', (e) => {
      if (!drag) return;
      const ws = $('#workspace').getBoundingClientRect();
      this._hudPrefs.left = e.clientX - drag.dx - ws.left;
      this._hudPrefs.top = e.clientY - drag.dy - ws.top;
      this.placeHud();
    });
    $('#hud-head').addEventListener('pointerup', () => {
      if (!drag) return;
      drag = null;
      hud.classList.remove('dragging');
      savePrefs('gesture-architect:hud', this._hudPrefs);
    });
    new ResizeObserver(() => this.placeHud()).observe($('#workspace'));

    // settings drawer
    $('#hud-settings-btn').addEventListener('click', () => {
      const box = $('#hud-settings');
      box.hidden = !box.hidden;
      $('#hud-settings-btn').setAttribute('aria-expanded', String(!box.hidden));
      $('#hud-settings-btn').classList.toggle('active', !box.hidden);
      requestAnimationFrame(() => this.placeHud());
    });

    const send = (extra = {}) => this.app.gestures.send({
      type: 'config',
      pinch_close: parseFloat($('#cfg-pinch').value),
      pinch_open: parseFloat($('#cfg-pinch').value) + 0.15,
      smoothing_min_cutoff: parseFloat($('#cfg-smooth').value),
      hold_s: parseFloat($('#cfg-hold').value),
      confirm_frames: parseInt($('#cfg-frames').value, 10),
      primary_hand: $('#cfg-hand').value,
      cursor_anchor: $('#cfg-anchor').value,
      ...extra,
    });
    for (const id of ['#cfg-pinch', '#cfg-smooth', '#cfg-hold', '#cfg-frames']) {
      $(id).addEventListener('change', () => { $('#cfg-preset').value = 'custom'; send(); });
    }
    $('#cfg-hand').addEventListener('change', () => send());
    $('#cfg-anchor').addEventListener('change', () => send());
    $('#cfg-preset').addEventListener('change', (e) => {
      const p = PRESETS[e.target.value];
      if (!p) return;
      $('#cfg-pinch').value = p.pinch;
      $('#cfg-smooth').value = p.smooth;
      $('#cfg-frames').value = p.frames;
      send({ smoothing_beta: p.beta });
      this.notify(`Hand feel: ${e.target.value.toUpperCase()}`);
    });
    $('#hud-pause').addEventListener('click', () => {
      if (!this.app.gestures.send({ type: 'config', paused: !this._paused })) {
        this.notify('The backend is not running, so there is no camera to pause.', 'error');
      }
    });
    $('#hud-calibrate').addEventListener('click', () => this.app.startCalibration());
    $('#hud-calib-reset').addEventListener('click', () => this.app.resetCalibration());
  }

  /** Keep the hand panel inside the workspace (default: bottom-right corner). */
  placeHud() {
    const hud = $('#hand-hud'), ws = $('#workspace');
    const w = hud.offsetWidth, h = hud.offsetHeight;
    const maxL = Math.max(0, ws.clientWidth - w - 8), maxT = Math.max(0, ws.clientHeight - h - 8);
    const left = this._hudPrefs.left == null ? maxL : Math.min(maxL, Math.max(8, this._hudPrefs.left));
    const top = this._hudPrefs.top == null ? maxT : Math.min(maxT, Math.max(8, this._hudPrefs.top));
    hud.style.left = `${left}px`;
    hud.style.top = `${top}px`;
  }

  setConnection(status) {
    if (status !== 'connected') {
      this.setTracking({
        tracking: status === 'connecting' ? 'connecting' : 'offline',
        message: status === 'connecting' ? 'Connecting to the backend…' : 'Backend not running: python backend/main.py — mouse & keyboard still work.',
      });
    }
  }

  setTracking({ tracking, message }) {
    const pill = $('#track-pill');
    const labels = { ok: 'LIVE', error: 'ERROR', loading: 'LOADING', starting: 'STARTING', off: 'OFF', offline: 'OFFLINE', connecting: '…', paused: 'PAUSED' };
    pill.dataset.state = tracking === 'paused' ? 'loading' : tracking;
    pill.textContent = labels[tracking] || tracking.toUpperCase();
    $('#track-msg').textContent = tracking === 'ok' ? '' : message || '';
    if (tracking !== 'ok') {
      $('#track-preview').hidden = true;
      $('#hud-quality').textContent = '';
    }
    requestAnimationFrame(() => this.placeHud());
  }

  setPreview({ image, fps, latency, confidence }) {
    const img = $('#track-preview');
    if (image) {
      img.src = image;
      img.hidden = false;
    }
    this._fps = fps;
    const parts = [];
    if (fps != null) parts.push(`${fps} FPS`);
    if (latency != null) parts.push(`${latency} MS`);
    if (confidence) parts.push(`${Math.round(confidence * 100)}%`);
    $('#hud-quality').textContent = parts.join(' · ');
  }

  setGestureConfig(cfg) {
    if (cfg.pinch_close != null) $('#cfg-pinch').value = cfg.pinch_close;
    if (cfg.smoothing_min_cutoff != null) $('#cfg-smooth').value = cfg.smoothing_min_cutoff;
    if (cfg.hold_s != null) $('#cfg-hold').value = cfg.hold_s;
    if (cfg.confirm_frames != null) $('#cfg-frames').value = cfg.confirm_frames;
    if (cfg.primary_hand) $('#cfg-hand').value = cfg.primary_hand;
    if (cfg.cursor_anchor) $('#cfg-anchor').value = cfg.cursor_anchor;
    if (typeof cfg.paused === 'boolean') {
      this._paused = cfg.paused;
      $('#hud-pause').textContent = cfg.paused ? 'RESUME CAM' : 'PAUSE CAM';
      $('#hud-pause').classList.toggle('active', cfg.paused);
    }
  }

  setPose(pose, hold, hands, { holdPose = null, hand = null } = {}) {
    const label = pose ? POSE_LABEL[pose] || pose.toUpperCase() : '—';
    $('#gesture-label').textContent = label;
    $('#hud-mini').textContent = pose ? `${label} · ${this.state.tool.toUpperCase()}` : '';
    $('#gesture-meta').textContent = pose
      ? `${hands} HAND${hands === 1 ? '' : 'S'}${hand ? ` · CURSOR: ${hand.toUpperCase()}` : ''}`
      : 'NO HAND';
    $('#hold-bar').style.width = `${Math.round((hold || 0) * 100)}%`;
    $('#hold-label').textContent = hold > 0.05 && holdPose ? `${HOLD_ACTION[holdPose] || ''}…` : '';
  }

  setHint(text) {
    const el = $('#hud-hint');
    if (el.textContent !== text) el.textContent = text;
  }

  /** Recent gesture commands, newest first (max 4). */
  logCommand(text) {
    const now = new Date();
    this._log.unshift({ text, time: now.toTimeString().slice(0, 8) });
    this._log.length = Math.min(this._log.length, 4);
    $('#hud-log').innerHTML = this._log.map((e) => `<li><span>${e.text}</span><time>${e.time}</time></li>`).join('');
    requestAnimationFrame(() => this.placeHud());
  }

  showCalibration(text, count) {
    $('#calib-overlay').hidden = text == null;
    if (text != null) {
      $('#calib-text').textContent = text;
      $('#calib-count').textContent = count ?? '';
    }
  }

  _bindTabs() {
    document.querySelectorAll('[data-tab]').forEach((b) => b.addEventListener('click', () => this.showTab(b.dataset.tab)));
  }

  showTab(name) {
    document.querySelectorAll('[data-tab]').forEach((b) => {
      const on = b.dataset.tab === name;
      b.classList.toggle('active', on);
      b.setAttribute('aria-selected', String(on));
    });
    document.querySelectorAll('[data-page]').forEach((pg) => { pg.hidden = pg.dataset.page !== name; });
  }

  // ------------------------------------------------------------ keyboard
  _bindKeyboard() {
    window.addEventListener('keydown', (e) => {
      // Keys typed into a text box belong to that box, even if it has just blurred itself
      // (otherwise Enter would also reach "confirm" and drop the selection).
      const tag = e.target?.tagName;
      if (tag === 'INPUT' || tag === 'SELECT' || tag === 'TEXTAREA') {
        if (e.key === 'Escape') e.target.blur();
        return;
      }
      const app = this.app, editor = app.editor;
      const mod = e.ctrlKey || e.metaKey;
      if (mod && e.key.toLowerCase() === 'z') { e.preventDefault(); e.shiftKey ? app.redo() : app.undo(); return; }
      if (mod && e.key.toLowerCase() === 'y') { e.preventDefault(); app.redo(); return; }
      if (mod && e.key.toLowerCase() === 's') { e.preventDefault(); app.save(); return; }
      if (mod && e.key.toLowerCase() === 'd') { e.preventDefault(); app.duplicateSelection(); return; }
      if (mod) return;
      if (editor.typeKey(e.key)) { e.preventDefault(); return; }
      if (app.approval.pending && !editor.typed) {
        if (e.key === 'Enter') { e.preventDefault(); app.acceptPreview(); return; }
        if (e.key === 'Escape') { e.preventDefault(); app.rejectPreview(); return; }
      }
      const grid = this.state.gridSize * (e.shiftKey ? 10 : 1);
      const keys = {
        v: () => this.state.setTool('select'), w: () => this.state.setTool('wall'), d: () => this.state.setTool('door'),
        q: () => this.state.setTool('room'), u: () => this.state.setTool('furniture'),
        n: () => this.state.setTool('window'), r: () => this.state.setTool('rotate'), f: () => app.fit(),
        h: () => this.toggleHud(), l: () => app.toggleLock(),
        1: () => this.setView('plan'), 2: () => this.setView('split'), 3: () => this.setView('3d'),
        Enter: () => editor.confirm(), Escape: () => editor.escape(),
        Delete: () => app.deleteSelection(), Backspace: () => app.deleteSelection(),
        ArrowLeft: () => app.nudge(-grid, 0), ArrowRight: () => app.nudge(grid, 0),
        ArrowUp: () => app.nudge(0, -grid), ArrowDown: () => app.nudge(0, grid),
        '[': () => app.rotateSelection(-15), ']': () => app.rotateSelection(15),
      };
      const fn = keys[e.key] || keys[e.key.toLowerCase()];
      if (fn) { e.preventDefault(); fn(); }
    });
  }
}
