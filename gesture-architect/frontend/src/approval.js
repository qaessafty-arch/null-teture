// ACCEPT / REJECT every change. Each edit is applied as a PREVIEW (green in 2D and 3D,
// removed items as red ghosts) and must be accepted before the next edit can start.
// Rejecting restores the model exactly as it was and removes the step from undo.

// Operations that are not edits of the drawing (or have their own confirmation).
const EXEMPT = new Set(['Lock', 'Unlock', 'Lock all walls', 'Unlock all', 'Settings', 'New model', 'Sample', 'Load file']);

export class ChangeApproval extends EventTarget {
  constructor({ model, history, canMerge }) {
    super();
    this.model = model;
    this.history = history;
    this.canMerge = canMerge;     // (pendingLabel, newLabel) => true while drawing one wall chain
    this.enabled = true;
    this.pending = null;          // { label, before, diff }
    history.guard = (label) => this.guard(label);
    history.onCommit = (label, before) => this._committed(label, before);
  }

  /** Called before any new operation: refuse while a preview waits for an answer. */
  guard(label) {
    if (!this.pending || (label && this.canMerge(this.pending.label, label))) return null;
    return 'Accept ✓ or reject ✕ the preview first (fist / Enter = accept, V-sign / Esc = reject).';
  }

  _committed(label, before) {
    if (!this.enabled || EXEMPT.has(label)) return;
    if (this.pending && this.canMerge(this.pending.label, label)) {
      this.history.squashLast();            // one undo step and one preview for the whole chain
      this.pending.count += 1;
    } else {
      this.pending = { label, before, count: 1 };
    }
    this.pending.diff = diff(JSON.parse(this.pending.before), JSON.parse(this.model.snapshot()));
    this._emit();
  }

  /** Re-read the preview after the model changed while pending (e.g. refresh). */
  get title() {
    if (!this.pending) return '';
    const { label, count } = this.pending;
    return count > 1 ? `${label} ×${count}` : label;
  }

  accept() {
    if (!this.pending) return false;
    this.pending = null;
    this._emit();
    return true;
  }

  reject() {
    if (!this.pending) return false;
    const { before } = this.pending;
    this.pending = null;
    this.history.dropLast();
    this.model.restore(before);
    this._emit();
    return true;
  }

  setEnabled(on) {
    this.enabled = on;
    if (!on) this.accept();
  }

  _emit() {
    this.dispatchEvent(new Event('change'));
  }
}

/** Which elements a change added, changed or removed (removed/old versions kept for ghosts). */
export function diff(before, after) {
  const out = { touched: new Set(), removed: { walls: [], openings: [], furniture: [] }, old: { walls: [], furniture: [] } };
  for (const key of ['walls', 'openings', 'furniture']) {
    const prev = new Map((before[key] || []).map((e) => [e.id, e]));
    const next = new Map((after[key] || []).map((e) => [e.id, e]));
    for (const [id, e] of next) {
      const p = prev.get(id);
      if (!p || JSON.stringify(p) !== JSON.stringify(e)) out.touched.add(id);
      if (p && out.old[key] && JSON.stringify(p) !== JSON.stringify(e)) out.old[key].push(p);
    }
    for (const [id, e] of prev) if (!next.has(id)) out.removed[key].push(e);
  }
  out.removed.openingWalls = new Map((before.walls || []).map((w) => [w.id, w]));
  return out;
}
