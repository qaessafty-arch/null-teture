// Undo / redo by model snapshots. Simple and robust: every committed operation
// stores the model state from before it.

export class History {
  constructor(model, limit = 100) {
    this.model = model;
    this.limit = limit;
    this.undoStack = [];
    this.redoStack = [];
    this._pending = null;
    this._listeners = new Set();
    this.guard = null;        // (label) => error text when a new operation must not start
    this.onCommit = null;     // (label, before) after every committed step
    this.blocked = null;      // why the last begin() was refused
  }

  onChange(fn) {
    this._listeners.add(fn);
  }

  _notify() {
    for (const fn of this._listeners) fn();
  }

  /** Run one model operation as an undoable step. Returns the operation's result. */
  record(label, fn) {
    const refused = this.guard?.(label);
    if (refused) return { ok: false, error: refused };
    const before = this.model.snapshot();
    const result = fn();
    if (result && result.ok === false) return result;
    if (this.model.snapshot() !== before) this._push(label, before);
    return result;
  }

  /** For drags: remember the state once at the start, commit once at the end. */
  begin(label) {
    if (!this._pending) {
      this.blocked = this.guard?.(label) || null;
      if (this.blocked) return null;
      this._pending = { label, before: this.model.snapshot() };
    }
    return this._pending.before;
  }

  end() {
    if (!this._pending) return;
    const { label, before } = this._pending;
    this._pending = null;
    if (this.model.snapshot() !== before) this._push(label, before);
  }

  cancel() {
    if (!this._pending) return;
    const { before } = this._pending;
    this._pending = null;
    if (this.model.snapshot() !== before) this.model.restore(before);
  }

  get dragging() {
    return Boolean(this._pending);
  }

  _push(label, before) {
    this.undoStack.push({ label, before });
    if (this.undoStack.length > this.limit) this.undoStack.shift();
    this.redoStack = [];
    this.onCommit?.(label, before);
    this._notify();
  }

  /** Merge the newest step into the one before it (keeps the older "before" state). */
  squashLast() {
    if (this.undoStack.length > 1) this.undoStack.pop();
  }

  /** Forget the newest step without restoring anything (a rejected preview). */
  dropLast() {
    this.undoStack.pop();
    this._notify();
  }

  canUndo() { return this.undoStack.length > 0; }
  canRedo() { return this.redoStack.length > 0; }

  undo() {
    const step = this.undoStack.pop();
    if (!step) return null;
    this.redoStack.push({ label: step.label, before: this.model.snapshot() });
    this.model.restore(step.before);
    this._notify();
    return step.label;
  }

  redo() {
    const step = this.redoStack.pop();
    if (!step) return null;
    this.undoStack.push({ label: step.label, before: this.model.snapshot() });
    this.model.restore(step.before);
    this._notify();
    return step.label;
  }

  clear() {
    this.undoStack = [];
    this.redoStack = [];
    this._pending = null;
    this._notify();
  }
}
