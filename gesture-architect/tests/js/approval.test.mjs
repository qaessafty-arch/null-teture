// Run with:  node --test tests/js/
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ChangeApproval } from '../../frontend/src/approval.js';
import { History } from '../../frontend/src/history.js';
import { ArchitecturalModel } from '../../frontend/src/model.js';

const P = (x, y) => ({ x, y });
function setup(chain = { on: false }) {
  const model = new ArchitecturalModel();
  const history = new History(model);
  const approval = new ChangeApproval({ model, history, canMerge: (a, b) => a === 'Draw wall' && b === 'Draw wall' && chain.on });
  return { model, history, approval, chain };
}

test('a change becomes a preview; the next change is refused until accepted', () => {
  const { model, history, approval } = setup();
  const r = history.record('Add bed', () => model.addFurniture({ type: 'bed', x: 1, y: 1 }));
  assert.ok(r.ok);
  assert.equal(approval.pending.label, 'Add bed');
  assert.ok(approval.pending.diff.touched.has(r.id));
  const r2 = history.record('Add sofa', () => model.addFurniture({ type: 'sofa', x: 3, y: 1 }));
  assert.equal(r2.ok, false);
  assert.match(r2.error, /Accept/);
  assert.equal(history.begin('Move'), null);           // drags are refused too
  approval.accept();
  assert.ok(history.record('Add sofa', () => model.addFurniture({ type: 'sofa', x: 3, y: 1 })).ok);
  assert.equal(model.furniture.size, 2);
});

test('reject restores the model exactly and leaves no undo step', () => {
  const { model, history, approval } = setup();
  history.record('Wall', () => model.addWall({ start: P(0, 0), end: P(4, 0) }));
  approval.accept();
  const before = model.snapshot();
  const steps = history.undoStack.length;
  const id = model.wallList()[0].id;
  history.record('Delete wall', () => model.removeWall(id));
  assert.equal(approval.pending.diff.removed.walls.length, 1);
  approval.reject();
  assert.equal(model.snapshot(), before);
  assert.equal(history.undoStack.length, steps);
  assert.equal(approval.pending, null);
});

test('a drag becomes one preview with the old position kept for the ghost', () => {
  const { model, history, approval } = setup();
  const id = model.addFurniture({ type: 'table', x: 1, y: 1 }).id;
  history.begin('Move furniture');
  model.moveFurniture(id, 2, 0);
  history.end();
  assert.equal(approval.pending.diff.old.furniture[0].x, 1);
  approval.reject();
  assert.equal(model.getFurniture(id).x, 1);
});

test('walls drawn in one chain merge into one preview and one undo step', () => {
  const { model, history, approval, chain } = setup();
  chain.on = true;
  history.record('Draw wall', () => model.addWall({ start: P(0, 0), end: P(4, 0) }));
  history.record('Draw wall', () => model.addWall({ start: P(4, 0), end: P(4, 3) }));
  assert.equal(approval.title, 'Draw wall ×2');
  assert.equal(history.undoStack.length, 1);
  approval.reject();
  assert.equal(model.walls.size, 0);
});

test('lock and settings are not previews; disabling accepts the pending change', () => {
  const { model, history, approval } = setup();
  model.addWall({ start: P(0, 0), end: P(4, 0) });
  history.record('Lock', () => model.setAllLocked(true));
  assert.equal(approval.pending, null);
  history.record('Add bed', () => model.addFurniture({ type: 'bed', x: 1, y: 1 }));
  approval.setEnabled(false);
  assert.equal(approval.pending, null);
  assert.ok(history.record('Add sofa', () => model.addFurniture({ type: 'sofa', x: 3, y: 1 })).ok);
  assert.equal(approval.pending, null);
});
