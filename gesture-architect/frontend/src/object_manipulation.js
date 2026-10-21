// Transform operations shared by the 2D plan, the 3D view, keyboard and gestures.
// A drag/gesture works from the snapshot taken at its start, so repeated updates
// never accumulate rounding drift, and an invalid intermediate position is simply
// refused (the previous valid position stays visible).

/**
 * AXIS LOCK: a drag moves along x OR y only, so a shaky hand cannot push things
 * sideways. The axis is latched on the press by the first clear movement (0.15 m).
 */
export function axisLock(press, dx, dy) {
  if (!press.axis && Math.hypot(dx, dy) > 0.15) press.axis = Math.abs(dx) >= Math.abs(dy) ? 'x' : 'y';
  const axis = press.axis || (Math.abs(dx) >= Math.abs(dy) ? 'x' : 'y');
  return axis === 'x' ? [dx, 0] : [0, dy];
}

export class ObjectManipulator {
  constructor({ model, history, notify }) {
    this.model = model;
    this.history = history;
    this.notify = notify;
    this._start = null;
    this._lastError = null;
  }

  get active() {
    return this._start !== null;
  }

  begin(label) {
    this._start = this.history.begin(label);
    this._lastError = null;
    if (!this._start && this.history.blocked) this.notify(this.history.blocked, 'error');
  }

  end() {
    if (!this.active) return;
    this.history.end();
    this._start = null;
  }

  cancel() {
    if (!this.active) return;
    this.history.cancel();
    this._start = null;
  }

  /** Re-apply an operation from the drag start. Keeps the last valid state on failure. */
  _apply(op) {
    if (!this.active) return { ok: false };
    const previous = this.model.snapshot();
    this.model.restoreSilently(this._start);
    const result = op();
    if (!result.ok) {
      this.model.restoreSilently(previous);
      this.model.refresh();
      if (result.error !== this._lastError) this.notify(result.error, 'error');
      this._lastError = result.error;
    } else {
      this._lastError = null;
    }
    return result;
  }

  translate(selection, dx, dy) {
    if (selection.kind === 'wall') return this._apply(() => this.model.moveWall(selection.id, dx, dy));
    if (selection.kind === 'furniture') return this._apply(() => this.model.moveFurniture(selection.id, dx, dy));
    return { ok: false };
  }

  rotateFurniture(id, deg) {
    return this._apply(() => this.model.rotateFurniture(id, deg));
  }

  moveEndpoint(id, which, point) {
    return this._apply(() => this.model.moveEndpoint(id, which, point));
  }

  rotate(id, deg) {
    return this._apply(() => this.model.rotateWall(id, deg));
  }

  scale(id, factor) {
    return this._apply(() => this.model.scaleWall(id, factor));
  }

  slideOpening(id, offset) {
    return this._apply(() => this.model.updateOpening(id, { offset }));
  }

  /** Two-hand transform of the selected wall: scale its length and rotate it. */
  twoHand(id, scale, rotationDeg) {
    return this._apply(() => {
      const r1 = this.model.scaleWall(id, scale);
      if (!r1.ok) return r1;
      return this.model.rotateWall(id, rotationDeg);
    });
  }

  // ---- single-step operations (keyboard / buttons), each one undoable
  nudge(selection, dx, dy) {
    if (selection?.kind === 'furniture') return this._step('Move item', () => this.model.moveFurniture(selection.id, dx, dy));
    if (selection?.kind !== 'wall') return { ok: false, error: 'Select a wall or furniture to move it.' };
    return this._step('Move wall', () => this.model.moveWall(selection.id, dx, dy));
  }

  rotateStep(selection, deg) {
    if (selection?.kind === 'furniture') return this._step('Rotate item', () => this.model.rotateFurniture(selection.id, deg));
    if (selection?.kind !== 'wall') return { ok: false, error: 'Select a wall or furniture to rotate it.' };
    return this._step('Rotate wall', () => this.model.rotateWall(selection.id, deg));
  }

  duplicate(selection) {
    return this._step('Duplicate', () => this.model.duplicate(selection));
  }

  splitWall(selection) {
    if (selection?.kind !== 'wall') return { ok: false, error: 'Select a wall to split it.' };
    return this._step('Split wall', () => this.model.splitWall(selection.id));
  }

  deleteSelection(selection) {
    if (!selection) return { ok: false, error: 'Nothing selected.' };
    if (selection.kind === 'wall') return this._step('Delete wall', () => this.model.removeWall(selection.id));
    if (selection.kind === 'opening') return this._step('Delete opening', () => this.model.removeOpening(selection.id));
    if (selection.kind === 'furniture') return this._step('Delete item', () => this.model.removeFurniture(selection.id));
    if (selection.kind === 'room') return this._step('Delete room', () => this.model.removeRoom(selection.id));
    return { ok: false, error: 'Nothing to delete.' };
  }

  _step(label, fn) {
    const result = this.history.record(label, fn);
    if (!result.ok) this.notify(result.error, 'error');
    return result;
  }
}
